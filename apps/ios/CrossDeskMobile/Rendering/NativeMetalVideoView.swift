import AVFoundation
import AVKit
import CoreMedia
import CoreVideo
import SwiftUI
import UIKit

/// Presents decoded NV12 frames through iOS's native video display path.
///
/// `AVSampleBufferDisplayLayer` handles YUV conversion and drawable scheduling
/// itself. This avoids the Core Image -> MTKView path, which can remain black
/// on a physical device even though VideoToolbox is producing valid frames.
struct NativeVideoView: UIViewRepresentable {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var frames: RemoteVideoFrames
    let onFrameSubmitted: (UInt64, TimeInterval) -> Void
    let pictureInPicture: RemotePictureInPicture

    func makeUIView(context: Context) -> SampleBufferVideoView {
        SampleBufferVideoView(frame: .zero)
    }

    func updateUIView(_ uiView: SampleBufferVideoView, context: Context) {
        pictureInPicture.attach(uiView)
        // Background frames go straight from the RTC delegate to the display
        // layer: SwiftUI does not promise view updates while backgrounded.
        guard scenePhase != .background, !pictureInPicture.isPaused else { return }
        let frame = frames.latest
        if uiView.display(frame?.pixelBuffer, isActive: true), let frame {
            onFrameSubmitted(frame.id, frame.captureUptime)
        }
    }

    static func dismantleUIView(_ uiView: SampleBufferVideoView, coordinator: ()) {
        _ = uiView.display(nil, isActive: false)
    }
}

/// Uses actual live remote video for background playback, including when muted.
/// Closing/pausing PiP removes that background execution opportunity; it does
/// not fabricate silent audio or repeatedly request background task time.
final class RemotePictureInPicture: NSObject, ObservableObject, AVPictureInPictureControllerDelegate,
                                    AVPictureInPictureSampleBufferPlaybackDelegate {
    private static let automaticStartKey = "crossdesk.mobile.auto-picture-in-picture"
    @Published var automaticStartEnabled = UserDefaults.standard.object(forKey: automaticStartKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automaticStartEnabled, forKey: Self.automaticStartKey)
            updateController()
        }
    }

    private let audioQueue: DispatchQueue
    private var controller: AVPictureInPictureController?
    private var videoView: SampleBufferVideoView?
    private var sessionActive = false
    private var starting = false
    private var paused = false
    var requestFrame: (() -> Void)?
    var restoreInterface: (() -> Bool)?
    var playbackChanged: ((Bool) -> Void)?
    var failed: (() -> Void)?

    init(audioQueue: DispatchQueue) {
        self.audioQueue = audioQueue
        super.init()
    }

    var isRendering: Bool {
        sessionActive && !paused && (starting || controller?.isPictureInPictureActive == true)
    }
    var isPaused: Bool { paused && controller?.isPictureInPictureActive == true }

    func attach(_ view: SampleBufferVideoView) {
        guard sessionActive, videoView !== view else { return }
        removeController()
        videoView = view
        updateController()
    }

    func beginSession() {
        guard !sessionActive else { return }
        sessionActive = true
    }

    private func updateController() {
        // The inline auto-start flag alone does not unregister full-screen video from PiP.
        guard automaticStartEnabled, sessionActive else {
            removeController()
            return
        }
        guard controller == nil, let videoView, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        // PiP needs audio even when muted. Serialize activation with playback
        // and disconnect so the first frame never waits on AVAudioSession.
        audioQueue.async { [weak self, weak videoView] in
            if !CrossDeskRTCBridge.activatePlaybackAudio() {
                NSLog("CrossDesk could not activate Picture in Picture audio session")
            }
            DispatchQueue.main.async {
                guard let self, let videoView, self.videoView === videoView,
                      self.sessionActive, self.automaticStartEnabled, self.controller == nil else { return }
                self.installController(for: videoView)
            }
        }
    }

    private func installController(for videoView: SampleBufferVideoView) {
        let source = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: videoView.videoLayer, playbackDelegate: self)
        let controller = AVPictureInPictureController(contentSource: source)
        self.controller = controller
        controller.delegate = self
        controller.requiresLinearPlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.invalidatePlaybackState()
    }

    private func removeController() {
        let previous = controller
        controller = nil
        starting = false
        paused = false
        previous?.delegate = nil
        previous?.canStartPictureInPictureAutomaticallyFromInline = false
        previous?.stopPictureInPicture()
        previous?.contentSource = nil
    }

    func endSession() {
        sessionActive = false
        removeController()
        _ = videoView?.display(nil, isActive: false)
        videoView = nil
    }

    func didBecomeActive() {
        paused = false
        if controller?.isPictureInPictureActive == true { controller?.stopPictureInPicture() }
        controller?.invalidatePlaybackState()
        playbackChanged?(true)
    }

    @discardableResult
    func display(_ buffer: CVPixelBuffer) -> Bool {
        guard isRendering else { return false }
        return videoView?.display(buffer, isActive: true) ?? false
    }

    func pictureInPictureControllerWillStartPictureInPicture(_ controller: AVPictureInPictureController) {
        guard self.controller === controller, sessionActive else { return }
        starting = true
        requestFrame?()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        guard self.controller === controller else { return }
        starting = false
        if !sessionActive { controller.stopPictureInPicture() }
        else { requestFrame?() }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   failedToStartPictureInPictureWithError error: Error) {
        guard self.controller === controller else { return }
        starting = false
        NSLog("CrossDesk Picture in Picture could not start: %@", error.localizedDescription)
        failed?()
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        guard self.controller === controller else { return }
        starting = false
        paused = false
        playbackChanged?(true)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        completion(self.controller === controller && sessionActive && (restoreInterface?() ?? false))
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        guard self.controller === controller else { return }
        paused = !playing
        playbackChanged?(playing)
        if playing { requestFrame?() }
        controller.invalidatePlaybackState()
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        self.controller === controller && sessionActive ? CMTimeRange(start: .zero, duration: .positiveInfinity) : .invalid
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        self.controller !== controller || !sessionActive || paused
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   didTransitionToRenderSize newRenderSize: CMVideoDimensions) { }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                   skipByInterval skipInterval: CMTime, completion: @escaping () -> Void) {
        completion() // Live desktop video has no seekable history.
    }
}

