<div align="center">

# JavArchive Connect

**Independent · Extensible · Privacy-first**

连接授权资料来源、私人资料库与个人知识管理工具。

![Version](https://img.shields.io/badge/version-0.0.1-blue)
![Python](https://img.shields.io/badge/Python-3.12+-3776AB)
![Status](https://img.shields.io/badge/status-initialization-lightgrey)

[架构](docs/architecture/overview.md) · [路线图](docs/development/ROADMAP.md) · [更新记录](CHANGELOG.md)

</div>

## 项目介绍

JavArchive Connect（独立应用暂定名 JavConnect）是 [JavArchive](https://github.com/Darkspace-As/JavArchive) 的独立扩展工程，面向授权结构化资料、个人清单管理和知识归档。核心不依赖原项目内部数据库。查询、保存、同步和导出独立进行。

## 功能规划

| 模块 | 目标 | 状态 |
|---|---|---|
| Core / SDK | 独立数据模型与适配器契约 | 初始契约 |
| Search | 宿主统一搜索、去重、预览 | 规划 |
| Accounts | 获授权账号、收藏与清单读取 | 待授权接口 |
| Storage | 选择性收录、SQLite / PostgreSQL | 规划 |
| Export | MD、PDF、JSON、CSV | 规划 |
| Integrations | Obsidian、Notion、WebDAV | 规划 |
| Standalone | Web、PWA、Flutter、CLI | 规划 |

当前仅提供最小健康检查、SDK 契约和合成测试；没有实际来源连接、登录、数据库或导出功能。

## 开发启动

Python 3.12+，在仓库根目录执行：

```sh
python -m venv .venv
source .venv/bin/activate
python -m pip install -e '.[dev]'
python -m javconnect
python -m pytest
```

访问 http://127.0.0.1:8765/health 查看健康状态。服务仅本机开发使用，无生产认证，不可对外暴露。Windows 使用 .venv/Scripts/activate。

## 工程结构

```text
src/javconnect/       # 独立核心及 SDK 契约
tests/               # 合成测试
docs/                # 架构、路线图、开发日志
.github/workflows/   # CI
```

后续按实际功能增加应用、存储、导出与集成模块。

## 隐私与边界

默认不保存查询结果；只接入明确授权的结构化资料来源，不提供色情媒体发现、播放、下载、磁力链接或访问限制绕过。不得记录明文凭证、覆盖私人笔记或自动删除本地资料。真实 JavDB 授权接口尚未确认。测试仅使用合成资料。

## License

许可证待所有者确定，当前私有开发，不自动授予第三方资料或代码使用权。
