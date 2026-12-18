# 打包与发布

## 平台支持矩阵

| 平台 | 状态 | 产物 | 说明 |
| --- | --- | --- | --- |
| macOS 14+ | ✅ 支持 | `PasteClone.app`、`.zip`、`.dmg`、`.pkg` | 当前唯一的可构建平台 |
| Windows | ❌ 暂不支持 | — | 当前代码是 AppKit/Carbon/Vision 原生实现，不能直接编译 |
| iOS | ❌ 暂不支持 | — | 没有 iOS target |

**重要：本仓库目前没有 Windows 源码、Windows 构建脚本或 Windows CI。** 不要把 macOS 的 `.app` 或 `.zip` 当成 Windows 发布包。下文给出了 Windows 的方案建议，但那不是现已可用的功能。

---

## macOS 本地打包

### 前置条件

- macOS 14+
- Xcode Command Line Tools：
  ```bash
  xcode-select --install
  ```
- `swiftc`、`codesign`、`ditto`、`/usr/libexec/PlistBuddy`、`hdiutil`、`pkgbuild`、`productbuild`（都是系统工具）
- 可选：`osascript` 与 `SetFile` 用于为 DMG 写入 Finder 图标布局/卷图标；没有 GUI 时会自动跳过，仍生成可用的 DMG

不需要 Xcode 工程或额外包管理器。`scripts/build.sh` 会直接编译 `Sources/` 下所有 `.swift`。

### 一条命令构建

```bash
cd PasteClone
./scripts/build.sh
```

可调环境变量：

```bash
SWIFT_OPT=-Onone ./scripts/build.sh   # 更快的调试构建
SKIP_INSTALLERS=1 ./scripts/build.sh   # 只生成 app + zip，跳过 DMG/PKG
```

脚本步骤：

1. 从 `Resources/Info.plist` 读取 `CFBundleShortVersionString` 作为版本号（唯一来源）。
2. 用 `swiftc -swift-version 5 -target $(uname -m)-apple-macosx14.0` 编译所有 Swift 文件。
3. 组装 `dist/PasteClone.app`，写入 `Info.plist`、`PkgInfo` 和 `AppIcon.icns`。
4. 用稳定的 ad-hoc designated requirement 签名：
   `=designated => identifier "com.local.PasteClone"`。
5. 运行无界面自测（独立数据目录 `.build/selftest-data`）。
6. 清理旧的 zip/dmg/pkg，用 `ditto -c -k --keepParent` 生成 zip。
7. 调用 `scripts/package-dmg.sh`：生成带 Applications 快捷方式的 UDRW 镜像，写入自定义背景与 Finder 布局，再压缩为只读 UDZO DMG。
8. 调用 `scripts/package-pkg.sh`：用 `pkgbuild --component` 把 App 安装到 `/Applications`，再通过 `productbuild` 加入欢迎页/完成页。

产物：

- `dist/PasteClone.app`
- `dist/PasteClone-<version>.zip`
- `dist/PasteClone-<version>.dmg`
- `dist/PasteClone-<version>.pkg`

### DMG 安装镜像

`dist/PasteClone-<version>.dmg` 使用标准拖拽安装体验：

- 卷内包含 `PasteClone.app`、指向 `/Applications` 的 `Applications` 快捷方式和 `INSTALL.txt`
- 背景 `Resources/dmg-background.png` 带“Drag to Applications”箭头
- 若 Finder 脚本可用，会写入 `.DS_Store` 来设置图标位置/背景；不可用时脚本会打印警告并继续生成普通布局，CI 不会失败
- 可单独重建：`./scripts/package-dmg.sh dist/PasteClone.app <version> dist/PasteClone-<version>.dmg`

### PKG 安装包

`dist/PasteClone-<version>.pkg` 适合“双击后按 Installer 提示继续”的自动安装体验：

- 组件包使用 `pkgbuild --component ... --install-location /Applications`
- 产品包使用 `productbuild`，带 `Resources/pkg/welcome.html` 与 `conclusion.html`
- 验证：`pkgutil --payload-files dist/PasteClone-<version>.pkg | head`
- 可单独重建：`./scripts/package-pkg.sh dist/PasteClone.app <version> dist/PasteClone-<version>.pkg`
- 当前是未签名（App 为 ad-hoc 签名）的安装包；新电脑首次打开仍可能被 Gatekeeper 拦截，需右键 → 打开或到“系统设置 → 隐私与安全性”放行

