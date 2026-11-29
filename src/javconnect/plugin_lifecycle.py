"""Opt-in lifecycle for the trusted local public-metadata reference client.

No dynamic plugin loading, external catalog, network, or private data access.
"""
import argparse
import json
import os
import stat
from dataclasses import dataclass
from pathlib import Path

from javconnect.host_client import HostClient, LocalTransport, HostUnavailable, PROTOCOL
from javconnect.exporting import write_new

MAX_CONFIG = 4096


@dataclass(frozen=True, slots=True)
class PluginConfig:
    enabled: bool = False
    protocol_version: int = PROTOCOL
    timeout: int = 10
    page_size: int = 24

    def __post_init__(self):
        if type(self.enabled) is not bool or type(self.protocol_version) is not int or self.protocol_version != PROTOCOL:
            raise ValueError("Invalid plugin configuration")
        if type(self.timeout) is not int or not 1 <= self.timeout <= 30:
            raise ValueError("Invalid timeout")
        if type(self.page_size) is not int or not 1 <= self.page_size <= 100:
            raise ValueError("Invalid page size")

    def as_dict(self):
        return {"schema_version": 1, "enabled": self.enabled,
                "protocol_version": self.protocol_version, "timeout": self.timeout,
                "page_size": self.page_size}


def parse_config(raw):
    if not isinstance(raw, bytes) or len(raw) > MAX_CONFIG:
        raise ValueError("Invalid configuration size")
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("Duplicate configuration key")
            result[key] = value
        return result
    try:
        obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
        if not isinstance(obj, dict) or set(obj) != set(PluginConfig().as_dict()):
            raise ValueError("Invalid configuration fields")
        schema = obj.pop("schema_version")
        if type(schema) is not int or schema != 1:
            raise ValueError("Unsupported configuration schema")
        return PluginConfig(**obj)
    except (TypeError, UnicodeError, RecursionError, json.JSONDecodeError):
        raise ValueError("Invalid configuration") from None


def load_config(path):
    path = Path(path)
    if not stat.S_ISREG(path.lstat().st_mode):
        raise ValueError("Regular local configuration file required")
    fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0))
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError("Regular local configuration file required")
        return parse_config(stream.read(MAX_CONFIG + 1))


def save_config(config, path):
    if not isinstance(config, PluginConfig):
        raise ValueError("Invalid configuration")
    write_new(path, (json.dumps(config.as_dict(), indent=2) + "\n").encode(), "json")


class ManagedPlugin:
    """Disabled by default; each enabled operation negotiates compatibility.

    No resident worker, no background process, no automatic retry.
    Configuration changes take effect by constructing a new manager.
    """

    def __init__(self, config=None, *, catalog=None, client_factory=HostClient):
        self.config = PluginConfig() if config is None else config
        if not isinstance(self.config, PluginConfig):
            raise ValueError("Invalid configuration")
        self.catalog = catalog
        self._factory = client_factory

    def _client(self):
        if not self.config.enabled:
            raise HostUnavailable("plugin_disabled")
        if self.catalog is None:
            raise HostUnavailable("catalog_unavailable")
        client = self._factory(LocalTransport(self.catalog, timeout=self.config.timeout))
        handshake = client.manifest()
        return client, handshake

    def status(self):
        if not self.config.enabled:
            return {"status": "disabled", "enabled": False}
        try:
            _, manifest = self._client()
            return {"status": "ready", "enabled": True,
                    "plugin_version": manifest["plugin_version"], "protocol_version": PROTOCOL}
        except HostUnavailable as exc:
            code = str(exc)
            if code not in {"catalog_unavailable", "plugin_unavailable", "invalid_response",
                            "unsupported_version", "incompatible_plugin", "invalid_request"}:
                code = "plugin_unavailable"
            return {"status": "unavailable", "enabled": True, "reason": code}

    def search(self, query="", *, offset=0):
        client, _ = self._client()
        return client.search(query, limit=self.config.page_size, offset=offset)

    def detail(self, source, external_id):
        client, _ = self._client()
        return client.detail(source, external_id)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="action", required=True)
    create = sub.add_parser("config")
    flags = create.add_mutually_exclusive_group()
    flags.add_argument("--enable", action="store_true")
    flags.add_argument("--disable", action="store_true")
    create.add_argument("--timeout", type=int, default=10)
    create.add_argument("--page-size", type=int, default=24)
    create.add_argument("--output", type=Path)
    create.add_argument("--write", action="store_true")
    status = sub.add_parser("status")
    status.add_argument("--config", type=Path)
    status.add_argument("--catalog", type=Path)
    args = parser.parse_args()
    try:
        if args.action == "config":
            if args.write != (args.output is not None):
                parser.error("--output and --write must be used together")
            config = PluginConfig(enabled=args.enable, timeout=args.timeout, page_size=args.page_size)
            if args.write:
                save_config(config, args.output)
            print(json.dumps({"config": config.as_dict(), "written": args.write}))
            return 0
        config = load_config(args.config) if args.config is not None else PluginConfig()
        result = ManagedPlugin(config, catalog=args.catalog).status()
        print(json.dumps(result))
        return int(result["status"] == "unavailable")
    except (ValueError, OSError):
        print(json.dumps({"status": "unavailable", "reason": "invalid_config_or_destination"}))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
