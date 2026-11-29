# v0.3.0 账号与凭证

登录外部来源不是进入应用的必要条件。游客首页、本地查询与详情独立，不读取账号、私人数据或凭证。当前仅本机操作者通过 CLI 操作固定合成 provider；没有真实授权登录、OAuth 回调、网页账号管理、自动刷新或远程撤销。AccountProvider 是契约而非接入证明。真实账号必须由来源明确允许的授权方式独立审核后实现。不要粘贴密码、浏览器 Cookie 或真实 Token。

## 本机合成演示（POSIX 开发环境）

先安装 v0.3.0 依赖，并备份旧数据库。执行 `python -m javconnect migrate` 升级至 `0002_accounts`。选择本机操作者所有、权限 0700 的可信密钥目录，位于数据库目录及 Git 仓库之外。设置 `JAVCONNECT_VAULT_KEY_FILE` 为该目录中 `vault.key` 的绝对路径。

```sh
python -m javconnect account-key-init
python -m javconnect account-demo --demo-subject example
python -m javconnect account-demo --demo-subject second
python -m javconnect accounts
python -m javconnect account-disconnect --account-id <local-id>
```

初始化不覆盖既有密钥。合成授权有效期一小时、随机生成，无网络请求。相同 owner/provider/subject 重新授权替换本地密文，保留本地账号 ID；不同身份独立。状态 `stored` 仅表示本机有未过期的授权记录，不代表远程在线或密钥一定可解密。`expired` / `disconnected` 分别表示到期与本机解绑。解绑删除当前授权行，保留账号身份与其他资料，不会远程注销。旧数据库 WAL 或在备份策略更新前创建的历史备份可能仍留有旧密文；新建备份和恢复输出会排除授权凭据行。

## 安全模型

AES-256-GCM 每次加密使用随机 12 字节 nonce，关联数据绑定账号 ID、owner、provider、subject 及有效期。密钥仅外部 32 字节私有文件，拒绝覆盖、符号链接及非私有权限。活动 SQLite 数据库仅保留密文、nonce、过期时间及身份；身份元数据本身未加密，需保护活动数据库。错误密钥、被篡改数据、过期授权或跨 owner 读取拒绝。内部 `grant` 方法仅供可信代码，不得通过 HTTP 或 CLI 返回。owner 参数不是身份认证；当前单操作者 CLI 固定 `local-operator`，无生产多用户认证。Windows 文件权限适配、密钥轮换、远程授权、账号数据删除和系统密钥链仍待开发。

SQLite 备份会从备份副本删除 `account_credentials` 中的密文、nonce 和有效期，并执行 `VACUUM` 后再发布；恢复也通过相同过滤流程。因此备份保留账号身份、私人资料与投递回执，但不携带可用 Provider 凭据；恢复后的外部账号为 `disconnected`，需要用户重新授权。活动数据库不受备份过滤影响。原始 vault 密钥单独保管，绝不纳入数据库备份。历史备份不会被追溯修改，应按其生成时的策略妥善处置。此版本不自动部署。