### 架构

- 在 Apple Silicon 上编译为 `arm64`（最低部署版本 macOS 14）。
- 在 Intel 上编译为 `x86_64`。
- **当前脚本不生成 universal binary**，也没有自己的 CI 架构矩阵。要在 Apple Silicon 上分发 Intel 版本，建议在 Intel runner 上构建（或后续改成分别编译 `arm64`/`x86_64` 后用 `lipo -create` 合并，再签名）。
- 在 GitHub Actions 上，产物架构取决于 runner 的操作系统镜像；下载后请用 `file`/`lipo -info dist/PasteClone.app/Contents/MacOS/PasteClone` 检查。

## 分发、签名和辅助功能

当前是 **ad-hoc 签名**，只适合本机开发和原型验证：

- 别的 Mac 从网络下载 zip 后，Gatekeeper 可能提示“未验证的开发者”。本地测试可以右键 → 打开，或临时移除隔离属性（`xattr -dr com.apple.quarantine ...`）；这不是长期的公开发行方案。
- 要让授权在本机重建后继续生效，脚本固定了 Bundle ID 约束的 designated requirement。若你改了 Bundle ID、签名身份或 bundle 路径，辅助功能授权很可能需要重新授予。
- 授权异常时：在 **系统设置 → 隐私与安全性 → 辅助功能** 移除 PasteClone 后重新添加；或在终端执行 `tccutil reset Accessibility com.local.PasteClone` 后重新授权。

正式对外 macOS 分发需要：

1. Apple Developer Program 的 Developer ID Application 证书。
2. 使用 `codesign --options runtime --timestamp` 和 Hardened Runtime 签名；如果将来启用 App Sandbox，需要单独处理权限/entitlements。
3. `xcrun notarytool submit PasteClone.zip --wait` 提交公证，再用 `xcrun stapler staple` 给 App 盖上公证票据；DMG 可用 Developer ID Application 签名，PKG 需要 Developer ID Installer 证书签名，然后对相应产物公证。
4. 将上述步骤接入 release workflow 的 secrets（不要提交证书或密码）。
5. 再考虑 Sparkle 自动更新、版本更新日志与崩溃收集。

仓库当前没有配置这些 secret 和正式签名脚本，`build.sh` 只做 ad-hoc 签名。

## GitHub Actions

仓库自带两个 workflow：

### `.github/workflows/build.yml`

- 触发：push 到 `main`、pull request、手动 `workflow_dispatch`
- 运行：`macos-latest`，执行 `./scripts/build.sh`
- 上传 artifact：`PasteClone-<commit>.zip`、`.dmg`、`.pkg`（Actions 附件，不是正式 Release）
- 不做 Developer ID 签名/公证

### `.github/workflows/release.yml`

- 触发：推送 `v*` 标签
- 先检查 tag 与 `Info.plist` 的 `CFBundleShortVersionString` 一致（例如 tag `v0.6.2` 对应 `0.6.2`）
- 执行构建、自测，然后用 `gh release create` 发布 zip / dmg / pkg 并生成 release notes
- 需要 workflow 的 `contents: write` 权限（文件里已经声明）
- 需要在仓库 Settings → Actions → General 中允许 Actions 创建 release（通常是默认允许的）；如果组织策略禁用 `GITHUB_TOKEN` 写入，改用手动发布或配置 fine-grained PAT

### 发布一个新版本的流程

1. 更新 `Resources/Info.plist` 的 `CFBundleShortVersionString` 和 `CFBundleVersion`。
2. 更新 `CHANGELOG.md`，必要时更新 README/截图。
3. 本地跑一次 `./scripts/build.sh`，确认 `SELF TEST PASSED`。
4. 提交并推送，打 tag：
   ```bash
   git tag v0.7.1
   git push origin v0.7.1
   ```
5. 等待 Actions 完成，在 GitHub Releases 下载 `PasteClone-0.7.1.dmg` / `.pkg` / `.zip`。Release 说明里请明确写“仅支持 macOS 14+”。

