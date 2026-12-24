# PasteClone

A native macOS clipboard manager prototype: inspired by Paste's bottom card rail and Quick Paste interaction, covering clipboard history, search, OCR, snippets, smart lists, Paste Stack, text transformations, and local backups.

> Current version **0.7.1** · macOS 14+ · Swift (AppKit + SwiftUI) · SQLite + FTS5 · no third-party dependencies · macOS only
>
> This project is an independent prototype, not affiliated with Paste or PasteNow, and does not include their source code or assets.

![Main panel](screenshots/panel-0.6.3.png)

## 功能亮点

### 捕获与内容类型
- 菜单栏常驻，全局快捷键呼出（默认 `⌘⇧V`，可在设置中自定义）
- 轮询系统剪贴板，支持文本、富文本（RTF/HTML）、链接、图片、文件和颜色值
- 来源 App 记录与重复内容去重
- 忽略临时/机密/自动生成/远程剪贴板标记
- 安全输入状态下暂停采集，并自动忽略常见密码管理器
- 可在设置中选择要排除的 App，支持搜索和手动编辑 Bundle ID

### 搜索与筛选
- SQLite FTS5 trigram 全文搜索，短查询自动回退 LIKE
- 类型筛选：全部 / 文本 / 链接 / 图片 / 文件 / 片段
- 来源 App、时间（今天 / 最近 7 天 / 最近 30 天）和“仅置顶”筛选
- 可将当前搜索与筛选保存为智能列表
- 智能列表支持来源 App、内容类型、文本、日期和置顶条件，支持 AND/OR

### 粘贴体验
- 单击等待双击间隔后粘贴，或设置为“单击只选中，双击才粘贴”
- 直接粘贴到当前 App，或切换为“仅复制到剪贴板”
- Paste 风格的“粘贴到…”目标 App 选择器（含右键菜单）
- 多选粘贴：文本按换行合并，文件/图片批量写入
- Quick Paste：`⌘1–9` / `⇧⌘1–9`
- **Paste Stack**：按顺序粘贴多个条目，支持进度、下一项、全部剩余项、上下移动、倒序和清空

### 条目、列表与片段
- 普通列表 / 智能列表；列表支持颜色、图标和手动排序
- 自定义列表内可上移/下移条目；拖动卡片可落到列表芯片
- 支持置顶、删除、打开链接/文件/图片
- `⌘E` 编辑正文或 OCR 文本，`⌘R` 重命名，`⌘N` 新建文本
- 片段（Snippets）独立于历史清理，支持 `{date}`、`{time}`、`{datetime}`、`{clipboard}` 占位符
- 本地 OCR：复制图片后自动识别文字并加入搜索

### 文本转换 / Quick Actions
- 右键条目 →“快速处理”，对文本或图片 OCR 做本地转换
- 清理首尾空白、合并连续空行、按行排序、行去重、大小写转换
- JSON 格式化 / 压缩、URL 移除跟踪参数、转 Markdown 链接、Base64 编解码
- 转换先显示预览和字符数变化，可选择“复制结果”或“替换原条目 / 片段内容 / OCR 文字”

### 界面与数据
- 底部悬浮面板、材质卡片轨道、悬停预览、Quick Look 大预览
- 多选（点击 / Shift / 方向键 / `⌘A`）与键盘操作
- 窗口可拖动缩放；设置中可开启 Compact Mode
- 右侧预览自动截断超长文本（默认前 2,500 字符或前 45 行），避免大段代码造成卡顿
- JSON 备份导入/导出（文本、片段、列表、智能列表、归属关系和图片数据）
- 历史保留时长、数量上限与清理
- 可自定义主快捷键和粘贴栈快捷键

## 截图

| 设置 | 列表管理 |
| --- | --- |
| ![设置](screenshots/settings.png) | ![列表管理](screenshots/lists-manager.png) |

![片段编辑器](screenshots/snippet-editor.png)

## 快速开始

### 运行构建产物

从 GitHub Releases 推荐下载 `PasteClone-0.7.1.dmg`：打开镜像后，把 **PasteClone** 拖到 **Applications（应用程序）** 文件夹。

也可以下载 `.pkg` 双击安装（自动装到 Applications），或下载 `.zip` 解压后手动拖入 Applications。

首次使用自动粘贴需要在 **系统设置 → 隐私与安全性 → 辅助功能** 中勾选 PasteClone。未授权时，单击/回车只会复制到剪贴板并显示提示。如果首次打开提示“无法验证开发者”，请右键点击应用并选择“打开”。

### 从源码构建

需要 macOS 14+ 和 Xcode Command Line Tools：

```bash
xcode-select --install   # 如果还没有安装
cd PasteClone
./scripts/build.sh       # 编译 → 自测 → 生成 App / ZIP / DMG / PKG
open dist/PasteClone.app
```

产物：

- `dist/PasteClone.app`
- `dist/PasteClone-<version>.zip`
- `dist/PasteClone-<version>.dmg`（拖到 Applications）
- `dist/PasteClone-<version>.pkg`（自动安装到 Applications）

版本号统一从 `Resources/Info.plist` 的 `CFBundleShortVersionString` 读取。更完整的打包与发布说明见 [docs/PACKAGING.md](docs/PACKAGING.md)。

## 快捷键

