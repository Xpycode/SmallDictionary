#!/usr/bin/env python3
"""Origins (etymology) trial over the filtered Kaikki SQLite files from fetch_origins.sh.

Trial tooling (docs/trials/synonyms-origins-trial.md). Prints a per-sample-word report and
measures a filtered offline etymology database restricted to bundled-dictionary headwords.
"""
import json
import os
import re
import sqlite3
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
W = os.path.join(ROOT, "04_Exports", "DataTrial")
BUNDLE = os.path.join(ROOT, "01_Project", "SmallDictionary", "Resources", "Dictionary.sqlite3")
sys.path.insert(0, os.path.dirname(__file__))
from sample import EN_SAMPLE, DE_SAMPLE  # noqa: E402

SOURCES = {"enwikt-en": "en", "enwikt-de": "de", "dewikt-de": "de"}
UNCERTAIN = re.compile(r"uncertain|unknown|unclear|disputed|obscure|possibly|perhaps|probably|"
                       r"unsicher|ungeklärt|unklar|nicht geklärt|vermutlich|wahrscheinlich|"
                       r"vielleicht|umstritten", re.I)
JUNK = re.compile(r"\{\{|\}\}|\[\[|\]\]|<[a-z/]|\^\(→")


def con():
    db = sqlite3.connect(":memory:")
    for name in SOURCES:
        db.execute(f"ATTACH '{os.path.join(W, f'kaikki-{name}.sqlite3')}' AS '{name}'")
    db.execute(f"ATTACH 'file:{BUNDLE}?mode=ro' AS b")
    return db


def etymologies(db, src, word):
    rows = db.execute(
        f'SELECT DISTINCT etym_num, etym_text FROM "{src}".entry WHERE word=? AND etym_text IS NOT NULL '
        "ORDER BY etym_num", (word,)).fetchall()
    return rows


def lemma_of(db, src, word):
    rows = db.execute(f'SELECT form_of FROM "{src}".entry WHERE word=? AND form_of IS NOT NULL', (word,))
    return sorted({l for (fo,) in rows for l in json.loads(fo)})


def report(db, src, sample, label):
    print(f"\n## {label}\n")
    hits = 0
    for word, note in sample:
        ets = etymologies(db, src, word)
        via = []
        if not ets:
            via = lemma_of(db, src, word)
            for l in via:
                ets += etymologies(db, src, l)
        hits += bool(ets)
        flags = []
        if any(UNCERTAIN.search(t) for _, t in ets):
            flags.append("uncertainty stated")
        if any(JUNK.search(t) for _, t in ets):
            flags.append("markup remnants")
        print(f"- **{word}** ({note}): {len(ets)} origin(s)" + (f" via lemma {via}" if via else "")
              + (f" — {', '.join(flags)}" if flags else ""))
        for num, text in ets[:3]:
            t = text.replace("\n", " ")
            print(f"    - [{num or 1}] {t[:260]}{' …' if len(t) > 260 else ''}")
    print(f"\nCoverage on sample: {hits}/{len(sample)}")


def measure(db):
    print("\n## Filtered size (bundle headwords only, distinct origin texts)\n")
    out = os.path.join(W, "origins-filtered.sqlite3")
    if os.path.exists(out):
        os.remove(out)
    db.execute(f"ATTACH '{out}' AS o")
    db.execute("CREATE TABLE o.origin (source TEXT, word TEXT, num INTEGER, text TEXT)")
    for src, lang in SOURCES.items():
        db.execute(
            f'INSERT INTO o.origin SELECT DISTINCT ?, e.word, e.etym_num, e.etym_text FROM "{src}".entry e '
            "WHERE e.etym_text IS NOT NULL AND e.word IN (SELECT written_rep FROM b.lookup WHERE lang=?)",
            (src, lang))
        n_words, n_rows, chars = db.execute(
            "SELECT count(DISTINCT word), count(*), sum(length(text)) FROM o.origin WHERE source=?",
            (src,)).fetchone()
        total = db.execute(f"SELECT count(DISTINCT written_rep) FROM b.lookup WHERE lang=?", (lang,)).fetchone()[0]
        print(f"- {src}: {n_words:,}/{total:,} bundle headwords have an origin; {n_rows:,} texts, {chars/1e6:.1f} M chars")
    db.execute("CREATE INDEX o.i ON origin(word, source)")
    db.commit()
    db.execute("DETACH o")
    s = sqlite3.connect(out)
    s.execute("VACUUM")
    s.close()
    print(f"- All three sources in one SQLite with index: {os.path.getsize(out)/1e6:.1f} MB")


def main():
    db = con()
    report(db, "enwikt-en", EN_SAMPLE, "English words — English Wiktionary")
    report(db, "enwikt-de", DE_SAMPLE, "German words — English Wiktionary (explained in English)")
    report(db, "dewikt-de", DE_SAMPLE, "German words — German Wiktionary (explained in German)")
    measure(db)


if __name__ == "__main__":
    main()
