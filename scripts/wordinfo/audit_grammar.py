"""Offline grammar feasibility probe. No cache writes or candidate generation."""
import argparse
from contextlib import closing
import gzip
import json
import sqlite3
import unicodedata

from . import sources

KEYS = (("de", "übersetzen"), ("de", "Übersetzen"), ("de", "Haus"),
        ("de", "Band"), ("de", "Bank"), ("en", "bank"), ("de", "Eltern"),
        ("de", "zzAuditUnknown"), ("en", "beautiful"), ("de", "Fernweh"))
ARTICLES = {"masculine": "der", "feminine": "die", "neuter": "das"}


def sample(path, digest, limit):
    if not 1 <= limit <= 50:
        raise ValueError("limit must be between 1 and 50")
    sources.verify(path, digest)
    result = {key: [] for key in KEYS[:limit]}
    # Read through EOF even after a hit. Never accept a truncated sense inventory.
    count = 0
    with gzip.open(path, "rb") as stream:
        for line in stream:
            row = json.loads(line)
            if row.get("redirect") or row["lang_code"] not in ("de", "en"):
                continue
            key = row["lang_code"], unicodedata.normalize("NFC", row["word"])
            if key in result:
                count += 1
                if count > limit:
                    raise ValueError("Incomplete sample at record limit, grammar unknown")
                result[key].append(row)
    return result


def labels(rows):
    if not rows or any(not row.get("senses") for row in rows):
        return None, None
    parts = {row.get("pos") for row in rows}
    if len(parts) != 1 or not parts <= {"noun", "verb", "adj", "adv"}:
        return None, None
    pos = parts.pop()
    genders = set()
    for row in rows:
        if pos != "noun" or row["lang_code"] != "de":
            return pos, None
        singular = False
        for form in row.get("forms", []):
            tags = set(form.get("tags", []))
            if form.get("form") != row["word"] or not {"nominative", "singular"} <= tags:
                continue
            if tags & {"plural", "plural-only", "form-of"}:
                return pos, None
            singular = True
            genders.update(tags.intersection(ARTICLES))
        if not singular:
            return pos, None
        for sense in row["senses"]:
            tags = set(sense.get("tags", []))
            gender = tags.intersection(ARTICLES)
            if len(gender) != 1 or sense.get("form_of") or tags & {"plural", "plural-only", "form-of"}:
                return pos, None
            genders.update(gender)
    return pos, ARTICLES[genders.pop()] if len(genders) == 1 else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--limit", type=int, default=50)
    args = parser.parse_args()
    item = json.loads(sources.MANIFEST.read_text(encoding="utf-8"))["kaikki"]
    groups = sample(sources.ROOT / item["path"], item["sha256"], args.limit)
    print(item["version"], item["sha256"])
    with closing(sqlite3.connect(":memory:")) as db:
        db.execute("""CREATE TABLE grammar(lang TEXT, word TEXT, pos TEXT, article TEXT,
                     PRIMARY KEY(lang, word)) WITHOUT ROWID""")
        for (lang, word), rows in groups.items():
            pos, article = labels(rows)
            print(lang, word, len(rows), pos, article)
            for row in rows:
                print(" ", row.get("pos"), len(row.get("senses", [])),
                      sorted({tuple(s.get("tags", [])) for s in row.get("senses", [])}),
                      [f.get("form") for f in row.get("forms", []) if "nominative" in f.get("tags", [])])
            if pos or article:
                db.execute("INSERT INTO grammar VALUES (?,?,?,?)", (lang, word, pos, article))
        for field in ("pos", "article"):
            summary = db.execute(f"SELECT count({field}), sum(length(cast({field} AS blob))) FROM grammar")
            print(field, summary.fetchone(), "(count, label bytes)")
        print("prototype bytes", db.execute("PRAGMA page_size").fetchone()[0] *
              db.execute("PRAGMA page_count").fetchone()[0])


if __name__ == "__main__":
    main()
