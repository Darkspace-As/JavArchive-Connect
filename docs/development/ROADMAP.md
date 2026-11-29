# Development roadmap

| Version | Scope |
|---|---|
| 0.0.1 | Repository, SDK baseline, local health, tests, CI |
| 0.1.0 | Models, source mappings, SQLite and PostgreSQL, local guest reads |
| 0.2.0 | Unified local and authorized metadata search contract; guest-first, external login optional where authorized |
| 0.3.0 | Authorized account contracts, credential isolation |
| 0.4.0 | Authorized collections, user-supplied file import |
| 0.5.0 | Explicit storage, sync and conflicts |
| 0.6.0 | MD, PDF, JSON, CSV and templates |
| 0.6.1 | Local acceptance, schema diagnostics, backup, wheel installation |
| 0.6.2 | Local backup verification and non-destructive recovery |
| 0.6.3 | Optional local private desktop workspace |
| 0.6.4 | Offline snapshot run receipts and explicit retry |
| 0.6.5 | Rendered export preview and PDF page numbering |
| 0.7.0 | Obsidian, Notion and optional WebDAV |
| 0.7.1 | Local knowledge conflict recovery and CLI acceptance |
| 0.7.2 | Reusable local knowledge preferences and reference template |
| 0.7.3 | Obsidian file export; Notion OAuth direct sync candidate |
| 0.7.4 | Notion token renewal, authorized page selection and read-only reconciliation |
| 0.7.5 | Durable batch delivery receipts, local record associations and reconciliation |
| 0.8.0 | JavArchive integration and compatibility |
| 0.9.0 | Independent Web/PWA |
| 0.10.0 | Native client and device acceptance |
| 1.0.0 | Full acceptance and approved release |

0.0.1 CI passed on Python 3.12 and 3.13. 0.1.0 CI failed: health test bind/version and PostgreSQL deduplication; 0.2.0 fixes both and adds a guest search UI/API with opt-in synthetic demo. v0.2.0 CI run 46233021684 passed (17 tests in each of three jobs). v0.3.0 CI run 46234336601 passed (22 tests each). v0.4.0 CI run 46234721098 passed (28 tests each). v0.5.0 adds offline snapshot comparison, explicit title change review, locks, history and opt-in synthetic memory cache; new CI pending. v0.6.0 initial export CI run 46235430129 passed in all three jobs. Subsequent early-stage hardening adds explicit local guest catalog import, note commands, grant integrity status, UTF-8 validation and no-create read guards; revised CI pending. See [stage review](STAGE_REVIEW.md). Later phases are planned. External interfaces and login require explicit authorization; no simulated integration may be counted as a live connection. No-save mode must not create persistent records. Export must preserve handwritten notes and require explicit destination consent. Test data must be synthetic.

## Required guest behavior

No external login is required for permitted guest catalog browsing/search. Do not redirect anonymous readers to external login. Private account data always requires authorization; storage defaults to private and preview must not persist. Future UI must distinguish public/guest-visible metadata from private library/account data. External guest search is conditional on a verified permitted interface, not a workaround for login restrictions.

First review CI run 46235807092 passed all three jobs. Second review adds local collection management, private library filters/pagination, sync-history pagination and bounded export queries; CI pending. Do not start 0.7.0 before prior-stage review gates.

Second review CI run 46236146258 succeeded. v0.6.1 adds maintenance and installation acceptance; revised CI pending. External authorization and actual device validation remain separate gates.

v0.6.1 CI run 46236639460 passed all four jobs and PR #1 was merged. v0.6.2 recovery validation pending CI; external interfaces remain unverified.

v0.6.2 CI run 46237331159 passed all four jobs; PR #2 merged. 0.6.3–0.6.5 are one candidate at version 0.6.5; CI pending. Tk desktop requires graphical OS; no native iOS or real external provider acceptance.

v0.6.5 CI run 46237824761 passed all four jobs and PR #3 merged. v0.7.0 candidate adds local knowledge file delivery for Obsidian and Notion; real client import, cloud API, WebDAV and device validation remain incomplete. CI pending.

v0.7.0 run 46238171554: SQLite jobs failed because test DB and output directory were shared; PostgreSQL and wheel passed. v0.7.1 candidate fixes test isolation and adds explicit conflict copies; new CI pending.

v0.7.1 CI run 46238492006 passed all four jobs and PR #4 merged. v0.7.2 local profile and reference template candidate CI pending. Real clients, remote APIs and mobile devices remain unverified.

v0.7.2 CI #186 failed during test collection (malformed version string); wheel passed. v0.7.3 fixes the assertion and adds Notion OAuth/direct page delivery, retaining Obsidian local files. Live authorization, token refresh, WebDAV and device acceptance remain pending.

v0.7.3 CI 46239351466 passed all four jobs, PR #5 merged. v0.7.4 candidate adds explicit renewal, page search and reconciliation. Persistent remote record mapping, concurrent idempotency, true client and device acceptance remain pending.

