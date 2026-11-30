# DRAFT — JavArchive Connect v0.21.0 Preview

> 审批前的发行说明草案，不代表已创建 v0.21.0 tag 或公开 GitHub Release。最终发布正文、tag 目标与附件清单以发布前提交用户审核的确切载荷为准。

面向 iOS/iPadOS 与 Python 工具链的预览候选，不是 `v1.0.0` 稳定版。

## 版本与内容

- JavConnect iOS/iPadOS：版本 `0.21.0`，build `10`。
- Python 项目与 SDK：版本 `0.21.0`。
- 预期附件：未签名 ARM64 IPA、Python wheel、`SHA256SUMS.txt` 与 `BUILD-INFO.txt`。
- 源码提交以 GitHub tag 目标和 IPA `BUILD-INFO.txt` 的 `commit` 字段为准；校验清单包含 IPA 与 wheel 的 SHA-256。

## 使用说明

IPA 是 iPhoneOS ARM64 未签名设备包，不能直接安装。设备所有者需使用自己合法可用的签名材料完成签名与安装；项目不收集或代管证书、私钥或 provisioning profile。参阅[构建与安装说明](../architecture/ios-installation.md)。

## 验收边界

CI、模拟器测试、IPA 构建、架构检查和 ZIP 完整性只能证明相应的自动化检查通过，不代表签名、真实设备安装或真机运行已经验收。签名真机测试目前待测。当前没有已核验且获准的在线数据来源；本候选不执行 JavDB 或其他外部目录请求，不伪装在线结果。

Preview 不代表已满足 `1.0.0` 的全部验收门槛，不代表 App Store/TestFlight 发布，也不授予项目或第三方内容的使用许可。
