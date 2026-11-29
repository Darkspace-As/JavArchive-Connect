import json
import subprocess
import sys

import pytest
import sqlalchemy as sa

from javconnect.profiles import KnowledgeProfile, parse_profile, load_profile, save_profile
from javconnect.exporting import render
from javconnect.collections import CollectionService
from javconnect.sdk import CollectionSnapshot, Record, StoragePolicy
from javconnect.storage import migrate


def test_profile_roundtrip_and_validation(tmp_path):
    profile = KnowledgeProfile("obsidian", "reference", True)
    target = tmp_path / "profile.json"
    save_profile(profile, target)
    assert load_profile(target) == profile
    with pytest.raises(FileExistsError):
        save_profile(KnowledgeProfile("notion"), target)
    assert load_profile(target) == profile
    for payload in (
        dict(profile.as_dict(), write=True),
        dict(profile.as_dict(), output="/tmp"),
        dict(profile.as_dict(), schema_version=True),
        dict(profile.as_dict(), target="notion"),
        dict(profile.as_dict(), conflict_copy=1),
        dict(profile.as_dict(), template=[]),
    ):
        with pytest.raises(ValueError):
            parse_profile(json.dumps(payload).encode())
    with pytest.raises(ValueError):
        parse_profile(b'{"schema_version":1,"schema_version":1}')
    with pytest.raises(ValueError):
        parse_profile(b" " * 4097)
    link = tmp_path / "link.json"
    link.symlink_to(target)
    with pytest.raises(ValueError):
        load_profile(link)


def test_reference_template_excludes_internal_fields():
    row = dict(title="Museum", source="fixture", external_id="A",
               id="internal", favorite=True, status="completed", note="private")
    exported = json.loads(render([row], "json", template="reference"))["records"][0]
    assert exported == dict(title="Museum", source="fixture", external_id="A", status="completed")


def test_profile_cli_explicit_consent(tmp_path, monkeypatch):
    db = tmp_path / "catalog.sqlite"
    url = f"sqlite:///{db}"
    monkeypatch.setenv("JAVCONNECT_DATABASE_URL", url)
    profile = tmp_path / "profile.json"
    out = tmp_path / "out"
    out.mkdir()
    def run(*args):
        return subprocess.run([sys.executable, "-m", "javconnect", *args],
                              capture_output=True, text=True, timeout=20)
    params = ("knowledge-profile", "--target", "obsidian", "--template", "reference")
    preview = run(*params)
    assert preview.returncode == 0, preview.stderr
    assert not json.loads(preview.stdout)["written"]
    assert not db.exists()
    assert run(*params, "--output", str(profile)).returncode != 0
    assert not profile.exists()
    assert run(*params, "--output", str(profile), "--write").returncode == 0
    assert not db.exists()
    assert run(*params, "--output", str(profile), "--write").returncode != 0
    engine = sa.create_engine(url)
    try:
        migrate(engine)
        CollectionService(engine, "local-operator").import_snapshot(
            CollectionSnapshot("Museum", (Record("fixture", "A", "Museum"),)),
            policy=StoragePolicy.SAVE)
    finally:
        engine.dispose()
    args = ("knowledge-export", "--profile", str(profile), "--all-records", "--output", str(out))
    assert run(*args, "--target", "notion").returncode != 0
    result = run(*args)
    assert result.returncode == 0, result.stderr
    assert not list(out.iterdir())
    result = run(*args, "--write")
    assert result.returncode == 0, result.stderr
    assert len(list(out.glob("*.md"))) == 1
