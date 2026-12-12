#!/usr/bin/env python3
"""Stream-filter a Kaikki/Wiktextract JSONL (on stdin) into a small trial SQLite.

Trial tooling only (docs/trials/synonyms-origins-trial.md). Development-time; the app never
downloads anything. Raw JSONL is never stored: pipe `curl ... | gunzip |` into this script.

Usage: filter_kaikki.py OUT.sqlite3 EDITION LANG_CODE
  EDITION   label stored per row, e.g. en-wikt or de-wikt
  LANG_CODE keep only entries of this word language (en or de)
"""
import json
import sqlite3
import sys


def main() -> None:
    out, edition, lang = sys.argv[1], sys.argv[2], sys.argv[3]
    db = sqlite3.connect(out)
    db.execute(
        """CREATE TABLE IF NOT EXISTS entry (
            edition TEXT NOT NULL, lang TEXT NOT NULL, word TEXT NOT NULL, pos TEXT,
            etym_num INTEGER, etym_text TEXT, glosses TEXT, synonyms TEXT, antonyms TEXT,
            form_of TEXT)"""
    )
    seen = kept = bad = 0
    batch = []
    for line in sys.stdin:
        seen += 1
        try:
            e = json.loads(line)
        except json.JSONDecodeError as err:
            bad += 1
            print(f"skip malformed line {seen}: {err}", file=sys.stderr)
            continue
        if e.get("lang_code") != lang:
            continue
        et = e.get("etymology_text")
        if et is None and e.get("etymology_texts"):
            et = "\n".join(e["etymology_texts"])
        senses = e.get("senses") or []
        glosses = [g for s in senses[:3] for g in (s.get("glosses") or [])[:1]]
        syn = [s.get("word") for s in e.get("synonyms") or [] if s.get("word")]
        ant = [s.get("word") for s in e.get("antonyms") or [] if s.get("word")]
        for s in senses:
            syn += [x.get("word") for x in s.get("synonyms") or [] if x.get("word")]
            ant += [x.get("word") for x in s.get("antonyms") or [] if x.get("word")]
        form_of = [f.get("word") for s in senses for f in (s.get("form_of") or []) if f.get("word")]
        if not (et or syn or ant or form_of):
            continue
        batch.append((
            edition, lang, e.get("word"), e.get("pos"), e.get("etymology_number"), et,
            " | ".join(glosses) or None,
            json.dumps(syn, ensure_ascii=False) if syn else None,
            json.dumps(ant, ensure_ascii=False) if ant else None,
            json.dumps(sorted(set(form_of)), ensure_ascii=False) if form_of else None,
        ))
        kept += 1
        if len(batch) >= 5000:
            db.executemany("INSERT INTO entry VALUES (?,?,?,?,?,?,?,?,?,?)", batch)
            db.commit()
            batch.clear()
    if batch:
        db.executemany("INSERT INTO entry VALUES (?,?,?,?,?,?,?,?,?,?)", batch)
    db.commit()
    db.close()
    print(f"{edition}/{lang}: lines={seen} kept={kept} malformed={bad}", file=sys.stderr)


if __name__ == "__main__":
    main()
