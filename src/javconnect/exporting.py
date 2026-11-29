"""Local-only export of authorized, non-explicit catalog metadata."""
import csv
import io
import json
import os
import tempfile
from pathlib import Path

from javconnect.collections import CollectionService

FORMATS = ("md", "json", "csv", "pdf")
TEMPLATES = {"compact": ("title", "source", "external_id"),
             "reference": ("title", "source", "external_id", "status"),
             "detailed": ("title", "source", "external_id", "id", "favorite", "status")}
MAX_RECORDS = 500


def select_records(engine, owner, *, ids=None, all_records=False):
    """Use the private library projection; never access credentials or guest API."""
    if type(all_records) is not bool or bool(ids) == all_records:
        raise ValueError("Select record IDs or explicitly request all records")
    if ids and (not isinstance(ids, (list, tuple)) or len(ids) > MAX_RECORDS or any(not isinstance(i, str) or not i for i in ids)):
        raise ValueError("Invalid record selection")
    rows = CollectionService(engine, owner).library(ids=ids if not all_records else None, limit=MAX_RECORDS + 1)
    if not all_records:
        selected = set(ids)
        rows = [row for row in rows if row["id"] in selected]
        if {row["id"] for row in rows} != selected:
            raise ValueError("Record unavailable")
    if not rows or len(rows) > MAX_RECORDS:
        raise ValueError("Export requires 1 to 500 records")
    return rows


def _text(value):
    return "" if value is None else str(value)


def _md(value):
    # Encode punctuation as entities, so imported strings cannot create links,
    # HTML, Obsidian embeds, headings, or executable Markdown syntax.
    return "".join(c if c.isalnum() or c == " " else f"&#{ord(c)};"
                   for c in _text(value).replace("\r", " ").replace("\n", " "))


def _csv(value):
    value = _text(value)
    if value.lstrip().startswith(("=", "+", "-", "@")) or value.startswith(("\t", "\r", "\n")):
        return "'" + value
    return value


def _pdf(rows, fields, font_path):
    from reportlab.pdfgen import canvas
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.lib.pagesizes import A4
    from uuid import uuid4

    font = "Helvetica"
    lines = [("Catalog export", 16)]
    for row in rows:
        lines.extend((f"{key}: {_text(row[key])}", 10) for key in fields)
        lines.append(("", 10))
    if font_path:
        from reportlab.pdfbase.ttfonts import TTFError
        font = "Export" + uuid4().hex
        try:
            custom = TTFont(font, str(font_path))
        except (TTFError, OSError, ValueError) as exc:
            raise ValueError("Cannot load selected font") from exc
        if any(ord(c) not in custom.face.charToGlyph for line, _ in lines
               for c in line if c not in "\r\n\t"):
            raise ValueError("Selected font lacks required characters")
        pdfmetrics.registerFont(custom)
    elif any(not c.isascii() for line, _ in lines for c in line):
        raise ValueError("Unicode PDF requires a local TrueType font with appropriate glyphs")
    out = io.BytesIO()
    doc = canvas.Canvas(out, pagesize=A4, invariant=1)
    doc.setTitle("Catalog export")
    width, height = A4
    page = 1
    def footer():
        doc.setFont("Helvetica", 9)
        doc.drawRightString(width - 48, 25, f"Page {page}")
    y = height - 48
    for line, size in lines:
        line = line.replace("\r", " ").replace("\t", " ")
        for paragraph in line.split("\n"):
            chunks = [""]
            for c in paragraph:
                if pdfmetrics.stringWidth(chunks[-1] + c, font, size) > width - 96:
                    chunks.append(c)
                else:
                    chunks[-1] += c
            for chunk in chunks:
                if y < 48:
                    footer()
                    doc.showPage()
                    page += 1
                    y = height - 48
                doc.setFont(font, size)
                doc.drawString(48, y, chunk)
                y -= size + 5
    footer()
    doc.save()
    return out.getvalue()


def render(rows, fmt, *, template="detailed", font_path=None):
    """Return bytes only; never persist, perform network I/O or render raw HTML."""
    if fmt not in FORMATS or template not in TEMPLATES or not 1 <= len(rows) <= MAX_RECORDS:
        raise ValueError("Invalid export options")
    fields = TEMPLATES[template]
    rows = [{key: row[key] for key in fields} for row in rows]
    if fmt == "json":
        return (json.dumps({"schema_version": 1, "records": rows}, ensure_ascii=False, indent=2) + "\n").encode()
    if fmt == "csv":
        out = io.StringIO(newline="")
        writer = csv.writer(out)
        writer.writerow(fields)
        writer.writerows([_csv(row[key]) for key in fields] for row in rows)
        return out.getvalue().encode("utf-8-sig")
    if fmt == "md":
        lines = ["# Catalog export", ""]
        for row in rows:
            lines.extend(["## " + _md(row["title"]), ""])
            lines.extend(f"- {key}: {_md(row[key])}" for key in fields if key != "title")
            lines.append("")
        return ("\n".join(lines) + "\n").encode()
    return _pdf(rows, fields, font_path)


def write_new(path, data, fmt):
    """Publish an explicitly requested new file, never replace an existing note."""
    path = Path(path)
    if fmt not in FORMATS or path.suffix.lower() != "." + fmt or not path.parent.is_dir():
        raise ValueError("Destination must have matching extension and an existing directory")
    # A same-directory temporary file is private and complete before publishing.
    fd, name = tempfile.mkstemp(prefix=".javconnect-", dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
        # Atomic no-clobber publication; existing files and symlinks fail.
        os.link(name, path)
    finally:
        os.unlink(name)
