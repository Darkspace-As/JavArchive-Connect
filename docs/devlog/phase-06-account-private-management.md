# 第六阶段：账号及私人管理

## 阶段目标

保留已有账号管理功能，明确访客与授权模式的边界；检查收藏、笔记、清单和知识库导出。此阶段从最新 `main` 的 `eb220903a26d36db07b8f5eecf698fdb70c3ecda` 派生至独立分支 `phase/06-account-private-management`。未连接 JavDB 或任何未经授权的服务，也未使用真实凭据。

## 本阶段修改

- 原生账号设置明确 JavConnect 无需注册、默认访客、本地管理不依赖外部授权、访客在线能力受来源权限限制，并说明外部授权与私人资料互相独立；保留 JavDB 管理入口并避免新增说明遮挡它。
- Python SQLite 新建备份在发布前从临时副本删除 `account_credentials` 行并执行 `VACUUM`；原活动数据库不变。保留外部账号身份以展示未连接状态，恢复后需要重新授权。历史备份不追溯修改，原始 vault 密钥不进入 SQLite 备份。
- 知识库普通文件交付不含 Provider 凭据、私人笔记或清单成员关系；`detailed` 模板可含收藏和状态。原生 JSON 私人备份保留收藏、笔记、状态、清单及成员关系，但不包含授权凭据。
- 回归覆盖解除外部授权后收藏、状态、笔记与清单仍存在；普通导出与私人备份字段分离；SQLite 备份保留私人资料、排除授权密文/nonce 并在恢复后要求重新授权。

## 验收状态

- 本地 `pytest -q`：97 passed，4 skipped；`git diff --check` 通过。
- PR #33 的代码修复提交 `3aea587467903b8feb846a3781e5efe5d19f77fe` 上，GitHub Actions 八项检查全部通过：browser、native、Postgres、Python 3.12、Python 3.13、wheel、iOS Device Package、iOS Product Smoke Test。首轮曾发现账号管理入口可见性问题以及 WebKit 版本状态超时；调整账号设置顺序后，两项均未复现，整轮检查全绿。
- 当前 Linux 执行环境没有 Xcode；原生构建、设备包和产品冒烟测试由 macOS CI 验证。本阶段未宣称完成签名真机安装验证。
- 本开发记录的最终更新仍须由 PR CI 验证后才能合入。PR #33 尚未合并；阶段七未开始。
