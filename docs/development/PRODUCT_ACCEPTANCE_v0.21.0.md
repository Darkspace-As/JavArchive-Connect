# v0.21.0 Preview 候选验收记录

## 当前结论

本候选按 Preview 范围验收，不等同于 `v1.0.0` 正式验收。Stage 7 已完成的自动化检查可作为基线，但 Stage 8 的版本变更仍必须通过 PR 与 main 上的工作流。公开 Release 仅在确切载荷审核并获明确批准后创建。

## 版本基线

- Native `MARKETING_VERSION`：`0.21.0`
- Native `CURRENT_PROJECT_VERSION`：`10`
- Python `pyproject.toml` 与运行时 `__version__`：`0.21.0`
- Stage 8 开始时的最新 main：`a8beb8433a689a34849f8e940697ccbccada7fd3`

## 自动化验收范围

版本统一后于 2026-11-30 本地执行 `python3 -m pytest -q`：**97 passed、4 skipped**。候选提交 `c1624a1` 的 PR CI [run 46330446595](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446595)、iOS Simulator UI [run 46330446520](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446520) 和未签名设备包 [run 46330446523](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446523) 均通过。若 PR 后续修改，合并前必须确认最终 head 对应检查仍为成功。合并后还须通过 main CI，并从精确 main commit 生成新的 ARM64 IPA 和 wheel。发行前检查 `BUILD-INFO.txt` 中源码提交、版本、build、`iPhoneOS`、`arm64` 和 `unsigned`；核验 IPA ZIP、Mach-O 平台、九款图标资源与签名文件缺失；检查 wheel 可安装；对二进制附件重新计算 SHA-256。最终 PR 检查、main CI 运行及资产校验以 GitHub Checks、工作流运行记录和附件内构建元数据/校验清单为准。

## 未完成或明确排除

- 签名 iPhone/iPad 安装与真机运行：用户选择跳过，**待测**；模拟器和打包成功不构成真机验收。
- 在线数据来源、匿名访问许可、第三方客户端权限及媒体授权：尚未核验；不执行 JavDB 或其他未批准来源的请求。
- `1.0.0` 稳定版、App Store/TestFlight 发布、真实 Notion/宿主集成：不属于本次 Preview 验收结论。

## 发布审批

Release 前应向用户展示确切 tag、标题、完整正文、附件文件名、main commit 以及所有附件的 SHA-256。批准前不创建 tag 或公开 GitHub Release；历史 v0.13.0 自动发布 workflow 不用于本候选。
