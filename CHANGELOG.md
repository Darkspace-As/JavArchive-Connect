# Changelog

## Historical candidate notes (not released)

### Guest-first home layout candidate (unreleased)

- Move optional connection management out of the first screen, keep default guest preview visible without credentials, refine header and shortcut layout, and update UI regression tests. Existing synthetic data remains labeled; no new remote data or authentication behavior. CI and device verification pending.

### Native three-tab navigation candidate (unreleased)

- Restore the original optional provider entry and connection management under the home tabs, with local-only credential status. Preserve the existing API behavior; no automatic requests or live validation.

- Reorganize iOS navigation into Home, Local and Settings, group local tools, introduce nested settings and a three-column synthetic preview layout. Update UI test paths; Xcode and device verification pending. No database or network protocol changes.

### Private catalog + JavDB API integration candidate (unreleased)

- Keep the AVPlay-inspired synthetic local catalog separate, and add an opt-in native JavDB account/API adapter based on the unofficial `javdb-cli` v0.8.5 reference: login, device-only Keychain token, manual token check, read-only search/details/single-page reviews/rankings, and explicit local save. Passwords are transient; no CLI auth.json, third-party mirror, cross-site redirect, media assets, magnets, playback, downloads, or account mutations. Upstream permission and protocol stability remain unverified by the owner; no live JavDB request, native Xcode/Simulator CI, device acceptance, merge or release has been performed.

## 0.21.0 — Preview release candidate (2026-11-30)

- Align the iOS app, Python project and SDK at version `0.21.0`; set the iOS build number to `10`.
- Refresh release and acceptance documentation for the merged Stage 7 baseline and Stage 8 Preview process. Signed physical-device installation remains pending at the owner's request; this is not a stable `1.0.0` acceptance.
- No online provider has been verified or authorized. This release work makes no JavDB or other external catalog requests and does not represent a live-source validation.

## 0.20.0 — Consolidated local product experience candidate

- v0.15.0 CI #483 and device workflow #15 passed; PR #19 merged. Add schema v3 categories/summary, explicit ordinary reference insertion and editing, local grid/list and filters, home local references and offline example search, private backup/empty-library restore, connection status and export search. Add XCTest coverage and real simulator UI smoke workflow. Existing read-only host protocol stays separate. Actual device, full OAuth and host-specific integration remain unverified; no stable v1.0.0 release.

## 0.15.0 — Selectable icons and native appearance candidate

- Nine user-supplied icon crops; primary icon and eight alternate icons; native settings picker, adaptive rose accent and build checks. v0.14.0 CI passed after browser retry and device build passed; combined revision needs fresh verification. Real device switching not yet tested.

## 0.14.0 — Native experience repair candidate

- Original opaque RGB AppIcon asset generator; icon preparation in native CI and device packaging, package icon declaration check. Replace developer-style home with labeled read-only synthetic ordinary reference cards and quick navigation. No provider integration; CI and device verification pending.

## 0.13.0 — Consolidated release preparation candidate

- v0.10.5: six CI jobs and device package workflow passed; PR #16 merged. Add native PDF, explicit collection rename/delete, local delivery receipt visibility, appearance preferences, app-switcher cover, private compact JSON import into Python and regression tests. CI #467 and device workflow #2 passed; PR #17 merged. README rewritten and first public preview release workflow added, gated on successful main CI and fresh package verification. No production OAuth, complete private-state migration, host integration, signed IPA/device run or stable release.

## 0.10.5 — iOS unsigned device package candidate

- Add separate Release iphoneos device build, arm64/platform and IPA ZIP checks, checksum/build metadata, seven-day workflow artifact and local signing guide. No signed IPA or real device validation. Prior v0.10.4 fixes pass native build in CI #463; WebKit version-status assertion failed once and its job was re-run; merge remains gated.

## 0.10.4 — Combined native knowledge delivery and device protection

- Add compact MD/JSON/CSV rendering, file exporter and explicit share file, official Notion connection token stored in device-only Keychain, authorized page selection and confirmed create-only delivery with protected local claim, complete file protection and mock tests. Public OAuth login, PDF, cross-device idempotency and physical device testing remain pending. Previous CI #428 reported five failures and queued native at initial check; logs unavailable. Main unchanged; combined CI pending.

## 0.10.2 — Native local personal library

- v0.10.1 CI #404: native, SQLite and wheel jobs passed; PostgreSQL and browser failed, including retry; logs returned HTTP 404. Main unchanged. Add transactional native schema v2 migration, favorite/status, optimistic note update, lists/membership, personal SwiftUI views and migration tests. No external authorization or signed IPA. Combined candidate CI pending.

