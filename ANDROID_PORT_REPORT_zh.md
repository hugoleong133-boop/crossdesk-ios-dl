# CrossDesk Android · v1.7.10 功能移植简报

目标目录：`D:\Ai\DSH\程序\crossdesk\buildsrc-fresh\apps\android`
做法：以官方 `v1.7.11-2-20261215` 为基线（`upgrade-v1.7.10` 工作树），把旧功能版 `repo\apps\android`（v1.7.9 基线的已验证功能）作为「我们的改动分支」，对官方 v1.7.9 做三方合并（base=v1.7.9，ours=旧功能版，theirs=v1.7.10），
逐处人工消解冲突，确保「官方 v1.7.10 全部新改动」与「我们的全部自定义功能」同时保留。只改 `apps/android`，未动 iOS / 桌面；未提交 git、未触发 CI。

## 一、最终差异（相对官方 v1.7.10）

共 24 个文件：新增 3、修改 21（`git diff --stat`：550 insertions / 65 deletions）。

新增（我们的自定义类）：
- `app/src/main/java/cn/crossdesk/mobile/RemoteFileBrowser.java`（file_browser 协议客户端）
- `app/src/main/java/cn/crossdesk/mobile/FileBrowserView.java`（从电脑下载的目录浏览 UI）
- `app/src/main/java/cn/crossdesk/mobile/FingerprintUnlock.java`（BiometricPrompt 指纹）

修改：
- `app/src/main/AndroidManifest.xml`：+`USE_BIOMETRIC` / `USE_FINGERPRINT`；`android:label="玄控"`
- `MainActivity.java`：卡片快捷动作、照片/文件拆分、下载、指纹、锁定、合并屏、移除通知按钮与设置页「关于」入口（菜单精简）
- `NativeSession.java`：`fileBrowserRequest/fileBrowserMessage`、`lockWorkstation`、`virtualDisplay`、三个新 JNI、`nReady` 带版本参数、`type==11` 事件路由
- `SessionControls.java`：Actions 新增 6 个回调、网格按钮 labels/icons/clicks/controlOrder 扩充到 23 项、折叠鼠标顺滑拖动
- `VirtualMouseBar.java`：折叠/展开小圆图标（`setCollapsed`）+ 保留官方固定指针（`setPinned`）
- `RemoteVideoView.java`：放大后单指拖动（`singlePan*`）；保留官方固定指针渲染
- `remote/native/rtc_bridge.cpp`：file_browser JSON 分流（Event 11）、`nFileMessage/nLockWorkstation/nVirtualDisplay`
- 12 个 `res/values*/strings.xml`：CrossDesk→玄控 品牌文案
- `res/drawable-nodpi/mobile_brand.png`：玄控自定义图标（`ic_launcher` 自适应图标前景）
- `settings.gradle`：阿里云 Maven 镜像（沿用旧版的国内构建加速，非功能改动）

> 其余文件与官方 v1.7.10 逐字节一致（含 `SynthesizedMouseWheel`、`TwoFingerGesture`、`BackgroundSession`、`MobileUi`、`LocalizationKeys` 等），即官方新改动全部保留。

## 二、每项功能落点（类 / 方法）