| 操作 | 快捷键 |
| --- | --- |
| 全局呼出/隐藏面板 | `⌘⇧V`（可自定义） |
| 粘贴粘贴栈下一项 | `⌥⌘V`（可自定义） |
| 直接粘贴选中条目 | `↩`；或双击卡片立即粘贴 |
| 以纯文本粘贴选中条目 | `⇧↩` |
| 仅复制选中条目 | `⌥↩` 或 `⌘C` |
| Quick Paste 第 1–9 条 | `⌘1` … `⌘9` |
| Quick Paste 为纯文本 | `⇧⌘1` … `⇧⌘9` |
| 在搜索框和结果之间切换 | `Tab` |
| 方向键选择 / 扩展选择 | `↑↓←→` / `Shift` + 方向键 |
| 多选 | `⌘` 点击切换，`Shift` 点击选择区间 |
| 全选 / 选择首尾 | `⌘A` / `⌘↑` `⌘↓` |
| 切换上/下一个列表 | `⌘←` / `⌘→` |
| Quick Look 大预览 | `Space` |
| 置顶 / 删除 | `⌘P` / `⌘⌫` |
| 编辑 / 重命名 / 新建文本 / 打开 | `⌘E` / `⌘R` / `⌘N` / `⌘O` |
| 聚焦搜索 / 打开设置 | `⌘F` / `⌘,` |
| 清空搜索或关闭面板 | `Esc` |

搜索框聚焦且已有查询时，第一次 `↩` 只是把焦点移到结果区，第二次 `↩` 才粘贴；`⌥` 单击卡片只选中、不粘贴。完整说明见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。

## 数据与隐私

- 默认数据目录：`~/Library/Application Support/PasteClone/`
  - `PasteClone.sqlite`（SQLite，WAL 模式）
  - `Images/`（图片文件）
- 数据全部保存在本机，没有网络或遥测
- 使用 `--data-dir PATH` 可指定隔离的数据目录
- 当前没有应用锁、数据库加密或 iCloud 同步

## 测试

```bash
# 构建脚本会自动执行
./scripts/build.sh

# 也可以直接运行无界面自测
dist/PasteClone.app/Contents/MacOS/PasteClone --self-test --data-dir /tmp/pasteclone-test
```

自测覆盖数据库迁移、FTS 搜索、清理、列表、智能列表、筛选、编辑、粘贴栈和 JSON 备份等。自测使用独立的数据目录，不会访问默认剪贴板历史。

## 项目结构

```text
PasteClone/
├─ Sources/
│  ├─ main.swift          命令行参数、自测或 App 启动
│  ├─ App/                应用生命周期、设置、快捷键、HUD、权限
│  ├─ Capture/            剪贴板监听、捕获、OCR、写回粘贴板
│  ├─ Data/               模型、SQLite、FTS5、备份
│  ├─ UI/                 AppKit 控制器与 SwiftUI 视图
│  └─ Debug/              演示数据与无界面自测
├─ Resources/             Info.plist、AppIcon.icns
├─ scripts/               构建与图标生成脚本
├─ screenshots/           README 截图
├─ docs/                  架构、开发、打包与路线图
├─ .github/workflows/     macOS 构建与标签发布 workflow
└─ dist/                  本地构建产物（已 gitignore）
```

更详细的分层和关键流程见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 平台支持与打包

| 平台 | 状态 | 产物 |
| --- | --- | --- |
| macOS 14+ | 支持 | `PasteClone.app` / `.zip` |
| Windows | **暂不支持** | 无 |
| iOS | 暂不支持 | — |

当前工程完全基于 macOS 的 AppKit、Carbon 热键、Vision OCR 和 NSWorkspace；**Windows 无法直接编译或打包**。如果后续要做 Windows 版，建议用 Tauri 2 重写 UI 壳并复用 SQLite 数据模型。详细方案、Mac 签名/公证注意事项和 GitHub Actions 发布说明见 [docs/PACKAGING.md](docs/PACKAGING.md)。

本仓库的 CI 只在 macOS runner 上运行；推送 `v*` 标签（且标签与 `Info.plist` 版本一致）时会自动构建附件并创建 GitHub Release。

## 文档

- [架构与数据模型](docs/ARCHITECTURE.md)
- [开发、调试与提交指南](docs/DEVELOPMENT.md)
- [打包与发布（macOS / Windows 现状）](docs/PACKAGING.md)
- [路线图](docs/ROADMAP.md)
- [更新日志](CHANGELOG.md)
- [贡献指南](CONTRIBUTING.md)

## 已知限制

- 仍是原型：ad-hoc 签名，未做 Developer ID 签名、公证、App Sandbox 或自动更新
- 仅构建当前机器架构（Apple Silicon 或 Intel）；尚未提供 universal binary
- 未接入 iCloud 同步、iOS 端、登录/付费
- 未实现应用锁、数据库/图片静态加密
- 备份中的文件条目只保存路径，不复制原文件
- 粘贴栈在当前会话内保存，重启后清空
- 条目拖拽重排、富文本编辑和图片裁剪尚未实现

## 许可与声明

本项目采用 [MIT 许可证](LICENSE) 开源，Copyright © 2026 feyounger。

你可以在遵守 MIT 许可证的前提下自由使用、修改、分发和再许可本项目，包括商业用途；分发时请保留版权声明与许可声明。

Paste 是 Paste Team ApS 的产品，PasteNow 是 Tutu Studio 的产品。本项目与其无关联，仅作为剪贴板管理器的独立技术原型；仓库不包含上述产品的代码或资源。
