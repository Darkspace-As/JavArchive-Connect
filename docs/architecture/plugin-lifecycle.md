# 本地插件生命周期 v0.8.2

仅面向有权处理的非露骨普通资料。原宿主未修改；这是参考客户端的启停机制，不是系统级插件管理器。

## 配置与启停

```sh
javconnect-plugin config --enable --timeout 10 --page-size 24
javconnect-plugin config --enable --output enabled.json --write
javconnect-plugin config --disable --output disabled.json --write
javconnect-plugin status
javconnect-plugin status --config enabled.json --catalog /path/to/catalog.sqlite
javconnect-plugin status --config disabled.json
```

默认停用。config 默认预览，仅明确 --output 和 --write 才创建文件，不覆盖已有配置。切换时选择相应配置文件并重建管理对象；不修改原文件或主程序安装状态。配置仅保存 schema_version、enabled、protocol_version、timeout、page_size；不接受额外字段、重复键、无效类型、符号链接或超过 4096 字节的文件，不保存凭证、数据库路径或执行命令。数据库路径每次由可信操作者明确传入。

```python
from javconnect.plugin_lifecycle import ManagedPlugin, load_config

plugin = ManagedPlugin(load_config('enabled.json'), catalog='/path/to/catalog.sqlite')
status = plugin.status()
if status['status'] == 'ready':
    page = plugin.search('Museum')
```

停用时不会创建客户端或启动子进程。启用后每次操作均进行版本与能力握手，失败则不继续查询。状态 ready 仅表示握手成功及数据库结构可用，不保证后续查询成功。查询由可信本地子进程处理，超时为每次调用的限制，不是整个握手加查询的总时限。无常驻进程、自动重试、动态下载或加载第三方代码。仅支持原有公开普通资料投影，无凭证、私人资料或网络功能。底层客户端仍可直接调用，此配置不构成操作系统权限隔离。

## 验收
新增配置及启停测试、真实子进程、协议不兼容时拒绝查询及 wheel 安装入口测试。v0.8.1 四项 CI 通过，v0.8.2 新 CI 待确认。未实际修改或接入原宿主，尚未进行移动设备验收。