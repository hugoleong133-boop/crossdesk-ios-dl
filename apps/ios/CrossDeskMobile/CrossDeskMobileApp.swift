import SwiftUI
import UIKit

final class CrossDeskAppDelegate: NSObject, UIApplicationDelegate {
    static var supportedOrientations: UIInterfaceOrientationMask =
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?)
        -> UIInterfaceOrientationMask {
        Self.supportedOrientations
    }
}

enum SessionOrientation: String, Codable {
    case automatic, portrait, landscapeLeft, landscapeRight

    @MainActor static var current: Self {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
        switch scene?.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        default: return .portrait
        }
    }

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .automatic: return .allButUpsideDown
        case .portrait: return .portrait
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        }
    }
}

@MainActor
enum AppOrientation {
    private static var sessionOrientations: UIInterfaceOrientationMask?
    private static var quickFilePortrait = false

    nonisolated static func setSessionOrientation(_ orientation: SessionOrientation) {
        DispatchQueue.main.async {
            let orientations = orientation.mask
            guard sessionOrientations != orientations else { return }
            sessionOrientations = orientations
            apply(to: orientations)
        }
    }

    nonisolated static func endSession() {
        DispatchQueue.main.async {
            sessionOrientations = nil
            apply(to: .portrait)
        }
    }

    nonisolated static func resume() {
        DispatchQueue.main.async {
            apply(to: sessionOrientations ?? .portrait)
        }
    }

    /// System document/photo pickers should be presented in portrait even
    /// while the remote session itself is locked to landscape.
    nonisolated static func enterPicker() {
        DispatchQueue.main.async {
            CrossDeskAppDelegate.supportedOrientations = .portrait
            apply(to: .portrait)
        }
    }

    nonisolated static func leavePicker() {
        DispatchQueue.main.async {
            apply(to: quickFilePortrait ? .portrait : (sessionOrientations ?? .portrait))
        }
    }

    nonisolated static func enterQuickFile() {
        DispatchQueue.main.async {
            quickFilePortrait = true
            CrossDeskAppDelegate.supportedOrientations = .portrait
            apply(to: .portrait)
        }
    }

    nonisolated static func leaveQuickFile() {
        DispatchQueue.main.async {
            quickFilePortrait = false
            apply(to: sessionOrientations ?? .portrait)
        }
    }

    private static func apply(to orientations: UIInterfaceOrientationMask) {
        // iPad keeps every orientation available, including in resizable windows.
        guard UIDevice.current.userInterfaceIdiom != .pad else { return }
        CrossDeskAppDelegate.supportedOrientations = orientations
        guard UIApplication.shared.applicationState == .active else { return }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach {
                $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations)) { error in
                NSLog("CrossDesk orientation update failed: %@", error.localizedDescription)
            }
        }
    }
}

@main
struct CrossDeskMobileApp: App {
    @UIApplicationDelegateAdaptor(CrossDeskAppDelegate.self) private var appDelegate
    @StateObject private var session = RemoteSessionModel()

    init() {
        MobileTheme.configureSegments()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(session: session)
        }
    }
}