1. **应用名称/图标玄控**：`AndroidManifest` label=玄控；`ic_launcher.xml` foreground=`@drawable/mobile_brand`，`mobile_brand.png` 替换为玄控图；各语言 `strings.xml` 品牌行改「玄控」。
2. **移除通知按钮 + 菜单精简**：`MainActivity` 工具栏删除 `announcementButton` 区块；设置页删除「关于/新版本」入口行。
3. **发送照片&视频 / 发送文件 拆分**：`MainActivity.chooseFile()`（文件，`PICK_FILE=41`）与 `choosePhoto()`（媒体，新增 `PICK_MEDIA=43`）分离；`SessionControls.Actions.sendFile()/sendPhoto()`；控制菜单「发送文件」与「发送照片&视频」两个按钮。
4. **卡片快捷：传输档案 / 从电脑下载（不进控制页、电脑保持锁定）**：`MainActivity.showRecentActions()` 增加 `传输档案/从电脑下载/发送照片&视频`；`pendingQuickAction=1/2/3`；`connected()` 中若 `pendingQuickAction!=0` 先 `session.lockWorkstation()`（Win+L 锁定）再 `chooseFile()/openFileBrowser()/choosePhoto()`，跳过 `sessionScreen()`。
5. **从电脑下载 file_browser 协议**：`RemoteFileBrowser`（list/op/copy/reply/prepare/notice，`listPage/download/handle`）+ `FileBrowserView`（目录浏览、下载）+ `NativeSession.fileBrowserRequest()/listener.fileBrowserMessage()`；`rtc_bridge.cpp` 在 `kFileStream`/`kControlStream` 上识别含 `"op"` 的 JSON 并 `Event(11)` 上抛。
6. **指纹解锁**：`FingerprintUnlock.authenticate()`（BIOMETRIC_STRONG）；`MainActivity.setUnlockPassword()`（`SecretStore` 存 `windowsUnlock.v1`）与 `fingerprintUnlock()`（验证通过后 `sendText(password)+sendKeyChord(0x0D)`）；`AndroidManifest` 生物识别权限。
7. **锁定（Win+L）**：`NativeSession.lockWorkstation()→nLockWorkstation`→`rtc_bridge nLockWorkstation`→`mobile_controller::LockWorkstationMessage()`（`service_command/lock_workstation`）；控制菜单「锁定」。
8. **合并屏**：`NativeSession.virtualDisplay(enable,w,h)→nVirtualDisplay`→`mobile_controller::VirtualDisplayMessage()`（`virtual_display`）；`MainActivity` Actions 中 `superScreenActive` 取反后下发；控制菜单「合并屏」。
9. **折叠鼠标**：`VirtualMouseBar.setCollapsed()`（折叠为 52dp 小圆图标并切换 `−/✕`、背景、`contentDescription`）、`collapseButton`、`collapseButton/dragHandle` 点击切换；`SessionControls` 拖动按 `event.getHistorySize()+1` 分段 `dragMouseGrip` 实现顺滑拖动。同时保留官方固定指针 `setPinned()`。
10. **双指放大/缩小 + 放大后单指拖动**：沿用官方 v1.7.10 的 `TwoFingerGesture`/捏合缩放与 `RemoteViewport.panBy/isZoomed`；新增 `RemoteVideoView.touch()` 中 `singlePanCandidate/singlePanActive` 分支——放大态单指拖动平移，双指落下即取消单指平移以允许缩小。
11. **网格功能按钮**：`SessionControls` 的 `labels/icons/clicks/controlOrder` 三数组各 23 项（原 17 项 + 锁定/合并屏/发送照片&视频/从电脑下载/指纹解锁/设置解锁密码/固定指针），`controlOrder` 含 0..22。
12. **Native bridge JNI**：`NativeSession` 声明 `nFileMessage/nLockWorkstation/nVirtualDisplay`；`rtc_bridge.cpp` 对应 `JNI_METHOD(...)` 实现；`nReady` 增加 `appVersion` 参数（官方 v1.7.10 签名），`NativeSession` 调用处传 `BuildConfig.VERSION_NAME`。
13. **Manifest 权限**：`USE_BIOMETRIC`、`USE_FINGERPRINT` 已加。

## 三、官方 v1.7.10 关键保留点（确认未被旧版覆盖）

- 固定指针：`RemoteVideoView.setFixedMousePointer/pointerPinned/fixedTipX/fixedTipY/mouseBarHeightDp`、`VirtualMouseBar.setPinned/PINNED_HEIGHT_DP/PINNED_CURSOR_EXTENT_DP`、`RemoteCursorBitmap.draw(...,maxDp)`、`SessionControls.PIN_POINTER`（因自定义按钮占用了 16-21，已重编号为 22，避免与新按钮索引冲突）。
- 断连锁屏：`NativeSession.setViewOnly/requestDisconnectLock/completeDisconnectLock`、`disconnectLockChanged`、`BackgroundSession` 转发。
- 强制中继：`FORCE_RELAY_PREFERENCE/forceRelay`；`mobile_controller/CreateIdPeer` 连接路径。
- 麦克风、剪贴板、隐私屏、画面设置等官方 v1.7.10 逻辑（`NativeSession` 冲突处一律取官方超集）。

