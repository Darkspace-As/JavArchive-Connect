# iOS / iPadOS 设备构建、签名安装与使用

JavConnect 原生应用支持 iOS / iPadOS 17 及以上版本。设备构建会生成 **未签名** 的 ARM64 IPA；它用于后续由设备所有者自行签名和安装，不是可直接安装的 App Store、TestFlight 或已签名安装包。

## 已验证的 GitHub Actions 构建

主分支提交 `473fbbe8e9b20ba7c7f8445ba0c42b41836c8cd4` 的 [iOS Device Package 构建记录（run 46271272366）](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46271272366) 已成功生成设备包。该次运行上传的 artifact 名称为：

```text
JavConnect-unsigned-device-473fbbe8e9b20ba7c7f8445ba0c42b41836c8cd4
```

解开下载的 artifact ZIP 后，里面包括 `JavConnect-0.20.0-unsigned-arm64.ipa`、`SHA256SUMS.txt` 和 `BUILD-INFO.txt`。artifact 保留 7 天；下载需要登录 GitHub 并拥有此仓库的读取权限。GitHub Release 没有因此创建。artifact 过期后，可按下方步骤重新触发构建。

## 手动触发和下载

1. 登录 GitHub 并打开仓库的 **Actions** 页面。
2. 选择 **iOS Device Package** 工作流，点击 **Run workflow**，分支选择 `main`，然后启动运行。
3. 等待工作流成功后，打开这次运行页面，在 **Artifacts** 区域下载 `JavConnect-unsigned-device-<提交 SHA>`。下载的文件是外层 ZIP，须先解压一次。
4. 在解压后的目录校验 IPA：

   ```sh
   shasum -a 256 -c SHA256SUMS.txt
   ```

   `BUILD-INFO.txt` 记录版本、build 号、平台、架构、未签名状态、提交 SHA 及 Xcode 版本。Linux 也可使用 `sha256sum -c SHA256SUMS.txt`。

工作流在针对 `main` 的 PR 修改 `native/**` 或该 workflow 文件时也会自动运行。它使用 GitHub 托管的 `macos-15` runner 和 XcodeGen，按 Release 配置、iPhoneOS SDK、通用 iOS 设备构建；不读取签名 secrets，也不会自动创建 Release。

设备打包脚本会检查应用平台为 iPhoneOS、可执行文件架构为 arm64、Mach-O 平台为 iOS、IPA ZIP 完整性及应用图标资源，并确认包内没有 `embedded.mobileprovision` 或 `_CodeSignature`。这些是构建产物检查，**不是签名、安装或真机运行测试**。

## 在 Mac 本机生成未签名 IPA

需要安装含 iOS SDK 的 macOS/Xcode，并可通过 Homebrew 安装 XcodeGen。进入仓库根目录运行：

```sh
brew install xcodegen
bash native/scripts/build-device-ipa.sh ./device-output
```

`device-output` 必须是尚不存在的目录。成功后会在其中生成 IPA、`SHA256SUMS.txt` 和 `BUILD-INFO.txt`。脚本会生成所需图标资源及 Xcode 工程，并用 `CODE_SIGNING_ALLOWED=NO` 构建；此步骤不需要也不会使用证书、私钥或 provisioning profile。

## 使用自己的签名工具安装

未签名 IPA 不能直接安装到普通 iPhone 或 iPad。请在自己的 Mac 上使用自己选择的签名工具，并由自己提供合法可用的 Apple 开发者证书和与应用标识匹配的 provisioning profile；若 profile 限定设备，目标设备也必须已包含在授权范围内。按签名工具的说明完成签名与安装，并处理设备上的系统信任提示。不要把证书、私钥、密码、描述文件或 Apple ID 凭证上传到仓库或发送给他人。

工程默认 Bundle Identifier 为 `org.javconnect.local`。如果签名工具修改应用标识，签名配置必须与修改后的 App ID 相符。签名环境、Apple 账号权限、profile 类型及设备授权会影响可用安装方式；项目不代替 Apple 对这些配置的要求。可参考 [Apple：将应用分发到注册的设备](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices)。

## 安装后的基础使用

JavConnect 的 iOS 原生资料库保存在本机应用沙盒，和项目的 Python、Web 数据库分开，不会自动跨端同步。首次打开后可在首页浏览本地记录和只读合成示例；示例不会自动写入私人资料库。用户可手动添加有权保存的普通资料，在详情中管理收藏、状态与笔记，并使用搜索、分类、清单和筛选整理内容。知识库页面可按应用内提供的选项导出资料；设置中的备份与恢复用于本机私人数据迁移。

备份文件是**未加密 JSON**，应只保存到可信私人位置。恢复前会验证备份；为避免覆盖资料，只允许恢复到没有记录和清单的空库。备份不等同于跨设备同步，也不包含账号凭证。

## 验收边界

上述成功记录证明该提交通过了 iPhoneOS ARM64 未签名 IPA 的构建和脚本校验，不证明签名成功、已安装到实体设备、功能已在真机验收，也不代表发布了 GitHub Release、TestFlight 或 App Store 版本。请在签名后自行验证目标设备上的安装与所需功能。