v0.7.4 CI 46239750081 passed all four jobs and PR #6 merged. v0.7.5 adds durable local receipts and record-to-batch page associations. Remote item-level editing, concurrent cross-device idempotency and live acceptance are not implemented; CI pending.

v0.7.5 CI 46240201453 passed four jobs and PR #7 merged. v0.8.0 candidate provides host-independent public metadata contract and read-only local subprocess. Actual host interoperability, real source authorization, UI/device acceptance remain unverified. New CI pending.

v0.8.0 CI 46240604767 passed four jobs; PR #8 merged. v0.8.1 reference host client adds local protocol negotiation, result validation, pagination and detail; actual original host integration and device acceptance remain pending.

v0.8.1 CI 46240920094 passed all four jobs; PR #9 merged. v0.8.2 candidate adds opt-in configuration, local managed client and status. Actual host integration, remote provider and device validation remain pending. Next: independent local Web/PWA foundation.

v0.8.2 CI 46241246363 passed all four jobs, PR #10 merged. v0.9.0 begins independent local Web workspace with home/navigation and public ordinary metadata search, including part of v0.9.1 scope. Private Web UI, authentication, PWA and real browser/device acceptance remain pending.

v0.9.0 CI 46241661652 passed four jobs; PR #11 merged. v0.9.1 candidate improves local ordinary metadata search and adds Chromium/WebKit automation. New CI pending; next v0.9.2 requires private local session design before personal Web views. Real devices and remote authorization remain unverified.

v0.9.1 CI 46242000228 passed five jobs and PR #12 merged. Combined v0.9.2–0.9.5 candidate adds private local workspace, account settings, file export and authorized Notion page sync UI, guest manifest and offline notice. Notion first login remains CLI, real authorization, mobile/PWA installation and original host integration pending. New CI pending.

v0.9.5 CI 46242647711: four jobs passed; browser job failed WebKit retry assertion. v0.9.6 repairs the test using real fixture HTTP 503 and hardens private expiration and preview binding. New CI pending; actual OAuth, PWA/iOS and original host remain unverified. Next native foundation only after combined candidate acceptance.

v0.9.6 CI 46243099406 passed all five jobs, PR #13 merged. v0.10.0 candidate begins native SwiftUI iOS/iPadOS 17+ foundation, independent SQLite storage and macOS build CI. Native search/import, private library, Keychain, export and authorized knowledge integration remain future stages. No signed IPA or physical device acceptance.

v0.10.0 CI 46243876145 passed all six jobs; PR #14 merged. v0.10.1 candidate adds local SwiftUI search/detail, paging and compact JSON import of explicitly authorized ordinary metadata. New CI pending. Native private library, credential storage, knowledge delivery, signed IPA and real device acceptance remain future stages.

v0.10.1 CI 46244301718: native, two SQLite jobs and wheel passed; PostgreSQL and browser failed twice, log retrieval 404. v0.10.2 continues on the same unmerged candidate branch with native local personal library and schema v2 migration. New CI pending. Native external accounts/Keychain, export and actual device verification remain future stages.

Combined v0.10.3–v0.10.4 candidate adds native compact file export, system sharing, authorized Notion manual connection token, page creation, Keychain and local file protection. Full OAuth login requires a separate secure exchange service; actual API, iOS protection, signed IPA and physical device verification pending. Previous CI #428 failures remain unresolved; main not advanced. Next: build packaging and verification.

v0.10.5 CI 46247575973 and device workflow 46247576038 succeeded; PR #16 merged. Combined v0.11–0.13 candidate adds native PDF, list management, receipt visibility, appearance and compact JSON exchange, plus release checklist. Real device, OAuth, actual host and full private-state migration remain gates; do not tag v1.0.0 before acceptance.

v0.13.0 CI 46248292722 (six jobs) and device run 46248292707 passed, PR #17 merged. First v0.13.0 Preview publication is gated on successful main CI and fresh package verification; the release itself must be checked. Stable v1.0.0 still gated on real devices, authorization and integration.

## v0.16–v0.20 联合原生候选

v0.15.0 CI #483 六项通过，iOS Device #15 通过，PR #19 已合并。联合候选增加普通本地资料的 schema v3 分类/简介、手动录入、网格/列表、标题/编号查询与筛选、首页真实本地数据展示、私人 JSON 备份及空库事务恢复、Notion 凭证状态、导出前本地筛选及独立 iOS 模拟器 UI 冒烟测试。现有本机只读宿主协议不变，不接入真实外部站点。v1.0.0 仍需实际签名安装、真机图标切换、隐私和真实授权验收；未完成的原生 OAuth 和宿主适配不能标记为已完成。

## 在线产品重构 v0.30–v0.32

v0.20.0 八项自动化通过，PR #20 合并。v0.32.0 联合候选以固定美国国会图书馆历史电影精选集合为首个公开来源，无需密钥；新增在线检索、分页、缩略图、搜索结果详情、会话足迹、明确保存收藏，原生首页在线优先。真实联网测试单独运行；本次未能获取真实 JSON，不宣称在线验收成功。后续仍需完整详情、许可核对、账号/知识库授权、真实宿主及真机验收，不开发成人检索或相关服务。
