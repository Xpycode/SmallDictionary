#!/usr/bin/env python3
"""Synonym-source trial: OpenThesaurus (de) + Open English WordNet 2024 (en).

Trial tooling (docs/trials/synonyms-origins-trial.md). Reads sources from
04_Exports/DataTrial/src, prints a per-sample-word report, and builds filtered SQLite files
(restricted to headwords in the bundled dictionary) to measure offline size.
"""
import gzip
import json
import os
import re
import sqlite3
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
W = os.path.join(ROOT, "04_Exports", "DataTrial")
SRC = os.path.join(W, "src")
BUNDLE = os.path.join(ROOT, "01_Project", "SmallDictionary", "Resources", "Dictionary.sqlite3")
sys.path.insert(0, os.path.dirname(__file__))
from sample import EN_SAMPLE, DE_SAMPLE  # noqa: E402

QUAL = re.compile(r"\s*\([^)]*\)")


def bundle_headwords(lang: str) -> set[str]:
    db = sqlite3.connect(f"file:{BUNDLE}?mode=ro", uri=True)
    rows = db.execute("SELECT DISTINCT written_rep FROM lookup WHERE lang=?", (lang,)).fetchall()
    db.close()
    return {r[0] for r in rows}


def load_openthesaurus():
    """Each non-comment line is one meaning group (synset); terms may carry (qualifiers)."""
    index = defaultdict(list)
    synsets = []
    with open(os.path.join(SRC, "ot", "openthesaurus.txt"), encoding="utf-8") as f:
        for line in f:
            if line.startswith("#") or not line.strip():
                continue
            terms = [t.strip() for t in line.rstrip("\n").split(";") if t.strip()]
            sid = len(synsets)
            synsets.append(terms)
            for t in terms:
                index[QUAL.sub("", t).strip()].append(sid)
    return synsets, index


def load_wordnet():
    entries = defaultdict(list)   # lemma or irregular form -> [(lemma, pos, synset, sense_id)]
    sense_ant = defaultdict(list)  # sense_id -> antonym sense ids
    sense_lemma = {}
    synset_def = {}
    synset_members = defaultdict(list)
    with gzip.open(os.path.join(SRC, "english-wordnet-2024.xml.gz")) as f:
        for _, el in ET.iterparse(f, events=("end",)):
            if el.tag == "LexicalEntry":
                lemma_el = el.find("Lemma")
                lemma, pos = lemma_el.get("writtenForm"), lemma_el.get("partOfSpeech")
                forms = [x.get("writtenForm") for x in el.findall("Form")]
                for s in el.findall("Sense"):
                    sid, syn = s.get("id"), s.get("synset")
                    sense_lemma[sid] = lemma
                    synset_members[syn].append(lemma)
                    for key in [lemma, *forms]:
                        entries[key].append((lemma, pos, syn, sid, key != lemma))
                    for r in s.findall("SenseRelation"):
                        if r.get("relType") == "antonym":
                            sense_ant[sid].append(r.get("target"))
                el.clear()
            elif el.tag == "Synset":
                d = el.find("Definition")
                synset_def[el.get("id")] = d.text if d is not None else ""
                el.clear()
    return entries, sense_ant, sense_lemma, synset_def, synset_members


def report_de(synsets, index):
    print("\n## German — OpenThesaurus\n")
    for w, note in DE_SAMPLE:
        ids = index.get(w, [])
        print(f"- **{w}** ({note}): {len(ids)} meaning group(s)")
        for sid in ids[:4]:
            others = [t for t in synsets[sid] if QUAL.sub("", t).strip() != w]
            print(f"    - {'; '.join(others[:8])}{' …' if len(others) > 8 else ''}")


def report_en(wn):
    entries, sense_ant, sense_lemma, synset_def, members = wn
    print("\n## English — Open English WordNet 2024\n")
    for w, note in EN_SAMPLE:
        hits = entries.get(w, [])
        via = sorted({h[0] for h in hits if h[4]})
        print(f"- **{w}** ({note}): {len(hits)} sense(s)" + (f", via irregular form of {via}" if via else ""))
        shown = 0
        for lemma, pos, syn, sid, _ in hits:
            others = [m for m in members[syn] if m != lemma]
            ants = [sense_lemma.get(a, a) for a in sense_ant.get(sid, [])]
            if not others and not ants:
                continue
            if shown < 4:
                print(f"    - [{pos}] {synset_def.get(syn, '')[:70]} → {', '.join(others[:6]) or '—'}"
                      + (f"  ≠ {', '.join(ants)}" if ants else ""))
            shown += 1
        with_syn = sum(1 for h in hits if len(members[h[2]]) > 1)
        if hits:
            print(f"    - senses with ≥1 synonym: {with_syn}/{len(hits)}")


def measure(synsets, index, wn):
    de_words, en_words = bundle_headwords("de"), bundle_headwords("en")
    path = os.path.join(W, "synonyms-filtered.sqlite3")
    if os.path.exists(path):
        os.remove(path)
    db = sqlite3.connect(path)
    db.execute("CREATE TABLE syn_group (lang TEXT, word TEXT, grp INTEGER, pos TEXT, gloss TEXT, members TEXT, antonyms TEXT)")
    rows, de_hit = [], 0
    for w in de_words:
        ids = index.get(w)
        if not ids:
            continue
        de_hit += 1
        for sid in ids:
            others = [t for t in synsets[sid] if QUAL.sub("", t).strip() != w]
            if others:
                rows.append(("de", w, sid, None, None, json.dumps(others, ensure_ascii=False), None))
    entries, sense_ant, sense_lemma, synset_def, members = wn
    en_hit = 0
    for w in en_words:
        hits = [h for h in entries.get(w, []) if not h[4]]
        if not hits:
            continue
        en_hit += 1
        for lemma, pos, syn, sid, _ in hits:
            others = [m for m in members[syn] if m != lemma]
            ants = [sense_lemma.get(a, a) for a in sense_ant.get(sid, [])]
            if others or ants:
                rows.append(("en", w, None, pos, synset_def.get(syn), json.dumps(others), json.dumps(ants) if ants else None))
    db.executemany("INSERT INTO syn_group VALUES (?,?,?,?,?,?,?)", rows)
    db.execute("CREATE INDEX idx_syn ON syn_group(word, lang)")
    db.commit()
    db.execute("VACUUM")
    db.close()
    print("\n## Filtered size (bundle headwords only)\n")
    print(f"- German bundle headwords with OpenThesaurus entry: {de_hit:,}/{len(de_words):,}")
    print(f"- English bundle headwords with WordNet entry: {en_hit:,}/{len(en_words):,}")
    print(f"- Rows: {len(rows):,}; SQLite with glosses + index: {os.path.getsize(path)/1e6:.1f} MB")


def main():
    synsets, index = load_openthesaurus()
    print(f"OpenThesaurus: {len(synsets):,} meaning groups, {len(index):,} distinct terms")
    wn = load_wordnet()
    print(f"WordNet: {len(wn[0]):,} lemma/form keys, {len(wn[3]):,} synsets")
    report_de(synsets, index)
    report_en(wn)
    measure(synsets, index, wn)


if __name__ == "__main__":
    main()
