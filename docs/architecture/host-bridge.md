# v0.8.0 本地主机兼容接口

仅适用于已明确公开且有权处理的非露骨普通结构化元数据。原主程序仓库未修改；这是可独立安装的接口契约，并非实际宿主适配完成。

## 启动方式

安装 javarchive-connect 后使用 javconnect-host；每个进程仅处理一行 UTF-8 JSON 请求并输出一行 JSON。宿主负责启动参数、超时、退出状态及 UI 展示。握手不需要数据库：

```sh
printf '%s\n' '{"id":1,"version":1,"method":"manifest","params":{}}' | javconnect-host
```

已有本地 SQLite 数据库须先由操作者备份、迁移和明确发布资料，查询接口不初始化或迁移数据库：

```sh
printf '%s\n' '{"id":2,"version":1,"method":"catalog.search","params":{"query":"Museum","limit":24,"offset":0}}' | javconnect-host --catalog /path/to/catalog.sqlite
```

方法仅支持 manifest（空参数）、catalog.search（query/limit/offset）及 catalog.detail（source/external_id）。输出包含 id/version/result 或 id/version/error；错误值为 invalid_request、unsupported_version、catalog_unavailable；不返回异常堆栈、配置或凭证。数据库初始化失败时 id 为 null。请求最大 16384 字节；ID 为 0 至 2^53-1 整数；query 最多 200 字符，每页 1 至 100，offset 最大 100000。拒绝重复 JSON 字段、不支持的版本及未知参数。返回记录只含 id/source/external_id/title；详情不可见或不存在均返回 null。

## 安全边界与部署

独立进程只打开已有可信 SQLite 文件（mode=ro、query_only）；不支持数据库 URL、远端主机、私有查询、第三方账号、写入、网络或合成来源。Python HostBridge 支持已有 Store（SQLite/PostgreSQL）；调用方仍须属于可信本地进程。接口的公开投影不等于 OS 沙箱：宿主若拥有数据库文件系统权限仍可能自行读取数据库，不能把原始库交给不可信宿主。正式部署需另行设计独立公开投影数据库和权限隔离。宿主应以参数数组启动进程，不拼接 shell 命令，并限制执行时间和输出大小。

## 验收

新增协议边界、公开投影、隐藏资料隔离、独立进程只读与 wheel 安装入口测试。新 CI 待确认。未验证真实宿主 API、设备、插件生命周期、真实外部来源，不视为已经完成主程序集成。后续适配须基于宿主正式接口和许可。

## v0.8.1 宿主参考客户端

```python
from javconnect.host_client import HostClient, LocalTransport, HostUnavailable

client = HostClient(LocalTransport('/path/to/catalog.sqlite'))
try:
    manifest = client.manifest()
    page = client.search('Museum', limit=24)
    if page['records']:
        record = page['records'][0]
        detail = client.detail(record['source'], record['external_id'])
    if page['next_offset'] is not None:
        next_page = client.search('Museum', limit=24, offset=page['next_offset'])
except HostUnavailable:
    # 宿主应展示不可用状态，不把错误当成无搜索结果。
    pass
```

使用可信已安装 Python 模块，参数数组启动，不拼接 shell；默认 10 秒超时（可设 0–30 秒），丢弃 stderr，捕获后验证 1 MiB 响应上限（非 OS 资源硬限制）。严格检查响应 ID、版本、状态、公开字段、UUID、分页一致性及详情身份；无详情返回 None，故障返回安全错误类别。每次单请求；无缓存、自动重试或远程来源。版本握手由调用方显式执行，接口不提供宿主认证。SQLAlchemy 并发修改可能导致分页不一致，此时拒绝响应并由宿主重新查询。原主程序尚未修改，真实宿主适配未验收。v0.8.0 CI 已通过，v0.8.1 CI 待确认。
