# v0.6.1 本地验收与维护

第二轮复查 CI 46236146258 已成功。v0.6.1 不增加远程集成，也不变更数据库迁移版本。新验收以 GitHub Actions 四项全部成功为条件：SQLite Python 3.12/3.13、PostgreSQL 16、独立 wheel 安装。仍须验证实际设备、合法授权接口和用户界面。

## 本地诊断与备份

```sh
python -m pip install .
javconnect doctor
javconnect backup --output ./catalog-backup.sqlite --write
javconnect migrate
javconnect doctor
```

新数据库必须显式 migrate。doctor 对已存在的数据库只检查当前 Alembic 版本及缺失表/列，不自动修改。未就绪返回非零退出状态；不会显示连接串。已有数据库升级前先备份，SQLite 使用在线一致性备份；发布前从备份副本删除 `account_credentials` 授权密文、nonce 和有效期，并执行 `VACUUM` 清除已删除记录的页内容，再校验完整性和原子发布，不覆盖已有文件。私人资料、账号身份及投递回执保留；备份与恢复文件不含可用的 Provider 凭据，恢复后外部账号显示为未连接，必须重新授权。原始 vault 密钥单独存放，绝不随数据库备份。备份文件仍包含私人资料，应存放于可信位置，不提交 Git 或自动同步。恢复须先停止程序，在独立位置验证备份再由操作者手动选择数据库；不自动覆盖当前数据库。PostgreSQL 使用管理员认可的备份工具，不用 SQLite 命令。

除 migrate 外，普通数据库命令要求当前结构已就绪；doctor 和 backup 可检查/备份旧结构。CLI 数据库异常使用简化错误，不打印连接字符串及参数。环境变量指定的目录由操作者负责权限。安装包包含迁移脚本并提供 javconnect 入口；新增 CI 在干净虚拟环境中安装 wheel 后初始化、诊断、填入合成数据及备份。尚未实测 Windows、iOS 或实际第三方来源。

## 仍未验收

- 外部授权接口、实际授权账户和远程清单；仅有本机合成测试，不得冒充已接入。
- 私人图形界面、生产认证、设备验收。
- 自动远程同步、后台任务、复杂字段冲突；不以离线文件比较冒充远程同步。
- 中文 PDF 需用户自备合法字体；尚未进行 iOS 阅读测试。
- v0.6.1 新 CI 未确认前，保留 main 不变；禁止将此前通过的 CI 算作本次通过。

## v0.6.2 备份校验与恢复

v0.6.1 CI 46236639460 四项通过，PR #1 已合并。新命令：

```sh
javconnect backup-verify --file ./catalog-backup.sqlite
javconnect backup-restore --file ./catalog-backup.sqlite --output ./restored.sqlite --write
```

仅对本地可信的、已完成当前迁移的 SQLite 备份操作。校验检查完整性、外键、迁移版本、表与字段；旧版本备份不接受自动恢复，可保留原文件并在独立位置手动迁移。恢复要求明确目标及写入，不覆盖任何现有文件，不自动切换活动数据库；先在独立位置测试恢复副本，再手动切换。凭证密钥仍需要单独妥善保存。尚未验证 PostgreSQL 恢复及实际设备。v0.6.2 CI 待确认。
