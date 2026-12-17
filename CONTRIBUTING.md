# Contributing

感谢愿意改进 PasteClone。这个项目目前是原生 macOS 原型，提交前请先看 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。

## Bug / 功能建议

开 issue 时请尽量提供：

- macOS 版本与架构（Apple Silicon / Intel）
- `swift --version` 与 Xcode Command Line Tools 版本
- 复现步骤、期望结果和实际结果
- 相关截图（不要包含真实密码、令牌或敏感的剪贴板内容）
- 如果问题只在使用 `--data-dir` 时出现，请说明；不要上传默认数据库

## Pull Request

1. Fork 并创建主题分支。
2. 保持改动聚焦；不要把重构与功能修复混在一个过大的 PR。
3. 运行 `./scripts/build.sh`，确保 `SELF TEST PASSED`。
4. UI 改动请附“改前/改后”截图；粘贴、键盘、权限相关改动请说明实际验证方式。
5. 涉及数据库的多写一步迁移与自测，并更新 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。
6. 更新相关文档（README、CHANGELOG、ROADMAP）。
7. 不要提交 `dist/`、`.build/`、`.DS_Store`、生成产物、用户数据或任何密钥/证书。

## 代码风格

- 4 空格缩进，沿用现有 Swift 5 language mode 写法。
- 不引入第三方依赖或网络调用，除非 issue 中已说明必要性。
- 数据库公共访问走串行队列；注意不要在 `queue.sync` 内再次调用公共方法造成死锁。
- 新增设置键使用 `PasteClone.` 前缀，并补上 `AppSettings` 默认值和变更通知。
- 面向用户的文案目前使用中文；保持易读、避免过度技术术语。

## 许可证

仓库尚未选择开源许可证。在添加 `LICENSE` 之前，PR 不自动构成任何许可证授权；维护者将补充许可证后，贡献按该许可证发布。
