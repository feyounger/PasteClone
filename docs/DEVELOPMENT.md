# 开发、调试与提交指南

## 环境

- macOS 14 或更新版本
- Xcode Command Line Tools（`xcode-select --install`）；不需要完整 Xcode 工程
- Swift 5 language mode（当前使用 Swift 6 编译器）
- 系统自带 SQLite、SQLite FTS5 与 Vision

当前成形环境：macOS 26.6.2 arm64、Swift 6.3.3 命令行工具。未安装第三方 Swift 包，也没有 Package.swift 或 Xcode 工程文件；`scripts/build.sh` 直接用 `swiftc` 编译 `Sources/` 下全部 `.swift`。

## 构建与测试

```bash
# 编译、生成 App、ad-hoc 签名、自测并打 zip
./scripts/build.sh

# 更快但未优化的构建
SWIFT_OPT=-Onone ./scripts/build.sh

# 单独运行无界面自测（使用临时数据目录）
dist/PasteClone.app/Contents/MacOS/PasteClone --self-test --data-dir /tmp/pasteclone-test
```

构建产物在 `dist/`（已 gitignore）：

- `dist/PasteClone.app`
- `dist/PasteClone-<CFBundleShortVersionString>.zip`

`build.sh` 会删除 `dist/` 下旧的 `PasteClone-*.zip`，然后重新生成一个。不要手工修改 `dist/` 里的 App，它每次构建都会被覆盖。

## 版本号

`Resources/Info.plist` 是版本号的唯一来源：

```xml
<key>CFBundleShortVersionString</key>
<string>0.7.1</string>
<key>CFBundleVersion</key>
<string>13</string>
```

- `CFBundleShortVersionString` 同时用于 `--version`、`--help` 和 zip 文件名。
- 本地打包/发布前更新这两项。功能修复递增最后一位，较大的功能批次递增中间位。
- GitHub 标签发布要求 tag 与版本一致，例如 `v0.7.1`。

## 调试启动参数

以下参数在 `Sources/main.swift` 中解析，或由 `AppDelegate` 的启动参数处理。它们主要用于无界面自测、截图和演示；不会改变正常启动行为。

| 参数 | 作用 |
| --- | --- |
| `--data-dir PATH` | 使用隔离的数据目录（强烈建议测试时始终带上） |
| `--self-test` | 运行无界面数据库/搜索/列表/备份自测后退出 |
| `--demo-data` | 空库时插入示例内容（片段、图片 OCR、文件、颜色等） |
| `--show-panel` | 启动时打开面板 |
| `--show-settings` | 启动时打开设置窗口 |
| `--show-snippet-editor` | 启动时打开新建片段窗口 |
| `--show-lists-manager` | 启动时打开列表管理窗口 |
| `--screenshot PATH` | 打开面板并写出窗口截图后退出 |
| `--screenshot-settings PATH` | 打开设置并截图后退出 |
| `--screenshot-snippet-editor PATH` | 片段编辑器截图 |
| `--screenshot-lists-manager PATH` | 列表管理截图 |
| `--screenshot-delay SEC` | 截图前等待秒数（默认约 2.5） |
| `--select-list NAME` | 打开面板后选中名称匹配的列表 |
| `--select-row N` | 打开面板后选中第 N 行（调试/截图用） |
| `--help` / `--version` | 打印信息后退出 |

示例：

```bash
./dist/PasteClone.app/Contents/MacOS/PasteClone \
  --data-dir "$PWD/.build/demo" --demo-data --show-panel \
  --screenshot /tmp/pasteclone-panel.png --screenshot-delay 2.5
```

这些参数只应在本地测试使用；正常启动不带参数。演示/自测数据不会写入默认历史。

## 数据目录与重置

默认数据：

```text
~/Library/Application Support/PasteClone/
├─ PasteClone.sqlite        # items / lists / lists_items / smart_lists / items_fts
├─ PasteClone.sqlite-wal
├─ PasteClone.sqlite-shm
└─ Images/                  # 捕获的图片
```

- 测试请用 `--data-dir /tmp/...`，不要用默认库。
- 自测在构建脚本里使用 `.build/selftest-data`，每次重建并删除。
- 如果手动删库，请先退出 PasteClone，再删除整个 `PasteClone` 目录；不要只删 `.sqlite` 而保留 WAL 文件。
- 默认库升级到 schema v3 时会在副本上验证过，迁移只增加列、保留用户数据。

## 辅助功能权限与签名

- 测试粘贴/发送按键时需要“辅助功能”权限。
- 通过 LaunchServices 启动的 App（例如 `open -n -g -a dist/PasteClone.app --args ...`）会把 TCC 责任归属到 App；直接在终端以可执行文件路径启动时，`AXIsProcessTrusted()` 可能返回 false，这不代表 App 本身没有权限。
- 构建脚本使用稳定的 ad-hoc designated requirement：`identifier "com.local.PasteClone"`。同一 Bundle ID 下重新构建通常能复用已有辅助功能授权；若仍无效，到系统设置中移除旧的 PasteClone 条目后重新添加。
- 正式分发必须换成 Developer ID 签名并公证，见 [PACKAGING.md](PACKAGING.md)。

