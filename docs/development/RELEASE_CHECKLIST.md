# 预览版发布与正式版验收清单

## 当前基线

- [x] Stage 7 PR [#35](https://github.com/Darkspace-As/JavArchive-Connect/pull/35) 已合入 main，合并提交 `a8beb8433a689a34849f8e940697ccbccada7fd3`。
- [x] Stage 7 合并后 main CI [run 46311928546](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46311928546) 成功；PR 检查通过。
- [x] Stage 8 版本统一后本地运行 `python3 -m pytest -q`：97 passed、4 skipped（2026-11-30）；这是本地回归结果，不是 GitHub CI 结论。
- [ ] 签名 iPhone/iPad 真机安装和运行：用户选择暂时跳过，仍待测；不得以模拟器、IPA 构建或自动化测试替代。
- [ ] 已核验且获准的在线数据来源、游客权限和媒体播放权限：目前没有；不访问 JavDB，不把模拟数据当在线数据。

## v0.21.0 Preview 发布门槛

- [ ] iOS、Python 项目和 Python SDK 均为 `0.21.0`；iOS build 为 `10`；包名、BUILD-INFO 和发布标签一致。
- [x] PR [#36](https://github.com/Darkspace-As/JavArchive-Connect/pull/36) 的候选提交 `c1624a1` 已通过 CI [run 46330446595](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446595)、Simulator UI [run 46330446520](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446520) 和设备包 [run 46330446523](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46330446523)。如 PR 继续更新，合并前最终 head 仍须通过相同检查。
- [ ] 合并后，以待发行的 main 提交通过 main CI；从该确切 main 提交手动构建未签名 ARM64 IPA。
- [ ] 核实 `BUILD-INFO.txt` 中源码提交、版本、build、`iPhoneOS`、`arm64` 和 `unsigned`；校验 IPA ZIP、架构、Mach-O 平台、九款图标资源，以及不存在签名描述文件和 `_CodeSignature`。
- [ ] 构建 Python wheel；校验 wheel 可安装及 CLI smoke test；SHA256 清单覆盖 IPA 与 wheel，并逐项复核。
- [ ] 在任何公开发布前，展示确切 tag、标题、完整发行正文、附件清单、main commit 与每个附件的 SHA-256；获得明确批准后才可创建公开 Preview Release。
- [ ] Preview 明确标注未签名、不能直接安装、并非稳定版；真机签名安装仍标为待测。

历史 `First Public Preview Release` 工作流只针对 `v0.13.0` 且该版本 tag/Release 已存在，不用于自动发布 `v0.21.0`。Stage 8 不会绕过上述审核步骤。

## 正式稳定版 1.0.0 的额外门槛

- [ ] 真机签名安装、冷启动、主题/动态字体、图标、备份恢复、文件导入导出、PDF 字形、锁屏保护、Keychain、后台遮挡和重启持久化验收。
- [ ] 实际 Notion 授权及写入/撤销流程、原宿主集成和所有发布范围内的数据来源权限得到真实环境验证；未经允许不得进行在线请求。
- [ ] 完成公开仓库历史与构建产物敏感信息审查，核实许可证、安装说明及已验收平台。
- [ ] 所有任务书验收项通过，未完成事项完整公开；不得以 Preview、模拟测试或可打包替代正式验收。

## 实机检查顺序

按[设备安装说明](../architecture/ios-installation.md)使用自己的合法签名。不要将签名凭证提交到公开仓库。使用合成博物馆/图书馆资料验证：添加、重启、查询、收藏、笔记、清单改名/删除且保留原始资料；导出 MD/JSON/CSV/PDF，回读 JSON。Notion 仅在自己授权的测试页面明确确认写入。记录设备型号、系统版本、候选 commit、测试结果及失败日志，不记录真实令牌或私人资料。

## 历史发布记录

- [x] v0.10.5 常规 CI #464 六项通过：https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46247575973
- [x] v0.10.5 设备构建 #1 通过：https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46247576038
- [x] PR #16 合并。
- [x] v0.13.0 六项 CI #467 和设备构建 #2 均通过，PR #17 合并；[常规 CI](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46248292722) · [设备构建](https://github.com/Darkspace-As/JavArchive-Connect/actions/runs/46248292707)。
- [x] 已存在的 v0.13.0 Preview 与 v0.20.0 Preview 为历史预发行版本；历史结果不替代当前候选的重新验证。
