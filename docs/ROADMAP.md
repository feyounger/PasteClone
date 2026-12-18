# Roadmap

这里记录计划中的功能方向，排序大致按“价值 / 实现成本”。当前版本 0.7.1，仍是本地原型。

## 下一步（建议优先）

- [x] 文本清理与转换：空白、行处理、JSON、URL 去跟踪参数、Markdown 链接、Base64 编解码（0.7.0）
- [ ] 智能内容识别：验证码、邮箱、电话、URL、JSON 等；验证码短时过期
- [ ] 搜索语法：`app:`、`type:`、`before:`/`after:` 及搜索命中高亮
- [ ] 自动本地备份：定时导出、保留最近 N 份
- [ ] 标签：一条内容多个标签，并让智能列表支持按标签筛选
- [ ] 自定义快捷动作、URL Scheme、Shortcuts / Raycast / CLI 接口
- [ ] 条目拖拽排序（当前自定义列表用右键上移/下移）

## 内容与交互增强

- [ ] 富文本预览与编辑
- [ ] 图片查看：缩放、旋转、裁剪、二维码识别
- [ ] OCR 语言选择、按区域识别
- [ ] 多窗口/置顶固定面板（Pinboard 式长期摆放）
- [ ] 备份文件选择：可选择内嵌文件或复制原文件
- [ ] 更细的列表能力：手动排序拖拽、批量操作、列表图标体系扩充

## 更长期

- [ ] Touch ID / 密码锁、锁定分类、敏感条目定时失效
- [ ] iCloud 同步（需要 Apple Developer 账号与 CloudKit 容器）
- [ ] iOS 键盘扩展、端到端同步
- [ ] Developer ID 签名、Hardened Runtime、公证、App Sandbox、自动更新
- [ ] 英文本地化、VoiceOver 完整标签
- [ ] 通用二进制（arm64 + x86_64）
- [ ] 可选 Windows 版本的独立架构（推荐 Tauri 2，见 [PACKAGING.md](PACKAGING.md)）

## 非目标（当前）

- 网页版 / 账号系统 / 付费授权流程
- 在 macOS 原型稳定前引入大量第三方依赖
- 未实现 Windows 核心能力就发布 Windows 安装包

如果你希望认领其中一项，请先开 issue 描述使用场景和范围，或直接按 [DEVELOPMENT.md](DEVELOPMENT.md) 的流程提交 PR。
