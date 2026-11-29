import pytest

from javconnect.sdk import Record, StoragePolicy


def test_record():
    assert Record("fixture", "demo-001", "Synthetic record").title == "Synthetic record"


@pytest.mark.parametrize("values", [("", "id", "title"), ("fixture", " ", "title"),
                                    ("fixture", "id", "x" * 501)])
def test_invalid_record(values):
    with pytest.raises(ValueError):
        Record(*values)


def test_preview_policy():
    assert StoragePolicy.PREVIEW.value == "preview"
