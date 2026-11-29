# v0.10.5 iOS 设备构建与签名

本阶段构建普通本地资料工作台的 iOS/iPadOS 17+ 原生客户端，与 Python/Web 客户端独立。

## GitHub Actions 候选构建

iOS Device Package 工作流在涉及 native 的 PR 中自动执行设备构建，并提供手动触发（工作流进入默认分支后）。使用 macOS 标准运行器、XcodeGen、Release、iphoneos SDK、generic iOS device，不读取任何签名 secrets，不修改仓库可见性或计费。

工作流输出临时 artifact ZIP（保留 7 天），其中包含 JavConnect-VERSION-unsigned-arm64.ipa、SHA256SUMS.txt 和 BUILD-INFO.txt。脚本检查 Info.plist 的 iPhoneOS、arm64、Mach-O platform IOS、ZIP 完整性及无 embedded.mobileprovision/_CodeSignature；不是正式签名检查。下载后先解开外层 artifact ZIP，再核对 IPA SHA256。未签名包不能直接安装到普通 iPhone，也不是 App Store/TestFlight 包。不会自动发布 GitHub Release。

## 本机 Mac 构建

安装适配的 Xcode 和 XcodeGen，从仓库根目录执行：

```sh
brew install xcodegen
bash native/scripts/build-device-ipa.sh ./device-output
```

输出目录必须不存在。脚本只生成未签名候选包。依赖自己的合法签名与设备授权完成安装。

## 使用自己的 Apple 开发者签名

在 Mac 上执行：

```sh
bash native/scripts/prepare-assets.sh
cd native
xcodegen generate
open JavConnect.xcodeproj
```

选择 JavConnect target > Signing & Capabilities，选自己的 Team，设置自己的唯一 Bundle Identifier（工程默认 org.javconnect.local），启用自动管理签名。连接并选择本人已授权的设备，在 Xcode 中 Run；若使用有权导出的开发/Ad Hoc 配置，选择 Any iOS Device，Product > Archive，然后在 Organizer 中选择适合注册设备的分发选项导出。Apple 的许可和配置决定可用导出选项。不要上传 .p12、私钥、密码、个人描述文件或 Apple ID 凭证。重新生成工程会重置手动修改，签名配置由操作者在本机管理。

Apple 官方说明：https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices

## 验收边界

设备编译和 IPA ZIP 校验不是签名验证、安装验证或真机运行。尚未提供签名 IPA、TestFlight、App Store 发布、真实 Notion OAuth 登录或真实设备验收。需先验收 PR #15，再合并此候选；不允许绕过失败的 CI。

自 v0.14.0 候选起，原生构建先执行 `bash native/scripts/prepare-assets.sh`（在仓库根目录），生成 1024×1024 原创 RGB AppIcon.png。设备打包脚本会自动生成并校验图标，检查 CFBundleIconName 及 Assets.car。生成图片不提交；Swift 源文件和 asset catalog 配置纳入版本控制。

v0.15.0 候选改用九款用户提供的参考图。prepare-assets.sh 从版本化压缩参考图生成主图标、八个备用图标及九个设置页预览资源；设备包验证每一个备用图标的 Info.plist 声明。系统切换与自签安装兼容性仍需真机测试。