final class SampleBufferVideoView: UIView {
    override class var layerClass: AnyClass {
        AVSampleBufferDisplayLayer.self
    }

    var videoLayer: AVSampleBufferDisplayLayer {
        layer as! AVSampleBufferDisplayLayer
    }

    private var lastPixelBuffer: CVPixelBuffer?
    private var pendingPixelBuffer: CVPixelBuffer?
    private var retryWorkItem: DispatchWorkItem?
    private var retryAttempts = 0
    private var renderingActive = false
    private var lastLayoutSize = CGSize.zero
    private var submittedFrames: UInt64 = 0
    private var droppedFrames: UInt64 = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayer()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayer()
    }

    private func configureLayer() {
        backgroundColor = .black
        isOpaque = true
        videoLayer.backgroundColor = UIColor.black.cgColor
        // The SwiftUI host gives this view the exact aspect-fit video rect.
        // Filling that rect avoids a second, independently rounded aspect-fit
        // calculation inside AVSampleBufferDisplayLayer. That rounding becomes
        // visibly amplified when the remote desktop is zoomed up to 10x.
        videoLayer.videoGravity = .resize
        var timebase: CMTimebase?
        if CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                          sourceClock: CMClockGetHostTimeClock(),
                                          timebaseOut: &timebase) == noErr, let timebase {
            CMTimebaseSetTime(timebase, time: CMClockGetTime(CMClockGetHostTimeClock()))
            CMTimebaseSetRate(timebase, rate: 1)
            videoLayer.controlTimebase = timebase
        }
    }

    /// True only when a new buffer was submitted; no presentation timestamp is
    /// exposed by this display layer, so latency ends at submission like the
    /// desktop renderer's submission fallback.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, renderingActive, let buffer = lastPixelBuffer ?? pendingPixelBuffer else { return }
        // A frame may have been enqueued before SwiftUI attached this view to a
        // window. Re-submit the latest frame once the layer is on screen.
        lastPixelBuffer = nil
        videoLayer.flushAndRemoveImage()
        retryAttempts = 0
        DispatchQueue.main.async { [weak self] in
            guard let self, self.renderingActive else { return }
            _ = self.display(buffer, isActive: true)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = bounds.size
        guard size.width > 0, size.height > 0, size != lastLayoutSize else { return }
        lastLayoutSize = size
        guard renderingActive, let buffer = lastPixelBuffer ?? pendingPixelBuffer else { return }
        // Rotation and first layout resize the layer. Re-submit the retained
        // frame so the first connection does not stay black after rotating
        // from the portrait home screen to the session orientation.
        lastPixelBuffer = nil
        videoLayer.flushAndRemoveImage()
        retryAttempts = 0
        DispatchQueue.main.async { [weak self] in
            guard let self, self.renderingActive else { return }
            _ = self.display(buffer, isActive: true)
        }
    }

    private func cancelRetry() {
        retryWorkItem?.cancel()
        retryWorkItem = nil
        retryAttempts = 0
    }

    private func scheduleRetry() {
        guard renderingActive, retryWorkItem == nil, retryAttempts < 100 else { return }
        retryAttempts += 1
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.retryWorkItem = nil
            guard self.renderingActive, let buffer = self.pendingPixelBuffer else { return }
            _ = self.display(buffer, isActive: true)
        }
        retryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: item)
    }

    func display(_ pixelBuffer: CVPixelBuffer?, isActive: Bool) -> Bool {
        if renderingActive != isActive {
            renderingActive = isActive
            cancelRetry()
            pendingPixelBuffer = nil
            // Backgrounding can invalidate the display layer without changing
            // the retained frame. Clear the queue and allow that frame to be
            // submitted again when the scene becomes active.
            lastPixelBuffer = nil
            videoLayer.flushAndRemoveImage()
        }

        guard let pixelBuffer else {
            cancelRetry()
            lastPixelBuffer = nil
            pendingPixelBuffer = nil
            submittedFrames = 0
            droppedFrames = 0
            videoLayer.flushAndRemoveImage()
            return false
        }
        guard renderingActive else {
            pendingPixelBuffer = pixelBuffer
            return false
        }
        if pendingPixelBuffer !== pixelBuffer { retryAttempts = 0 }
        pendingPixelBuffer = pixelBuffer

        // Check recovery before deduplicating frames: a failed layer may need
        // to display the same buffer again even if no new decoded frame arrives.
        if videoLayer.status == .failed || videoLayer.requiresFlushToResumeDecoding {
            NSLog("CrossDesk video layer failed: %@",
                  videoLayer.error?.localizedDescription ?? "unknown error")
            videoLayer.flush()
            lastPixelBuffer = nil
            retryAttempts = 0
        }

        // SwiftUI can refresh for unrelated status fields. Only deduplicate a
        // frame after it was actually submitted to a healthy, active layer.
        guard lastPixelBuffer !== pixelBuffer else {
            cancelRetry()
            return false
        }

        // A freshly created AVSampleBufferDisplayLayer can briefly report that
        // it is not ready. Keep the latest buffer and retry instead of waiting
        // for another decoded frame (a static remote desktop may not send one).
        if !videoLayer.isReadyForMoreMediaData {
            droppedFrames &+= 1
            videoLayer.flush()
            if droppedFrames == 1 || droppedFrames.isMultiple(of: 300) {
                NSLog("CrossDesk dropped stale display frames: %llu",
                      droppedFrames)
            }
            scheduleRetry()
            return false
        }

        var formatDescription: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescriptionOut: &formatDescription
        ) == noErr, let formatDescription else {
            NSLog("CrossDesk could not create a video format description")
            scheduleRetry()
            return false
        }

        var timing = CMSampleTimingInfo(
            duration: .invalid,
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: pixelBuffer,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        ) == noErr, let sampleBuffer else {
            NSLog("CrossDesk could not create a video sample buffer")
            scheduleRetry()
            return false
        }

        if let attachments = CMSampleBufferGetSampleAttachmentsArray(
            sampleBuffer,
            createIfNecessary: true
        ), CFArrayGetCount(attachments) > 0 {
            let attachment = unsafeBitCast(
                CFArrayGetValueAtIndex(attachments, 0),
                to: CFMutableDictionary.self
            )
            CFDictionarySetValue(
                attachment,
                Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
            )
        }

        videoLayer.enqueue(sampleBuffer)
        lastPixelBuffer = pixelBuffer
        pendingPixelBuffer = nil
        cancelRetry()
        submittedFrames &+= 1
        // A corrupt or incomplete first frame can make the layer fail after
        // enqueue. Keep the buffer and retry so a static desktop does not stay
        // black waiting for another decoded frame.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, self.renderingActive,
                  self.lastPixelBuffer === pixelBuffer else { return }
            if self.videoLayer.status == .failed || self.videoLayer.requiresFlushToResumeDecoding {
                NSLog("CrossDesk video layer failed after enqueue: %@",
                      self.videoLayer.error?.localizedDescription ?? "unknown error")
                self.videoLayer.flush()
                self.lastPixelBuffer = nil
                self.pendingPixelBuffer = pixelBuffer
                self.retryAttempts = 0
                self.scheduleRetry()
            }
        }
        if submittedFrames == 1 || submittedFrames.isMultiple(of: 300) {
            NSLog("CrossDesk presented video frame %llu (%zu x %zu)",
                  submittedFrames,
                  CVPixelBufferGetWidth(pixelBuffer),
                  CVPixelBufferGetHeight(pixelBuffer))
        }
        if submittedFrames == 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self else { return }
                NSLog("CrossDesk video layer status=%ld error=%@",
                      self.videoLayer.status.rawValue,
                      self.videoLayer.error?.localizedDescription ?? "none")
            }
        }
        return true
    }
}