### 手动发布（不用 Actions）

```bash
./scripts/build.sh
gh release create v0.7.1 dist/PasteClone-0.7.1.zip dist/PasteClone-0.7.1.dmg dist/PasteClone-0.7.1.pkg --title "PasteClone v0.7.1" --generate-notes
```

或者直接在 GitHub 网页创建 Release，把 zip / dmg / pkg 拖进去。**不要提交 `dist/` 到 git**（已在 `.gitignore`）。

---

## Windows 现状与后续方案

### 为什么现在不能打包 Windows 版

本项目是 Swift + 系统 frameworks 的 macOS 原生实现，强依赖：

- AppKit / SwiftUI 的 macOS 窗口与菜单
- Carbon `RegisterEventHotKey` 全局热键
- `NSPasteboard` 剪贴板接口
- Vision 图片 OCR
- `NSWorkspace` 前台 App 追踪
- `CGEvent` 发送 `⌘V`、`SMAppService` 登录项
- `codesign` / TCC 辅助功能授权路径

Swift 语言本身可在 Windows 运行，但上述框架/API 大多没有 Windows 等价实现；当前仓库也没有任何 Windows UI 或 Windows 自测。**在 Windows 上运行 `swift build` 或复制 `build.sh` 都不会得到可用 App。**

### 如果以后要做 Windows 版

推荐顺序：

| 方案 | 适合度 | 说明 |
| --- | --- | --- |
| **Tauri 2 + Rust 核心** | 推荐 | UI 用 Web 前端，系统能力在 Rust 中实现；跨平台 installer 支持较好；SQLite 数据模型可以复用 |
| Electron + better-sqlite3 | 可行 | UI 开发快，但安装体积和内存占用更大 |
| Avalonia / .NET | 可行 | 原生控件体验好，但需要另写完整 C# 版本 |
| Swift Windows | 不推荐 | UI、热键、OCR、粘贴注入都要重写；Swift 的 Windows 生态和打包工具链仍不成熟 |

Tauri 2 路线需要补齐的平台能力：

- 剪贴板监听：Windows clipboard API / `WM_CLIPBOARDUPDATE`；macOS 继续用 `NSPasteboard`
- 全局快捷键：Tauri global-shortcut 插件；macOS 可继续沿用 Carbon 实现或统一插件
- 活动窗口与目标 App：Win32 `GetForegroundWindow`/进程信息；macOS 用 `NSWorkspace`
- 自动粘贴：Windows `SendInput` 发送 Ctrl+V；macOS 继续用 `CGEvent` / 辅助功能
- OCR：Windows.Media.Ocr 或 Tesseract；macOS 用 Vision
- 登录项、权限、托盘菜单：各平台分别实现
- 数据库 schema 与备份 JSON 可以共用，但要用 Rust 或前端侧 SQLite 实现

尚未搭建脚手架；**在真正有 Windows 实现之前，不应向仓库添加假的 `build-windows.ps1` 或 Windows workflow**。如果走 Tauri 路线，届时通常用：

```bash
npm ci
npm run tauri build
# Windows 产物：src-tauri/target/release/bundle/msi/*.msi（或 NSIS *.exe）
# macOS 产物：src-tauri/target/release/bundle/dmg/*.dmg
```

Windows 公开发行还需要 Authenticode 代码签名证书（EV 或普通），并各自配置 `windows-latest` / `macos-latest` 的构建任务。当前工作流只做 macOS。

---

## 交付前检查

- [ ] `Resources/Info.plist` 版本号、CHANGELOG、git tag 一致
- [ ] 构建、自测、App 启动检查通过
- [ ] 发布说明标明支持平台（目前仅 macOS 14+）和架构（arm64 或 x86_64）
- [ ] 不把 `.build/`、`dist/`、`.DS_Store`、用户数据或证书提交到仓库
- [ ] 公开分发前替换 ad-hoc 签名为 Developer ID + Hardened Runtime + 公证
- [ ] 若要自称支持 Windows，先有可运行的 Windows 构建和自测；否则在 README/Release 里明确“仅 macOS”
