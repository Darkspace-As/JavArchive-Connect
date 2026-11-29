"""Local operator-side credential vault. No HTTP or real provider login."""
import json
import os
import stat
import time
from pathlib import Path
from uuid import uuid4

import sqlalchemy as sa
from sqlalchemy.dialects import sqlite, postgresql
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.exceptions import InvalidTag

from javconnect.sdk import AccountGrant, valid_text
from javconnect.storage import accounts, credentials


class GrantUnavailable(Exception):
    """Safe, deliberately indistinguishable credential failure."""


def key_file(path: Path, *, create=False):
    """Explicit operator-owned key outside the catalog; never print it."""
    path = Path(path)
    if not path.is_absolute():
        raise ValueError("Use absolute key path")
    if not hasattr(os, "O_NOFOLLOW"):
        raise ValueError("Private key files require POSIX no-follow support")
    flags = os.O_NOFOLLOW
    if create:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | flags, 0o600)
        try:
            with os.fdopen(fd, "wb") as stream:
                stream.write(AESGCM.generate_key(bit_length=256))
                stream.flush()
                os.fsync(stream.fileno())
        except BaseException:
            path.unlink(missing_ok=True)
            raise
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | flags)
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077 or info.st_uid != os.getuid():
            raise ValueError("Key must be private and owned by the current user")
        key = stream.read(33)
    if len(key) != 32:
        raise ValueError("Invalid key")
    return key


def _owner(value):
    if not valid_text(value, 100):
        raise ValueError("Invalid owner")
    return value


def _aad(row, expires):
    # Bind authenticated ciphertext to immutable identity and expiration.
    return json.dumps(["javconnect-grant-v1", row["id"], row["owner"],
                       row["provider"], row["subject"], expires],
                      ensure_ascii=False, separators=(",", ":")).encode()


class AccountService:
    """Only called by trusted local operator code; owner is not authentication."""
    def __init__(self, engine, key, *, clock=time.time):
        if engine.dialect.name not in ("sqlite", "postgresql") or len(key) != 32:
            raise ValueError("Invalid vault configuration")
        self.engine = engine
        self.aead = AESGCM(key)
        self.clock = clock

    def connect(self, owner, grant):
        _owner(owner)
        if not isinstance(grant, AccountGrant) or grant.expires_at <= int(self.clock()):
            raise ValueError("Active authorized grant required")
        insert = sqlite.insert if self.engine.dialect.name == "sqlite" else postgresql.insert
        with self.engine.begin() as conn:
            conn.execute(insert(accounts).values(
                id=str(uuid4()), owner=owner, provider=grant.provider, subject=grant.subject
            ).on_conflict_do_nothing(index_elements=["owner", "provider", "subject"]))
            row = conn.execute(sa.select(accounts).where(
                accounts.c.owner == owner, accounts.c.provider == grant.provider,
                accounts.c.subject == grant.subject).with_for_update()).mappings().one()
            nonce = os.urandom(12)
            values = dict(nonce=nonce, ciphertext=self.aead.encrypt(
                nonce, grant.access_token, _aad(row, grant.expires_at)), expires_at=grant.expires_at)
            conn.execute(insert(credentials).values(account_id=row["id"], **values)
                         .on_conflict_do_update(index_elements=["account_id"], set_=values))
            return row["id"]

    def list(self, owner):
        _owner(owner)
        stmt = sa.select(accounts.c.id, accounts.c.provider, accounts.c.subject,
                         credentials.c.expires_at, credentials.c.nonce, credentials.c.ciphertext, accounts.c.owner).select_from(
            accounts.outerjoin(credentials)).where(accounts.c.owner == owner).order_by(accounts.c.id)
        with self.engine.connect() as conn:
            result = []
            for row in conn.execute(stmt).mappings():
                expires = row["expires_at"]
                status = "disconnected" if expires is None else "expired" if expires <= int(self.clock()) else "stored"
                if status == "stored":
                    try:
                        self.aead.decrypt(row["nonce"], row["ciphertext"], _aad(row, expires))
                    except (InvalidTag, ValueError, TypeError):
                        status = "unavailable"
                result.append({key: row[key] for key in ("id", "provider", "subject", "expires_at")} | {"status": status})
            return result

    def grant(self, owner, account_id):
        """Trusted internal read only; no raw token may be returned by HTTP/CLI."""
        _owner(owner)
        stmt = sa.select(accounts, credentials.c.nonce, credentials.c.ciphertext,
                         credentials.c.expires_at).select_from(accounts.join(credentials)).where(
                             accounts.c.owner == owner, accounts.c.id == account_id)
        with self.engine.connect() as conn:
            row = conn.execute(stmt).mappings().first()
        if row is None or row["expires_at"] <= int(self.clock()):
            raise GrantUnavailable("Grant unavailable")
        try:
            token = self.aead.decrypt(row["nonce"], row["ciphertext"], _aad(row, row["expires_at"]))
        except (InvalidTag, ValueError):
            raise GrantUnavailable("Grant unavailable") from None
        return AccountGrant(row["provider"], row["subject"], row["expires_at"], token)

    def renew(self, owner, account_id, renewal):
        """Serialize a token rotation for an existing, active owner-scoped grant."""
        _owner(owner)
        with self.engine.begin() as conn:
            # Acquire a write lock before decrypting: SQLite and PostgreSQL
            # both serialize rotations/disconnects through the account row.
            locked = conn.execute(accounts.update().where(
                accounts.c.owner == owner, accounts.c.id == account_id
            ).values(subject=accounts.c.subject).returning(accounts.c.id)).scalar_one_or_none()
            if locked is None:
                raise GrantUnavailable("Grant unavailable")
            row = conn.execute(sa.select(accounts, credentials.c.nonce, credentials.c.ciphertext,
                credentials.c.expires_at).select_from(accounts.join(credentials)).where(
                accounts.c.owner == owner, accounts.c.id == account_id)).mappings().first()
            if row is None or row["expires_at"] <= int(self.clock()):
                raise GrantUnavailable("Grant unavailable; reauthorize")
            try:
                token = self.aead.decrypt(row["nonce"], row["ciphertext"], _aad(row, row["expires_at"]))
            except (InvalidTag, ValueError, TypeError):
                raise GrantUnavailable("Grant unavailable") from None
            current = AccountGrant(row["provider"], row["subject"], row["expires_at"], token)
            updated = renewal(current)
            if (not isinstance(updated, AccountGrant) or updated.provider != current.provider
                    or updated.subject != current.subject or updated.expires_at <= int(self.clock())):
                raise ValueError("Invalid renewed grant")
            nonce = os.urandom(12)
            conn.execute(credentials.update().where(credentials.c.account_id == account_id).values(
                nonce=nonce, ciphertext=self.aead.encrypt(nonce, updated.access_token,
                _aad(row, updated.expires_at)), expires_at=updated.expires_at))
            return account_id

    def disconnect(self, owner, account_id):
        """Delete current local grant only; never claim remote revocation."""
        _owner(owner)
        with self.engine.begin() as conn:
            row = conn.execute(sa.select(accounts.c.id).where(
                accounts.c.owner == owner, accounts.c.id == account_id).with_for_update()).first()
            if row is None:
                return False
            conn.execute(credentials.delete().where(credentials.c.account_id == account_id))
            return True