## 0.10.1 — Native local library and explicit compact import

- v0.10.0 CI #387 passed all six jobs; PR #14 merged. Add SwiftUI local library, literal bounded search, paging, details and compact JSON preview with atomic explicit save and duplicate preservation. Add Swift core tests. New CI pending; no device run, signed IPA, external source, credentials or full database migration.

## 0.10.0 — Native iOS foundation

- v0.9.6 CI #363 passed all five jobs; PR #13 merged. Add independent Swift package, versioned SQLite schema, explicit synthetic sample storage, SwiftUI home/settings, XcodeGen project specification and macOS Swift/iOS simulator build job. New CI pending. No signed IPA, device run, cross-client migration, or external service authorization.

## 0.9.6 — Web workspace review and regression fixes

- v0.9.5 CI #338: four jobs passed, WebKit retry assertion failed. Replace route interception with actual fixture HTTP 503; test active service worker cache. Add local expiry lock, stale request guards and one-use Notion preview tickets bound to account, selected IDs, parent and exact payload digest. New CI pending; no live Notion or physical device acceptance.

## 0.9.5 — Combined local Web workspace (0.9.2–0.9.5)

- v0.9.1 CI #316 passed five jobs; PR #12 merged. Add separate explicitly started token-protected loopback workspace, owner-scoped library/collections/notes, account settings, browser file downloads and authorized Notion sync, guest-only PWA manifest and offline notice. New HTTP and browser tests. New CI pending; first OAuth authorization remains CLI, real Notion and device installation unverified.

## 0.9.1 — Public Web search experience

- v0.9.0 CI #302 passed four jobs; PR #11 merged. Add in-memory query history, page size, range, clear/retry and browser test job for Chromium/WebKit. Guest HTTP remains local and read-only. New CI pending; no real iOS or private Web authentication.

## 0.9.0 — Independent local Web workspace

- v0.8.2 CI #288 passed all four jobs; PR #10 merged. Responsive home, hash navigation, public local search, pagination, detail, about view and system color scheme. HTTP guest boundary unchanged; add asset and isolation regression tests. New CI pending; browser/device, private Web workspace and PWA installation not yet verified.

## 0.8.2 — Local plugin lifecycle

- v0.8.1 CI #273 passed four jobs; PR #9 merged. Add disabled-by-default local plugin preferences, explicit no-overwrite configuration creation, status and compatibility checks, managed public-only reference client and installed wheel smoke tests. No dynamic loading, actual host integration or device acceptance. New CI pending.

## 0.8.1 — Local host reference client

- v0.8.0 CI #260 passed four jobs; PR #8 merged. Add trusted local subprocess client, strict protocol and public-field validation, pagination and detail identity checks, safe error categories and regression tests. No original host changes or actual external provider integration; new CI pending.

## 0.8.0 — Local public metadata host bridge

- v0.7.5 CI #244 passed all four jobs; PR #7 merged. Add versioned public-only metadata bridge, one-request stdio executable, read-only SQLite connection, bounded request validation and installed wheel smoke tests. No changes to original host, private access, real external catalog or remote discovery. New CI pending.

## 0.7.5 — Durable Notion delivery receipts

- v0.7.4 CI #227 passed all four jobs; PR #6 merged. Add additive migration, owner-scoped batch receipts, local record associations, atomic duplicate claim and explicit remote read-only reconciliation. New CI pending. No live account or device acceptance, remote record editing or cross-device idempotency.

## 0.7.4 — Notion authorization lifecycle and reconciliation

- v0.7.3 CI #211 passed all four jobs; PR #5 merged. Add explicit refresh-token rotation under account lock, authorized page title search/pagination, desktop page selection, read-only reconciliation and mocked regression tests. New CI pending; no live account or device validation.

## 0.7.3 — Notion OAuth direct sync candidate

- Fix v0.7.2 CI #186 malformed health test version assertion by comparing runtime version. Separate Obsidian file export from Notion OAuth authorization and append-only page delivery. Add official API client, state validation, encrypted local token pair storage, explicit destination/selection/write and mocked tests. No live OAuth/client acceptance; CI pending.

## 0.7.2 — Reusable knowledge export preferences

- v0.7.1 CI 46238492006 passed all four jobs; PR #4 merged. Strict versioned local JSON profiles, explicit profile creation/use, reference template omits internal IDs and favorite flags, desktop template choice and CLI regression tests. New CI pending.

## 0.7.1 — Knowledge conflict recovery