## 代码组织约定

- 新增源码放在 `Sources/App|Capture|Data|UI` 对应目录；`build.sh` 自动收集所有 `.swift`。
- 界面/键盘/粘贴编排在 `ClipboardPanelController`；新窗口和视图拆成独立文件，并尽量通过闭包回调和 `AppDelegate` 交互。
- 数据库公共方法必须通过串行的 `Database.queue` 访问；不要在 `queue.sync` 内再调用会再次 `queue.sync` 的公共方法（会死锁），需要内部查询时用私有的 `*Locked` 方法的模式。
- 更新 FTS 时调用 `replaceFTS(id:text:)`，并同步更新 `search_text`/`content_hash`。
- 设置值以 `PasteClone.` 为键前缀，加到 `AppSettings.Keys`；同时考虑写入默认值、通知 `.settingsDidChange`。
- 新增 UI 文案保持中文；代码注释简短说明“为什么”，而不是描述显而易见的“是什么”。
- 不引入第三方包或网络调用，除非单独讨论过。

## 添加数据库字段

1. 在 `Database.migrate()` 中根据原有 `PRAGMA user_version` 增加下一版本块；只增加列/表，保留旧数据。
2. 更新相应 `select`、`insert`、`update` 方法和模型字段（带默认值以兼容旧数据）。
3. 在 `SelfTest` 里加入迁移结果和行为断言。
4. 更新 `docs/ARCHITECTURE.md` 的 schema 表。
5. 运行 `./scripts/build.sh`（会跑自测）。

## 常见问题

### 粘贴跑到了旧的目标 App

App 切换必须监听 `NSWorkspace.shared.notificationCenter` 的 `didActivateApplicationNotification`，不能监听 `NotificationCenter.default`。0.6.2 修复过这个问题：通知在错误的中心上永远不来，`lastExternalApp` 会停在启动时的前台 App。打开面板时现在优先读取当前前台外部 App，再回退到 `lastExternalApp`。

### 双击总是第二次点不到同一张卡片

鼠标选择时不要滚动卡片轨道。旧问题出在点击后调用 `requestScroll()` 自动居中，导致第二次点击落到其它卡片；现在鼠标选择走 `setSelection(..., scroll: false)`，键盘选择仍会滚动定位。

### 悬停大文本时发卡

`ItemPreviewView` 对超长文本只布局前 2,500 字符或前 45 行，并按条目内容签名缓存预览；不要移除该限制，否则数万字符会让一次布局耗时接近 1 秒。如果确实需要完整预览，另开编辑器窗口，不要在悬停路径上渲染全文。

### 设置/列表窗口打开时

设置窗口通过 SwiftUI `Form` 分页；列表管理窗口打开时条目的外部编辑可能被面板隐藏。测试这些窗口时用 `--show-settings` 或 `--show-lists-manager` 配合独立 `--data-dir`。

## 提交前检查

- [ ] `./scripts/build.sh` 成功，`SELF TEST PASSED`
- [ ] 手工检查与本次改动相关的 UI（可附截图）
- [ ] 没有把临时数据、`.build/`、`dist/`、`.DS_Store` 或用户剪贴板内容加入版本控制
- [ ] 新功能/修复同步更新相关文档（README、ARCHITECTURE、CHANGELOG、PACKAGING）
- [ ] 未改变 Bundle ID 或签名方式时，确认辅助功能授权仍可用；若改动则需要更新迁移说明
- [ ] 不要提交生成的 `.zip` 或 `.app`（由 GitHub Release/CI 产出）

## 第一次推送到 GitHub

如果本地还没有 git 仓库（当前工作副本就是这样）：

```bash
cd PasteClone
git init -b main
git add .
git status                 # 确认 dist/、.build/、.DS_Store 不在待提交列表里
git commit -m "chore: prepare PasteClone 0.7.1 for GitHub"
git remote add origin git@github.com:<your-account>/<your-repo>.git
git push -u origin main
```

推送前请在 GitHub 仓库的 **Settings → Actions → General** 允许 Actions 运行；`.github/workflows/build.yml` 会在 push / PR 时构建并上传 zip，`.github/workflows/release.yml` 会在推送 `v*` 标签时创建 Release。本项目采用 MIT 许可证，详见仓库根目录的 `LICENSE`。

## 相关文件

- [ARCHITECTURE.md](ARCHITECTURE.md) — 模块、流程、数据模型
- [PACKAGING.md](PACKAGING.md) — 本地打包、CI、签名公证、Windows 现状
- [ROADMAP.md](ROADMAP.md) — 后续功能优先级
- [CHANGELOG.md](../CHANGELOG.md) — 版本变更
