"""Pin and reduce the development-only sources. Only --fetch accesses the network."""
import argparse
from contextlib import closing
import gzip
import hashlib
import json
from pathlib import Path
import shutil
import sqlite3
import tempfile
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / "04_Exports/WordInfo"
MANIFEST = Path(__file__).with_suffix(".json")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify(path, expected):
    actual = digest(path)
    if actual != expected:
        raise ValueError(f"{path.name}: SHA-256 {actual} differs from pinned {expected}")


def entries(stream):
    for line in stream:
        data = json.loads(line)
        if data.get("redirect"):
            continue
        lang = data["lang_code"]
        if lang not in ("de", "en"):
            continue
        text = data.get("etymology_text") or "\n".join(data.get("etymology_texts") or [])
        forms = sorted({item["word"] for sense in data.get("senses") or []
                        for item in sense.get("form_of") or [] if item.get("word")})
        if text or forms:
            yield (lang, data["word"], data.get("pos"), data.get("etymology_number"),
                   text or None, json.dumps(forms, ensure_ascii=False) if forms else None)


def extract(stream, path):
    with closing(sqlite3.connect(path)) as db:
        db.execute("""CREATE TABLE entry (
            lang TEXT NOT NULL, word TEXT NOT NULL, pos TEXT,
            etym_num INTEGER, etym_text TEXT, form_of TEXT)""")
        db.executemany("INSERT INTO entry VALUES (?,?,?,?,?,?)", entries(stream))
        counts = dict(db.execute("SELECT lang, count(*) FROM entry GROUP BY lang"))
        if set(counts) != {"de", "en"} or db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise ValueError("Invalid or incomplete Kaikki data")
        db.commit()
        print("Kaikki entries", counts)


def prepare(raw, output, expected, filtered_hash=None):
    verify(raw, expected)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp) / output.name
        with gzip.open(raw, "rb") as stream:
            extract(stream, stage)
        if filtered_hash:
            verify(stage, filtered_hash)
        stage.replace(output)


def verified_sources(manifest):
    """Only local, pinned inputs. File paths and notices come from the reviewed manifest."""
    spec = json.loads(Path(manifest).read_text(encoding="utf-8"))
    metadata = {}
    paths = {}
    for key in ("dictionary", "ot", "oewn", "kaikki"):
        item = spec[key]
        path = ROOT / item["path"]
        verify(path, item["sha256"])
        paths[key] = path
        for field in ("version", "url", "notice", "sha256"):
            metadata[f"{key}_{field}"] = item[field]
    filtered = ROOT / spec["kaikki"]["filtered_path"]
    metadata["kaikki_filtered_sha256"] = spec["kaikki"]["filtered_sha256"]
    verify(filtered, metadata["kaikki_filtered_sha256"])
    return dict(paths, kaikki_raw=paths["kaikki"], kaikki=filtered, metadata=metadata)


def fetch(item):
    path = ROOT / item["path"]
    if path.exists() and digest(path) == item["sha256"]:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        stage = Path(tmp) / path.name
        with urlopen(item["url"], timeout=120) as response, stage.open("wb") as file:
            shutil.copyfileobj(response, file, length=1024 * 1024)
        verify(stage, item["sha256"])
        stage.replace(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fetch", action="store_true", help="download missing pinned snapshots")
    args = parser.parse_args()
    spec = json.loads(MANIFEST.read_text(encoding="utf-8"))
    CACHE.mkdir(parents=True, exist_ok=True)
    if args.fetch:
        for key in ("ot", "oewn", "kaikki"):
            fetch(spec[key])
    data = spec["kaikki"]
    prepare(ROOT / data["path"], ROOT / data["filtered_path"], data["sha256"], data["filtered_sha256"])
    verified_sources(MANIFEST)
