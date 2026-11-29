# JavDB 非官方 API 参考（候选实现）

此文记录本项目读取的 [`FlanChanXwO/javdb-cli v0.8.5` 中文 README](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/README.zh-CN.md)、[公开 Go SDK 文档](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/docs/zh-CN/sdk.md)及该 tag 的只读源码。`javdb-cli` 自称非官方项目；它的 MIT 许可不代表 JavDB 授权了其接口、账号或内容。JavDB 上游许可和该协议是否允许此处使用，仍未核实。

## 参考到的调用

| 能力 | 请求 | SDK v0.8.5 语义 |
| --- | --- | --- |
| 登录 | `POST /api/v1/sessions` | 表单 `username`、`password`；data 返回 `token` 或 `access_token` |
| 认证检查 | `GET /api/v1/users` | 用 `Authorization: Bearer <token>` 验证 |
| 搜索 | `GET /api/v2/search` | `q`、`page`，可带 `type`、`limit`、`movie_type` 等 |
| 详情 | `GET /api/v4/movies/{id}` | 优先读取 `data.movie`；否则把 `data` 作为条目对象 |
| 评论 | `GET /api/v1/movies/{id}/reviews` | `page`、`limit`；本项目每次只请求一页 |
| 影片排行 | `GET /api/v1/rankings` | `type` 分区、`period`（`daily` / `weekly` / `monthly`） |
| 演员排行 | `GET /api/v1/rankings/actors` | `type` 周期 |

该 SDK 的普通 API 响应使用 `success` / `action` / `message` / `data` envelope。搜索与排行 payload 是宽松 map，不是保证长期兼容的强类型模型；字段缺失、响应变化或 token 失效均应作为显式错误处理。

请求签名与 App 公共设备参数来自 SDK v0.8.5 的内部 transport，并非该 SDK 文档承诺的稳定外部接口。签名常量被描述为从 JavDB Android App 逆向取得。主线实现将其封装在单一 adapter 中，并固定参考版本；协议变化时仍可能停止工作。SDK 文档明确说 `internal/`、wire payload、签名细节及 `Client.API` escape hatch 不是稳定集成契约。

## 本项目的限制

- 只由用户在应用中点按后发起登录或只读 API 请求；开发与自动测试只使用合成 `URLProtocol` fixtures，没有请求 JavDB。
- 默认只连 `https://javdb.com` 主站，不将密码发往 SDK 默认第三方镜像；阻止跨站重定向，拒绝非 HTTPS transport。
- 密码只用于本次登录请求，不写入文件或 Keychain；bearer token 单独存设备 Keychain。没有自动重登、后台轮询或查询持久缓存。
- 仅接入登录、token 检查、文字搜索/详情、单页评论与只读排行榜；明确不接媒体资产、磁力、图片反搜、播放、下载或账户状态修改。
- 在线条目与离线合成示例分离；本机目录仅在用户于详情页明确保存后写入，评论、账号凭据不会随条目保存。
- 由于当前工作环境没有 Swift/Xcode，原生编译、XCTest、模拟器和设备验收仍待执行；不能宣称真实账号连通或正式支持该接口。

## 原始来源

- [`javdb-cli` README（v0.8.5）](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/README.zh-CN.md)：项目自述、认证/凭据方式、非官方声明及 MIT license。
- [Go SDK 指南（v0.8.5）](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/docs/zh-CN/sdk.md)：公开调用方法和 SDK 稳定性边界。
- [`auth.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/appapi/endpoint/auth/auth.go)：登录和 `/users` 路由。
- [`transport.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/appapi/client/transport.go) 与 [`sign.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/protocol/signature/sign.go)：公共参数、响应 envelope 与签名实现。
- [`search.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/appapi/endpoint/search/search.go)、[`movie.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/appapi/endpoint/movie/movie.go)、[`rankings.go`](https://github.com/FlanChanXwO/javdb-cli/blob/v0.8.5/internal/javdb/appapi/endpoint/rankings/rankings.go)：搜索、详情、评论和排行路径。
