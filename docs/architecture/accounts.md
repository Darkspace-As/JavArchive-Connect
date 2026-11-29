# v0.3.0 账号与凭证

登录外部来源不是进入应用的必要条件。游客首页、本地查询与详情独立，不读取账号、私人数据或凭证。当前仅本机操作者通过 CLI 操作固定合成 provider；没有真实授权登录、OAuth 回调、网页账号管理、自动刷新或远程撤销。AccountProvider 是契约而非接入证明。真实账号必须由来源明确允许的授权方式独立审核后实现。不要粘贴密码、浏览器 Cookie 或真实 Token。

## 本机合成演示（POSIX 开发环境）

先安装 v0.3.0 依赖，并备份旧数据库。执行 python -m javconnect migrate 升级至 0002_accounts。选择本机操作者所有、权限0700的可信密钥目录，位于数据库目录及Git仓库之外。设置 JAVCONNECT_VAULT_KEY_FILE 为该目录中 vault.key 的绝对路径。

```sh
python -m javconnect account-key-init
python -m javconnect account-demo --demo-subject example
python -m javconnect account-demo --demo-subject second
python -m javconnect accounts
python -m javconnect account-disconnect --account-id <local-id>
```

初始化不覆盖既有密钥。合成授权有效期一小时、随机生成，无网络请求。相同 owner/provider/subject 重新授权替换本地密文，保留本地账号ID；不同身份独立。状态 stored 仅表示本地有未过期的授权记录，不代表远程在线或密钥一定可解密。expired / disconnected 分别表示到期与本地解绑。解绑删除当前授权行，保留账号身份与其他资料，不会远程注销，也不能保证历史备份、数据库WAL中旧密文被擦除。

## 安全模型

AES-256-GCM 每次加密使用随机12字节nonce，关联数据绑定账号ID、owner、provider、subject及有效期。密钥仅外部32字节私有文件，拒绝覆盖、符号链接及非私有权限。SQL数据库仅保留密文、nonce、过期时间及身份；身份元数据本身未加密，需保护数据库文件与备份。错误密钥、被篡改数据、过期授权或跨owner读取拒绝。内部 grant 方法仅供可信代码，不得通过HTTP或CLI返回。owner 参数不是身份认证；当前单操作者CLI固定 local-operator，无生产多用户认证。Windows 文件权限适配、密钥轮换、远程授权、账号数据删除和系统密钥链仍待开发。数据库与密钥应分别备份，丢失密钥不可恢复授权。此版本不自动部署。
