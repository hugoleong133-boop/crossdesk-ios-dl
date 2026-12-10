# 玄控 macOS Intel 版（M7）

基线：CrossDesk v1.7.9-1-20261209  
构建：`.github/workflows/build-macos-intel.yml`（macos-15-intel / x86_64）

## 功能对照

| 功能 | 状态 | 实现位置 |
|---|---|---|
| 玄控名称/图标 | 已改 | `pkg_x64.sh`、`resources/macos/crossdesk.icns` |
| 合并屏 | 已实现 | `screen_capturer_sck_impl.mm`：`CaptureMergedFrame` + `SetSuperScreen` |
| 从电脑下载 | 桌面端已有 | `file_browser.slint` / `OpenFileManager` |
| 卡片快捷 传输档案 | 已加 | `device_card_actions.slint` → `action("file", id)` |
| 卡片快捷 从电脑下载 | 已加 | `device_card_actions.slint` → `action("download", id)` → `OpenFileManager` |
| Touch ID 自动解锁 | 已加 | `mac_touch_id.mm` + `SubmitSessionUnlock` 门禁 |
| 锁定 | 桌面端已有 | `peer_data_callbacks.cpp` service_command |
| 折叠鼠标/单指拖动 | 不适用 | Mac 使用原生鼠标/触控板 |

## 构建产物验收
```bash
bash apps/desktop/scripts/macos/verify_xuankong_macos.sh xuankong-macos-x64-*.pkg
```
检查：x86_64、CFBundleDisplayName=玄控、图标、合并屏/Touch ID 符号。

## 回归测试
1. 安装：卸载旧 CrossDesk → 安装玄控 pkg → 启动
2. 控制 Windows 被控端：连接、键鼠、剪贴板、文件传输、从电脑下载
3. 合并屏：打开三显示器被控端 → 点合并屏 → 画面为三屏外接矩形、可跨屏拖动；关闭恢复
4. 锁定：菜单「锁定远端」→ 被控端 Win+L
5. 自动解锁：连接锁屏 Windows → Touch ID 通过 → 自动输入保存密码
6. 卡片快捷：最近设备卡片 → 传输档案 / 从电脑下载
