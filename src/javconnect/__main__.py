"""Loopback-only development server. Guest reads never require external login."""
import argparse
import json
import os
import secrets
import sqlite3
import time
from pathlib import Path
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlsplit

import sqlalchemy as sa

from javconnect import __version__
from javconnect.sdk import Record, StoragePolicy, SearchQuery, AccountGrant
from javconnect.accounts import AccountService, key_file
from javconnect.collections import CollectionService, parse_collection, MAX_FILE
from javconnect.search import SearchService
from javconnect.cache import DemoCache
from javconnect.sync import SyncService
from javconnect.web import ASSETS
from javconnect.exporting import FORMATS, TEMPLATES, select_records, render, write_new
from javconnect.storage import Store, migrate
from javconnect.maintenance import doctor, backup_sqlite, verify_backup, restore_backup


class Handler(BaseHTTPRequestHandler):
    def respond(self, status, body):
        self.send_bytes(status, json.dumps(body, ensure_ascii=False).encode(), "application/json; charset=utf-8")

    def send_bytes(self, status, data, content_type):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; manifest-src 'self'; worker-src 'self'; img-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        # Reject cross-origin browser requests and DNS rebinding.
        if self.headers.get("Host") != f"127.0.0.1:{self.server.server_port}" or self.headers.get("Origin"):
            return self.respond(403, {"error": "local access only"})
        path = urlsplit(self.path)
        if path.path == "/health":
            return self.respond(200, {"status": "ok", "version": __version__})
        if path.path in ASSETS and not path.query:
            content_type, data = ASSETS[path.path]
            return self.send_bytes(200, data, content_type)
        if path.path not in ("/catalog", "/search", "/record"):
            return self.respond(404, {"error": "not found"})
        store = getattr(self.server, "store", None)
        if store is None:
            return self.respond(503, {"error": "catalog unavailable"})
        try:
            if len(path.query) > 4096:
                raise ValueError("Invalid query")
            params = parse_qs(path.query, keep_blank_values=True, max_num_fields=4)
            if any(len(v) != 1 for v in params.values()):
                raise ValueError("Duplicate parameter")
            service = SearchService(store, demo=getattr(self.server, "demo", False), cache=getattr(self.server, "demo_cache", None))
            if path.path == "/search":
                if set(params) - {"q", "scope", "limit", "offset"}:
                    raise ValueError("Invalid parameters")
                result = service.search(SearchQuery(params.get("q", [""])[0],
                    params.get("scope", ["local"])[0], int(params.get("limit", ["24"])[0]),
                    int(params.get("offset", ["0"])[0])))
                return self.respond(200, result)
            if path.path == "/record":
                if set(params) != {"source", "external_id", "origin"}:
                    raise ValueError("Invalid parameters")
                result = service.detail(params["source"][0], params["external_id"][0], params["origin"][0])
                return self.respond(200 if result else 404, result or {"error": "not found"})
            if set(params) - {"q", "limit", "offset"} or any(len(v) != 1 for v in params.values()):
                raise ValueError("Invalid parameters")
            rows = store.guest_page(query=params.get("q", [""])[0],
                                    limit=int(params.get("limit", ["24"])[0]),
                                    offset=int(params.get("offset", ["0"])[0]))
        except ValueError:
            return self.respond(400, {"error": "invalid query"})
        except sa.exc.SQLAlchemyError:
            return self.respond(503, {"error": "catalog unavailable"})
        return self.respond(200, {"records": rows})

    def log_message(self, format, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["serve", "compact-import", "migrate", "seed-demo", "account-key-init", "account-demo", "accounts", "account-disconnect", "collection-import", "collection-create", "collections", "collection-items", "collection-remove", "library", "favorite", "record-status", "follow", "follows", "sync-preview", "sync-stage", "sync-history", "sync-resolve", "title-edit", "title-unlock", "export", "note", "note-set", "catalog-import", "collection-add", "collection-rename", "doctor", "backup", "backup-verify", "backup-restore", "desktop", "sync-run", "knowledge-export", "knowledge-profile", "notion-login", "notion-sync", "notion-refresh", "notion-pages", "notion-check", "notion-history", "notion-delivery", "notion-reconcile", "private-web"], nargs="?", default="serve")
    parser.add_argument("--demo-provider", action="store_true", help="Enable synthetic demo only")
    parser.add_argument("--account-id", help="Local account ID for authorized account operations")
    parser.add_argument("--delivery-id", help="Local Notion delivery receipt ID")
    parser.add_argument("--cursor", help="Explicit Notion search pagination cursor")
    parser.add_argument("--parent-page", help="Explicit authorized Notion parent page UUID")
    parser.add_argument("--demo-subject", default="example", help="Synthetic account name only")
    parser.add_argument("--file", type=Path, help="Authorized local JSON collection file")
    parser.add_argument("--guest-visible", action="store_true", help="Explicit approval for local guest catalog publication")
    parser.add_argument("--save", action="store_true", help="Explicitly save selected collection records")
    parser.add_argument("--select", type=int, action="append", help="Zero-based record index after deduplication; repeat to select multiple")
    parser.add_argument("--name", help="Local collection name")
    parser.add_argument("--collection-id")
    parser.add_argument("--record-id")
    parser.add_argument("--status", choices=["planned", "in_progress", "completed", "archived"])
    parser.add_argument("--source")
    parser.add_argument("--external-id")
    parser.add_argument("--label")
    parser.add_argument("--remove", action="store_true", help="Remove favorite or follow")
    parser.add_argument("--demo-cache", action="store_true", help="Opt-in memory-only synthetic demo cache")
    parser.add_argument("--change-id")
    parser.add_argument("--decision", choices=["accept", "ignore"])
    parser.add_argument("--title")
    parser.add_argument("--format", choices=FORMATS, default="md")
    parser.add_argument("--template", choices=TEMPLATES)
    parser.add_argument("--export-id", action="append")
    parser.add_argument("--all-records", action="store_true")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--font", type=Path)
    parser.add_argument("--query", default="")
    parser.add_argument("--favorite-only", action="store_true")
    parser.add_argument("--limit", type=int, default=100)
    parser.add_argument("--offset", type=int, default=0)
    parser.add_argument("--receipt-dir", type=Path)
    parser.add_argument("--target", choices=("obsidian", "notion"))
    parser.add_argument("--profile", type=Path, help="Read an explicit local knowledge preferences file")
    parser.add_argument("--conflict-copy", action="store_true", help="Create a separate Markdown revision when an existing note differs")
    parser.add_argument("--render-preview", action="store_true", help="Render export in memory before writing")
    args = parser.parse_args()
    if args.action in {"notion-delivery", "notion-reconcile"} and not args.delivery_id:
        parser.error("--delivery-id required")
    if args.action == "notion-reconcile" and not args.save:
        parser.error("Explicit --save required to store lookup result")
    if args.action in {"notion-history", "notion-delivery", "notion-reconcile"} and args.write:
        parser.error("No remote writes are allowed for receipt operations")
    if args.action in {"notion-refresh", "notion-pages", "notion-check"} and not args.account_id:
        parser.error("Notion account ID required")
    if args.action == "notion-refresh" and not args.save:
        parser.error("Explicit --save required for token rotation")
    if args.action == "notion-check" and args.write:
        parser.error("notion-check is read-only")
    if args.action in {"notion-sync", "notion-check"}:
        if not args.parent_page or bool(args.export_id) == args.all_records or (args.write and not args.account_id):
            parser.error("notion-sync requires --parent-page, explicit selection; --write also requires --account-id")
        if args.profile is not None or args.output is not None:
            parser.error("Notion direct sync does not use files or profiles")
    if args.action == "notion-login" and not args.save:
        parser.error("notion-login requires explicit --save for encrypted authorization storage")
    if args.profile is not None:
        if args.action != "knowledge-export" or args.target is not None or args.template is not None or args.conflict_copy:
            parser.error("--profile is only for knowledge-export and cannot be combined with target/template/conflict flags")
        from javconnect.profiles import load_profile
        try:
            profile = load_profile(args.profile)
        except (ValueError, OSError):
            raise SystemExit("Invalid local knowledge profile") from None
        args.target, args.template, args.conflict_copy = profile.target, profile.template, profile.conflict_copy
    args.template = args.template or ("reference" if args.action in {"notion-sync", "notion-check"} else "detailed")
    if args.action == "knowledge-profile":
        from javconnect.profiles import KnowledgeProfile, save_profile
        if not args.target or args.write != (args.output is not None):
            parser.error("Specify --target; --output and --write are required together to create a new profile")
        try:
            profile = KnowledgeProfile(args.target, args.template, args.conflict_copy)
            if args.write:
                save_profile(profile, args.output)
            print(json.dumps({"profile": profile.as_dict(), "written": args.write}))
        except (ValueError, OSError):
            raise SystemExit("Cannot create knowledge profile; check options or destination") from None
        return
    if args.conflict_copy and (args.action != "knowledge-export" or args.target != "obsidian"):
        parser.error("--conflict-copy requires knowledge-export --target obsidian")
    if args.action == "knowledge-export":
        if not args.target or args.output is None or bool(args.export_id) == args.all_records:
            parser.error("knowledge-export requires --target, existing --output directory and explicit record selection")
    if args.action == "sync-run" and (args.file is None or args.save != (args.receipt_dir is not None)):
        parser.error("sync-run requires --file; staging requires --save and --receipt-dir")
    if args.action in {"backup-verify", "backup-restore"}:
        if args.file is None:
            parser.error("Backup file required via --file")
        if args.action == "backup-verify" and (args.write or args.output is not None):
            parser.error("Verification is read-only")
        if args.action == "backup-restore" and (not args.write or args.output is None):
            parser.error("Restoration requires explicit --output and --write")
        try:
            if args.action == "backup-verify":
                report = verify_backup(args.file)
                print(json.dumps(report))
                if not report["valid"]:
                    raise SystemExit(1)
            else:
                restore_backup(args.file, args.output)
                print(json.dumps({"restored": True, "active_catalog_unchanged": True}))
        except (ValueError, OSError, sqlite3.Error, sa.exc.SQLAlchemyError):
            raise SystemExit("Backup verification or recovery failed") from None
        return
    if args.action == "backup" and (not args.write or args.output is None):
        parser.error("backup requires --output and --write")
    if args.action in {"collection-add", "collection-rename"}:
        if not args.save or not args.collection_id or (args.action == "collection-add" and not args.record_id) or (args.action == "collection-rename" and not args.name):
            parser.error("Explicit --save, --collection-id and record ID or name required")
    if args.action == "note-set" and (not args.save or not args.record_id or args.file is None):
        parser.error("note-set requires --record-id, --file and --save")
    if args.action == "note" and not args.record_id:
        parser.error("note requires --record-id")
    if args.action == "note-set":
        try:
            with args.file.open("rb") as stream:
                raw = stream.read(40001)
            if len(raw) > 40000:
                raise ValueError("Note too large")
            note = raw.decode("utf-8")
        except (OSError, ValueError):
            raise SystemExit("Invalid note file") from None
    if args.action == "export":
        if bool(args.export_id) == args.all_records:
            parser.error("Select --export-id or --all-records")
        if args.write != (args.output is not None):
            parser.error("--write and --output must be used together")
    sync_actions = {"sync-preview", "sync-stage", "sync-history", "sync-resolve", "title-edit", "title-unlock"}
    if args.demo_cache and not args.demo_provider:
        parser.error("--demo-cache requires --demo-provider")
    if args.action in {"sync-stage", "sync-resolve", "title-edit", "title-unlock"} and not args.save:
        parser.error("Explicit --save required")
    if args.action in {"sync-preview", "sync-stage"}:
        if args.file is None:
            parser.error("--file required")
        try:
            with args.file.open("rb") as stream:
                snapshot = parse_collection(stream.read(MAX_FILE + 1))
            if args.select is not None:
                snapshot = type(snapshot)(snapshot.name, tuple(CollectionService._selected(snapshot, args.select)))
        except (OSError, ValueError):
            raise SystemExit("Invalid snapshot") from None
    collection_actions = {"compact-import", "collection-import", "collection-create", "collections", "collection-items",
                          "collection-remove", "library", "favorite", "record-status", "follow", "follows", "note", "note-set", "collection-add", "collection-rename"}
    # A preview must not initialize even an empty database file.
    if args.action == "catalog-import" and args.save != args.guest_visible:
        parser.error("Catalog publication requires both --save and --guest-visible")
    if args.action == "compact-import" and args.guest_visible:
        parser.error("Compact import is private only")
    if args.action in {"compact-import", "collection-import", "catalog-import"}:
        if args.file is None:
            parser.error("--file is required")
        try:
            with args.file.open("rb") as stream:
                if args.action == "compact-import":
                    from javconnect.compact_exchange import parse_compact, MAX_COMPACT
                    snapshot = parse_compact(stream.read(MAX_COMPACT + 1), args.name if args.name is not None else "Imported local references")
                else:
                    snapshot = parse_collection(stream.read(MAX_FILE + 1))
            if not args.save:
                result = CollectionService.preview(snapshot, selected=args.select)
                print(json.dumps(result, ensure_ascii=False))
                return
        except (OSError, ValueError):
            raise SystemExit("Invalid collection file or selection") from None
    account_actions = {"account-key-init", "account-demo", "accounts", "account-disconnect"}
    key = None
    if args.action in account_actions or args.action in {"notion-login", "notion-refresh", "notion-pages", "notion-check", "notion-reconcile"} or (args.action == "notion-sync" and args.write):
        location = os.getenv("JAVCONNECT_VAULT_KEY_FILE")
        if not location:
            parser.error("Set JAVCONNECT_VAULT_KEY_FILE to an absolute private key path")
        try:
            key = key_file(Path(location), create=args.action == "account-key-init")
        except (OSError, ValueError):
            raise SystemExit("Cannot initialize or open private vault key") from None
        if args.action == "account-key-init":
            print("Private vault key initialized")
            return
    # Only explicit migration may initialize a missing database.
    existing_actions = args.action != "migrate"
    url = os.getenv("JAVCONNECT_DATABASE_URL")
    if not url:
        root = Path.home() / ".javconnect"
        if existing_actions and not (root / "catalog.sqlite").is_file():
            raise SystemExit("Existing catalog required")
        root.mkdir(mode=0o700, exist_ok=True)
        if root.is_symlink() or not root.is_dir() or root.stat().st_mode & 0o077:
            raise SystemExit("Use a private database directory")
        path = root / "catalog.sqlite"
        if path.is_symlink():
            raise SystemExit("Symlink database path rejected")
        if not path.exists():
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            os.close(fd)
        if not path.is_file() or path.stat().st_mode & 0o077:
            raise SystemExit("Use a private database file")
        url = sa.URL.create("sqlite", database=str(path))
    if existing_actions:
        parsed = sa.make_url(url)
        if parsed.get_backend_name() == "sqlite" and (not parsed.database or not Path(parsed.database).is_file()):
            raise SystemExit("Existing catalog required")
    try:
        engine = sa.create_engine(url, hide_parameters=True)
        store = Store(engine)
    except (ValueError, ImportError, sa.exc.SQLAlchemyError):
        raise SystemExit("Invalid database configuration") from None
    try:
        if args.action == "doctor":
            report = doctor(engine)
            print(json.dumps(report, ensure_ascii=False))
            if not report["ready"]:
                raise SystemExit(1)
            return
        if args.action not in {"migrate", "backup"} and not doctor(engine)["ready"]:
            raise SystemExit("Catalog schema not ready; back up and run migrate")
        if args.action == "backup":
            backup_sqlite(engine, args.output)
            print(json.dumps({"written": True, "backend": "sqlite"}))
            return
        if args.action == "migrate":
            migrate(engine)
        elif args.action == "catalog-import":
            try:
                batch = tuple(CollectionService._selected(snapshot, args.select))
                if not batch:
                    raise ValueError("Select at least one record")
                store.save(batch, policy=StoragePolicy.SAVE, guest_visible=True)
                print(json.dumps({"submitted": len(batch), "guest_visible_requested": True,
                                  "existing_records_unchanged": True}))
            except ValueError:
                raise SystemExit("Invalid catalog import") from None
        elif args.action == "seed-demo":
            store.save((Record("fixture", "DEMO-001", "Synthetic museum catalog example"),),
                       policy=StoragePolicy.SAVE, guest_visible=True)
        elif args.action == "private-web":
            from javconnect.private_web import serve_private
            serve_private(engine)
        elif args.action == "desktop":
            try:
                from javconnect.desktop import launch
                launch(engine)
            except ImportError:
                raise SystemExit("Desktop requires Tkinter and a graphical environment") from None
        elif args.action == "sync-run":
            from javconnect.local_tasks import run_snapshot
            print(json.dumps(run_snapshot(engine, "local-operator", args.file, stage=args.save,
                                          receipt_dir=args.receipt_dir), ensure_ascii=False))
        elif args.action == "notion-login":
            from javconnect.notion_sync import login
            try:
                grant = login(os.environ.get("JAVCONNECT_NOTION_CLIENT_ID", ""),
                              os.environ.get("JAVCONNECT_NOTION_CLIENT_SECRET", ""))
                uid = AccountService(engine, key).connect("local-operator", grant)
            except (ValueError, OSError, KeyError, TypeError):
                raise SystemExit("Notion authorization failed; check configured integration and redirect URI") from None
            print(json.dumps({"id": uid, "provider": "notion", "status": "stored"}))
        elif args.action in {"notion-refresh", "notion-pages"}:
            from javconnect.notion_sync import refresh_grant, list_pages
            from javconnect.accounts import GrantUnavailable
            service = AccountService(engine, key)
            try:
                if args.action == "notion-refresh":
                    uid = service.renew("local-operator", args.account_id, lambda grant: refresh_grant(grant,
                        os.environ.get("JAVCONNECT_NOTION_CLIENT_ID", ""), os.environ.get("JAVCONNECT_NOTION_CLIENT_SECRET", "")))
                    result = {"id": uid, "status": "renewed"}
                else:
                    result = list_pages(service.grant("local-operator", args.account_id), args.query, args.cursor)
                print(json.dumps(result, ensure_ascii=False))
            except (ValueError, OSError, KeyError, TypeError, GrantUnavailable):
                raise SystemExit("Notion operation failed; check authorization or reauthorize") from None
        elif args.action in {"notion-history", "notion-delivery", "notion-reconcile"}:
            from javconnect.notion_ledger import DeliveryLedger
            from javconnect.accounts import GrantUnavailable
            ledger = DeliveryLedger(engine, "local-operator")
            try:
                if args.action == "notion-history":
                    result = ledger.history(account_id=args.account_id, limit=args.limit, offset=args.offset)
                elif args.action == "notion-delivery":
                    result = ledger.detail(args.delivery_id)
                else:
                    result = ledger.reconcile(AccountService(engine, key), args.delivery_id)
                print(json.dumps(result, ensure_ascii=False))
            except (ValueError, OSError, KeyError, TypeError, GrantUnavailable):
                raise SystemExit("Delivery lookup failed; inspect local history") from None
        elif args.action in {"notion-sync", "notion-check"}:
            from javconnect.notion_sync import plan, find_delivery
            from javconnect.notion_ledger import DeliveryLedger
            from javconnect.accounts import GrantUnavailable
            try:
                rows = select_records(engine, "local-operator", ids=args.export_id, all_records=args.all_records)
                payload = plan(rows, args.parent_page, args.template)
                if args.action == "notion-check" or args.write:
                    grant = AccountService(engine, key).grant("local-operator", args.account_id)
                    result = find_delivery(grant, payload) if args.action == "notion-check" else DeliveryLedger(engine, "local-operator").send(
                        AccountService(engine, key), args.account_id, [row["id"] for row in rows], args.parent_page, args.template)
                else:
                    result = {"status": "preview", "network_used": False}
                print(json.dumps({**result, "count": len(rows), "parent_page": payload["parent"]["page_id"]}))
            except (ValueError, OSError, KeyError, TypeError, GrantUnavailable):
                raise SystemExit("Notion sync failed or unconfirmed; inspect the target page before retrying") from None
        elif args.action == "knowledge-export":
            from javconnect.knowledge import deliver
            rows = select_records(engine, "local-operator", ids=args.export_id, all_records=args.all_records)
            result = deliver(rows, args.target, args.output, template=args.template, write=args.write,
                             conflict_copy=args.conflict_copy)
            print(json.dumps(result, ensure_ascii=False))
            if result["counts"]["conflict"] or result["counts"]["failed"]:
                raise SystemExit(1)
        elif args.action == "export":
            try:
                rows = select_records(engine, "local-operator", ids=args.export_id, all_records=args.all_records)
                summary = {"count": len(rows), "format": args.format,
                           "template": args.template, "written": args.write}
                if args.write or args.render_preview:
                    data = render(rows, args.format, template=args.template, font_path=args.font)
                    summary["bytes"] = len(data)
                    if args.write:
                        write_new(args.output, data, args.format)
                print(json.dumps(summary))
            except (ValueError, OSError, ImportError, sa.exc.SQLAlchemyError):
                raise SystemExit("Export failed: check selection, existing catalog, destination or PDF support") from None
        elif args.action in sync_actions:
            service = SyncService(engine, "local-operator")
            try:
                if args.action in {"sync-preview", "sync-stage"}:
                    result = service.compare(snapshot, stage=args.action == "sync-stage")
                elif args.action == "sync-history":
                    result = service.history(limit=args.limit, offset=args.offset)
                elif args.action == "sync-resolve":
                    result = {"status": service.resolve(args.change_id, args.decision)}
                elif args.action == "title-edit":
                    service.edit_title(args.record_id, args.title)
                    result = {"ok": True}
                else:
                    service.unlock_title(args.record_id)
                    result = {"ok": True}
                print(json.dumps(result, ensure_ascii=False))
            except ValueError:
                raise SystemExit("Invalid sync operation or unavailable record") from None
        elif args.action in collection_actions:
            service = CollectionService(engine, "local-operator")
            try:
                if args.action in {"collection-import", "compact-import"}:
                    result = service.import_snapshot(snapshot, selected=args.select, policy=StoragePolicy.SAVE)
                elif args.action == "collection-create":
                    result = {"collection_id": service.create(args.name)}
                elif args.action == "collections":
                    result = service.lists()
                elif args.action == "collection-items":
                    result = service.items(args.collection_id)
                elif args.action == "collection-remove":
                    result = {"removed": service.remove(args.collection_id, args.record_id)}
                elif args.action == "collection-add":
                    service.add(args.collection_id, args.record_id)
                    result = {"ok": True}
                elif args.action == "collection-rename":
                    service.rename(args.collection_id, args.name)
                    result = {"ok": True}
                elif args.action == "library":
                    result = service.library(query=args.query, favorite_only=args.favorite_only,
                                             status=args.status, limit=args.limit, offset=args.offset)
                elif args.action == "favorite":
                    service.favorite(args.record_id, enabled=not args.remove)
                    result = {"ok": True}
                elif args.action == "record-status":
                    service.set_status(args.record_id, args.status)
                    result = {"ok": True}
                elif args.action == "note":
                    result = {"note": service.note(args.record_id)}
                elif args.action == "note-set":
                    service.set_note(args.record_id, note)
                    result = {"ok": True}
                elif args.action == "follow":
                    service.follow(args.source, args.external_id, args.label, enabled=not args.remove)
                    result = {"ok": True}
                else:
                    result = service.follows()
                print(json.dumps(result, ensure_ascii=False))
            except ValueError:
                raise SystemExit("Invalid collection operation or unavailable record") from None
        elif args.action in account_actions:
            service = AccountService(engine, key)
            owner = "local-operator"
            if args.action == "account-demo":
                # No real credentials accepted, collected, or transmitted.
                grant = AccountGrant("fixture", args.demo_subject, int(time.time()) + 3600,
                                     secrets.token_bytes(32))
                print(json.dumps({"id": service.connect(owner, grant), "status": "stored",
                                  "provider": "fixture", "synthetic": True}))
            elif args.action == "accounts":
                print(json.dumps(service.list(owner), ensure_ascii=False))
            elif args.action == "account-disconnect":
                if not args.account_id:
                    parser.error("--account-id is required")
                if not service.disconnect(owner, args.account_id):
                    raise SystemExit("Local account not found")
                print("Local grant removed; no remote revocation was attempted")
        else:
            with HTTPServer(("127.0.0.1", 8765), Handler) as server:
                server.store = store
                server.demo = args.demo_provider
                server.demo_cache = DemoCache() if args.demo_cache else None
                print("Development catalog: http://127.0.0.1:8765/", flush=True)
                server.serve_forever()
    except (sa.exc.SQLAlchemyError, OSError, sqlite3.Error, ValueError):
        raise SystemExit("Database operation failed; check configuration, schema or destination") from None
    finally:
        engine.dispose()


if __name__ == "__main__":
    main()
