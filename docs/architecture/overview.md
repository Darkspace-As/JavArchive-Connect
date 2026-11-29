# Architecture

v0.0.1 uses a dependency-free Python core and loopback health service. Future FastAPI transport, storage, UI and exporters must depend on independent contracts rather than JavArchive internals. SDK currently declares only Record, StoragePolicy, ImportAdapter, StorageAdapter and ExportAdapter. No external access or storage is implemented. All real source integrations require authorization and separate review. A future service must enforce authentication and data isolation before any non-loopback use.

## v0.1.0
SQLAlchemy Core with Alembic migration 0001_catalog. SQLite and PostgreSQL dialects share tables; source identity (source, external_id) is the only automatic deduplication key, existing titles and visibility are preserved. Local guest read projection excludes private records and all personal fields. Local CLI performs migration and synthetic seed; HTTP is read-only and loopback. No remote search, authentication or frontend implemented.
