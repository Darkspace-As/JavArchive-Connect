# Architecture

v0.0.1 uses a dependency-free Python core and loopback health service. Future FastAPI transport, storage, UI and exporters must depend on independent contracts rather than JavArchive internals. SDK currently declares only Record, StoragePolicy, ImportAdapter, StorageAdapter and ExportAdapter. No external access or storage is implemented. All real source integrations require authorization and separate review. A future service must enforce authentication and data isolation before any non-loopback use.

## v0.1.0
SQLAlchemy Core with Alembic migration 0001_catalog. SQLite and PostgreSQL dialects share tables; source identity (source, external_id) is the only automatic deduplication key, existing titles and visibility are preserved. Local guest read projection excludes private records and all personal fields. Local CLI performs migration and synthetic seed; HTTP is read-only and loopback. No remote search, authentication or frontend implemented.

## v0.2.0
SearchQuery/SearchProvider contracts; SearchService combines explicitly guest-visible local records and opt-in synthetic examples, uses source identity for deduplication, and never persists previews. The local HTML/JS/CSS interface is served by the existing loopback-only server, uses textContent, CSP and no-store; no authentication or network provider has been implemented. Existing /catalog API and migration 0001 remain unchanged. The earlier failed PostgreSQL dedup test is addressed with INSERT RETURNING; no existing orphan records are deleted automatically.

## v0.3.0
Optional account contracts and local operator-side vault. Two new tables separate account identity and authenticated encrypted grant. AES-GCM associated data binds identity and expiration. Key is a private externally selected file, never sent to web. Local owner scope is not server authentication; no HTTP account APIs or third-party login. Guest search remains independent. See accounts.md.

## v0.4.0
Five private tables and a local operator collection service. Authorized JSON snapshots are parsed without network, bounded to 1 MiB/500 entries, previewed without persistence, saved only explicitly. Owner scopes filter private projections; not production authentication. Source identity remains global; private records without matching owner access are rejected rather than exposed. Existing titles, visibility, notes and records are preserved. Guest web unchanged.

## v0.5.0
Offline sync is a local file comparison workflow, not network synchronization. Compare only already-owned private records; explicit stage stores a deduplicated proposal and explicit resolve applies a compare-and-swap title update or records ignored/stale. Manual title edits lock the title and increment revision; notes, public metadata and other owners are unchanged. Optional bounded process memory cache only contains fixed synthetic demo results, no database cache, default disabled. Guest API unchanged.

## v0.6.0
Local-only exporter uses the owner-scoped library projection and explicit selection. Rendering is separate from no-clobber publication; no DB schema change, HTTP endpoint, account data, note export or remote integration. See export.md.

## v0.8.0
Host-independent versioned public metadata bridge: in-process Python and one-shot local stdio with read-only SQLite. No provider networking, credentials, private records, or writes. Original host repository unchanged. See host-bridge.md.