- v0.7.0 CI run 46238171554 failed SQLite tests because fixture DB and output directory were shared; PostgreSQL and wheel passed. Isolate test output directories; add explicit deterministic Markdown conflict copies, desktop template choice and CLI regression coverage. New CI pending; no live cloud integration.

## 0.7.0 — Local knowledge file delivery

- v0.6.5 CI run 46237824761 passed all four jobs and PR #3 merged. Local Obsidian-compatible Markdown notes and Notion CSV import packages, explicit destination/selection, preview, deterministic naming, duplicate detection, conflict protection, CLI and desktop entry. CI pending; no live API or client/device acceptance.

## 0.6.5 — Combined local workspace (0.6.3–0.6.5)

- 0.6.2 CI run 46237331159 passed all four jobs and PR #2 merged. Optional local Tk desktop, explicit offline sync receipts and safe re-run, note compare-and-set, export render preview and PDF page numbers. New CI pending; no remote source, native iOS or graphical device acceptance.

## 0.6.2 — Non-destructive local recovery

- v0.6.1 CI run 46236639460 passed all four jobs; PR #1 merged. Add read-only SQLite backup verification, schema/foreign-key checks, explicit restore to a new file and regression tests. New CI pending.

## 0.6.1 — Local acceptance and maintenance

- Second review CI run 46236146258 succeeded. Explicit migration requirement, schema diagnostics, no-overwrite consistent SQLite backups, redacted database errors, wheel installation smoke test and text validation. New CI pending; no live integrations or device acceptance.

## 0.6.0 — Local file export

- First hardening CI run 46235807092 passed all three jobs. Second review: collection add/rename, private library filters/pagination, sync-history pagination, bounded export query and PDF font error handling. Second-review CI pending.

- Initial export CI run 46235430129 passed all three jobs. Follow-up stage review: local guest catalog import, explicit private notes, verified grant status, UTF-8/NUL validation, and no-create guards on read commands. Revised CI pending.

- Explicit record selection and read-only preview; MD, JSON, CSV, optional PDF with compact/detailed projections.
- Atomic no-clobber publication, no credential or note export, no remote access; synthetic regression tests. CI pending.

## 0.5.0 — Offline change review and memory cache

- v0.4.0 CI passed 28 tests in all three environments.
- Migration 0004_sync adds title lock, revision and private change journal; compare local authorized snapshots without writing, explicitly stage/accept/ignore title changes, reject stale proposals and preserve notes.
- Opt-in bounded expiring synthetic demo cache, never cache private/local catalog or persist queries; default off.
- Local CLI and regression tests. No remote sync, background tasks or cursor API. New CI pending.

## 0.4.0 — Local private collections

- v0.3.0 CI passed: 22 tests in each of three environments.
- Add five private collection/favorite/state/follow tables and migration 0003_collections.
- Add strict bounded authorized JSON import, no-write preview, explicit selection and transactional save, local CLI and regression tests.
- Preserve existing titles/notes and guest isolation; no remote collection reading or browser private account access. New CI pending.

## 0.3.0 — Optional account foundation

- v0.2.0 CI passed on SQLite/Python 3.12, 3.13 and PostgreSQL 16 (17 tests each).
- Add AccountGrant and AccountProvider contracts, migration 0002_accounts and local AES-256-GCM vault with authenticated identity and expiration.
- Add synthetic local operator CLI for private key initialization, multiple demo identities, status and local disconnect. No real credential input, network login or remote revocation.
- Preserve guest-only HTTP API and data isolation; new CI pending.

## 0.2.0 — Guest search and preview

- Fix v0.1.0 health test bind/version mismatch and use INSERT RETURNING instead of driver rowcount for deduplication.
- Add bounded SearchQuery/SearchProvider contracts, visible-only local search, opt-in synthetic demo, local-first merge and detail preview.
- Add minimal responsive read-only guest browser UI with no account prompt, source selection and pagination.
- Preserve /catalog compatibility, no new migration, no remote network, no automatic saving. New CI pending.

## 0.1.0 — Catalog storage and guest mode

- SQLite/PostgreSQL SQLAlchemy Core storage and initial Alembic migration.
- Explicit save policy, preview without persistence, source identity deduplication, separate personal records.
- Loopback read-only guest catalog API with bounded query/pagination and no external login; private-by-default.
- PostgreSQL CI service and storage/HTTP regression tests; no actual external connection or frontend yet.

## 0.0.1 — Initialization

- Establish independent package, initial offline SDK contracts, loopback health service and tests.
- Add CI for Python 3.12/3.13, development rules and documentation.
- No live provider, account login, database, export or host integration yet.
