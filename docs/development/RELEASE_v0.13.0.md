# JavArchive Connect v0.13.0 Preview

首个公开预览版本，面向获准的普通本地结构化资料。不是 v1.0.0 正式版。

## 亮点

- 独立 Python / Web / 桌面工作台与 SwiftUI 原生客户端。
- 本地搜索、收藏、状态、清单、私人笔记与明确选择保存。
- MD / JSON / CSV / PDF 文件导出；紧凑 JSON 双向交换。
- Obsidian 本地文件交付；Notion 已授权连接的显式新增与回执。
- 原生主题、Keychain、文件保护属性、系统分享与后台遮挡。
- 本机只读宿主接口及插件生命周期。

## 下载

- JavConnect-0.13.0-unsigned-arm64.ipa：iOS/iPadOS 17+ 设备版，**未签名**，不能直接安装。
- javarchive_connect-0.13.0-*.whl：Python 3.12+ 安装包。
- SHA256SUMS.txt：校验所有二进制资产。
- BUILD-INFO.txt：版本、架构、签名状态、源码提交及 Xcode 版本。

使用自己的合法开发者签名进行设备安装测试；不要上传证书、私钥或描述文件。参见 [README](https://github.com/Darkspace-As/JavArchive-Connect#下载与安装)。

## 验收与限制

原始 v0.13.0 候选的六项 CI 和 iPhoneOS ARM64 构建通过；发布自动化还要求 main 对应源码提交的 CI 成功并重新构建、校验资产。未完成真实 iPhone/iPad 安装、真实 Notion OAuth/写入、原宿主适配、完整私人状态跨端迁移或完整敏感历史审计。PDF 字形显示、系统文件保护和 Keychain 需真机验证。原生 Notion 仍为手动授权连接，不是 OAuth 浏览器登录。只处理获准的普通本地非露骨资料，无真实外部来源连接。公开预览不代表已经授予开源许可证。
