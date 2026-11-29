# v0.1.0 数据库与游客模式

三张业务表：records（内部UUID、标题、游客可见性）、source_mappings（来源和外部ID联合主键）、personal_records（owner与资料ID联合主键，私人笔记）。另有 Alembic 版本表。当前只支持基础 Record；个人表没有登录、读写接口或多用户隔离实现，不能作为生产账号系统。

默认 Store.save 为 PREVIEW，不开启数据库事务、不写入数据。显式 StoragePolicy.SAVE 才保存，guest_visible 默认 False。重复来源ID不会修改已有标题、可见性或个人记录，不自动跨来源合并。并发写入由唯一键判定；失败候选仅删除本次新建行。最大500条。游客查询不写入、不含私人数据，查询最大200字符，每页1–100条，参数化查询、转义通配符。HTTP 仅本机读接口，拒绝非本机 Host 与跨源 Origin；不提供公网访问、用户认证或写接口。

## SQLite

安装依赖后执行 python -m javconnect migrate，再执行 python -m javconnect seed-demo（合成示例，可重复），最后 python -m javconnect serve。默认目录及文件禁止其他用户读取。生产前需独立认证、部署安全和备份；当前只开发使用。

## PostgreSQL

安装 python -m pip install -e '.[dev,postgres]'。管理员准备专用数据库，使用安全方式将 JAVCONNECT_DATABASE_URL 注入进程（postgresql+psycopg 驱动），勿把真实密码写入 Git、命令历史或日志。执行 migrate，再按需 seed-demo/serve。只升级，不提供破坏性降级。自定义数据库文件/数据库权限由操作者负责。CI 使用临时 PG16 数据库和随机测试 schema，测试完只清理本次创建的 schema。禁止对生产库设置 JAVCONNECT_TEST_DATABASE_URL。

## 游客 API

GET /health；GET /catalog（q、limit、offset 可选）。只返回明确 guest_visible 的本地元数据，无需账号，无外部网络请求。未登录浏览/搜索是长期产品要求。真实外部来源匿名读取仍需确认接口许可；未获授权的来源不接入。无图形界面、远程账号或收藏同步。
