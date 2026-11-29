# Changelog

## 0.1.0 — Catalog storage and guest mode

- SQLite/PostgreSQL SQLAlchemy Core storage and initial Alembic migration.
- Explicit save policy, preview without persistence, source identity deduplication, separate personal records.
- Loopback read-only guest catalog API with bounded query/pagination and no external login; private-by-default.
- PostgreSQL CI service and storage/HTTP regression tests; no actual external connection or frontend yet.

## 0.0.1 — Initialization

- Establish independent package, initial offline SDK contracts, loopback health service and tests.
- Add CI for Python 3.12/3.13, development rules and documentation.
- No live provider, account login, database, export or host integration yet.