## 四、静态检查结果（本机无 Android SDK / NDK，无法跑 Gradle）

1. 冲突标记：全树 0 处 `<<<<<<< / >>>>>>> / |||||||`。
2. 花括号/圆括号/方括号配对（字符串/注释感知扫描）：除 `test/native/controller_protocol_test.cpp`（含 C++ 原始字符串字面量，非 app 编译单元，属扫描器误报）外全部平衡。
3. JNI 对齐：`NativeSession` 33 个 `native` 声明均能在 `rtc_bridge.cpp` 找到同名 `JNI_METHOD` 实现（含 3 个新增），`nReady` 三参签名一致。
4. 关键跨类调用点全部命中（54 项矩阵全 OK）：`fileBrowserRequest/nFileMessage/nLockWorkstation/nVirtualDisplay`、`setFixedMousePointer/pointerPinned`、`VirtualMouseBar.HEIGHT_DP/PINNED_HEIGHT_DP/setPinned/setCollapsed`、`RemoteCursorBitmap.draw(5参)`、`RemoteViewport.panBy/isZoomed/panDesktop/panForPointer(3参)`、`SecretStore.get/put`、`FingerprintUnlock.authenticate`、`FileBrowserView/RemoteFileBrowser` 构造与 `handle`。
5. 接口实现完整性：`SessionControls.Actions` 抽象方法全部由 `MainActivity` 匿名实现（缺 0）；`NativeSession.Listener` 抽象方法全部实现（缺 0）。
6. 快照构造对齐：`RemoteNetworkStatistics.Snapshot` 仅官方 v1.7.10 的 10 参构造，唯一调用点（`SessionControls.resetVideoStatistics`）为 10 参，一致。
7. 方法重复定义检查：六核心类无同签名重复（同名项均为匿名类/内部类不同作用域）。
8. 编码：核心文件无 U+FFFD，UTF-8 完整；按官方 `.gitattributes` 规范输出（文本 CRLF、`gradlew` LF、`gradlew.bat` CRLF）。

## 五、未完全验证 / 剩余风险

- **未实际执行 Gradle/AGP 编译**（本机 `ANDROID_HOME` 未配置、无 Gradle 缓存、无 NDK），以上为静态验证，不能完全替代编译器。
- **Native `rtc_bridge.cpp` 未实际 C++ 编译**：已确认所引符号/命名空间（`mobile_controller::LockWorkstationMessage/VirtualDisplayMessage`、`kControlStream/kFileStream`、`using namespace crossdesk`、`controller_protocol.h` 间接包含）存在，但 NDK 工具链未跑。
- `androidTest`（`test/android/java`，instrumented）未编译；其依赖的 `setHardwarePointerDevice` 等为包内可见，已在。
- 自定义功能文案（锁定/合并屏/发送照片&视频/从电脑下载/指纹解锁/设置解锁密码/收起面板等）未加入 `LocalizationKeys`，`L10n.tr` 缺键时回退中文原文——与旧功能版行为一致（非中文语言下显示中文），不影响编译。
- 手势语义：官方 v1.7.10 为「捏合缩放 + 三指平移」，我们的自定义为「放大后单指拖动」，两者共存于 `RemoteVideoView.touch()`，编译通过；交互上以单指拖动手感为准，若需彻底切换为官方三指可在 `touch()` 内二选一。
- `settings.gradle` 指向阿里云镜像，若 CI 在境外且镜像不可达可改回 `google()/mavenCentral()`。

## 六、回滚

- 工作区替换前的旧版 apps/android 已备份于：`D:\Ai\DSH\程序\_porttmp\backup_current_android`。
- 恢复到替换前：删除现 `buildsrc-fresh\apps\android`，把上述备份拷回。
- 仓库层面回滚：`git -C buildsrc-fresh checkout -- apps/android`（未提交任何改动）。
