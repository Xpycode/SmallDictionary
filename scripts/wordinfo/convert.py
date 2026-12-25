"""Convert verified local snapshots into the WI-1 lookup schema."""
from collections import Counter, defaultdict
from contextlib import closing
import gzip
import io
import json
from pathlib import Path
import re
import sqlite3
import tempfile
import unicodedata
import xml.etree.ElementTree as ET
import zipfile

from .audit_grammar import labels


def nfc(text):
    return unicodedata.normalize("NFC", text)


def reader(path):
    return closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True))


def dictionary(path):
    ranks = {"de": {}, "en": {}}
    with reader(path) as db:
        for lang, word, rank in db.execute("SELECT lang,written_rep,rel_importance FROM lookup"):
            word = nfc(word)
            ranks[lang][word] = max(ranks[lang].get(word, float("-inf")), rank or 0)
    return ranks


def clean(text, lang, word):
    # Remove only complete tree blocks. Never guess where the prose starts.
    if "Etymology tree" in text:
        marker = ("English " if lang == "en" else "German ") + word
        lines = text.splitlines()
        while "Etymology tree" in lines:
            start = lines.index("Etymology tree")
            # Some exports join the page title directly to “From” or “Inherited”.
            end = next((i for i in range(start + 1, len(lines))
                        if lines[i] == marker or lines[i].startswith(
                            (marker + " ", marker + "From ", marker + "Inherited "))), None)
            if end is None:
                break
            tail = lines[end][len(marker):].strip()
            lines[start:end + 1] = [tail] if tail else []
        text = "\n".join(lines)
    text = re.sub(r"\[Term\?\][ \t]*", "", text)
    text = re.sub(r" +([,.;])", r"\1", text)
    return re.sub(r"\bCognates\s+(?=Cognate with\b)", "", text).strip()


def wiktionary(path, ranks, forms):
    histories = defaultdict(dict)
    with reader(path) as db:
        rows = db.execute("SELECT lang,word,etym_num,etym_text,form_of,pos FROM entry ORDER BY rowid")
        for lang, title, number, text, lemmas, pos in rows:
            word = nfc(title)
            if word not in ranks[lang]:
                continue
            key = (lang, word)
            if lemmas:
                for lemma in json.loads(lemmas):
                    forms[key][nfc(lemma)].add(pos)
            if text:
                prose = clean(text, lang, word)
                if prose:
                    histories[key][number or 1, prose] = title
    return histories


def add_group(groups, word, gloss, terms):
    if len(groups[word]) >= 6:
        return
    # Two groups can differ only in a hidden qualifier on the query word.
    visible = tuple(t for t in terms if t[0] != word)
    for label, members in groups[word]:
        if gloss == label and visible == tuple(t for t in members if t[0] != word):
            return
    if visible:
        groups[word].append((gloss, terms))


def german(path, words):
    groups = defaultdict(list)
    with zipfile.ZipFile(path) as archive, archive.open("openthesaurus.txt") as raw:
        for line in io.TextIOWrapper(raw, encoding="utf-8-sig"):
            if line.startswith("#"):
                continue
            labels = defaultdict(dict)
            for token in nfc(line).strip().split(";"):
                # Match trial keys, including optional prefixes (“(das) Haus”).
                # Keep the annotations beside the selectable bare term.
                tags = re.findall(r"\(([^)]*)\)", token)
                word = " ".join(re.sub(r"\([^)]*\)", "", token).split())
                if word:
                    labels[word].update(dict.fromkeys(tags))
            if len(labels) > 1:
                terms = tuple((w, ", ".join(tags) or None, "synonym") for w, tags in labels.items())
                for word in labels:
                    if word in words:
                        add_group(groups, word, None, terms)
    return groups


def synonym_heading(definition):
    gloss = " ".join(definition.split())
    if len(gloss) <= 120:
        return gloss or None
    # Include the space at index 119 when the preceding word fits exactly.
    prefix = gloss[:120].rpartition(" ")[0]
    return prefix + "…" if prefix else None


def english(path, words, forms):
    senses = defaultdict(list)
    members = defaultdict(list)
    lemmas, definitions, similar = {}, {}, {}
    with gzip.open(path) as stream:
        for _, node in ET.iterparse(stream):
            if node.tag == "LexicalEntry":
                lemma = node.find("Lemma")
                word = nfc(lemma.attrib["writtenForm"])
                pos = lemma.attrib["partOfSpeech"]
                spellings = {nfc(form.attrib["writtenForm"]) for form in node.findall("Form")}
                for sense in node.findall("Sense"):
                    synset = sense.attrib["synset"]
                    lemmas[sense.attrib["id"]] = word
                    members[synset].append(word)
                    if word in words:
                        ants = [r.attrib["target"] for r in sense.findall("SenseRelation")
                                if r.attrib["relType"] == "antonym"]
                        senses[word].append((synset, pos, ants, spellings))
                if word in words:
                    for key in spellings:
                        if key in words and key != word:
                            forms["en", key].setdefault(word, set())
                node.clear()
            elif node.tag == "Synset":
                key = node.attrib["id"]
                definitions[key] = synonym_heading(node.findtext("Definition", ""))
                similar[key] = [r.attrib["target"] for r in node.findall("SynsetRelation")
                                if r.attrib["relType"] == "similar"]
                node.clear()

    def collect(groups, word, entries, lemma=None):
        for synset, pos, ants, _ in entries:
            relations = dict.fromkeys(members[synset], "synonym")
            if pos in ("a", "s"):
                for target in similar[synset]:
                    for term in members[target]:
                        relations.setdefault(term, "similar")
            for target in ants:
                relations[lemmas[target]] = "opposite"
            if lemma:
                relations.pop(lemma, None)
            # Keep the whole synset for sharing. word_terms filters the headword,
            # and distinct antonyms still produce distinct records.
            if any(w != word for w in relations):
                terms = tuple((w, None, relation) for w, relation in relations.items())
                add_group(groups, word, definitions[synset], terms)
            if len(groups[word]) == 6:
                break

    groups, aliases = defaultdict(list), defaultdict(list)
    for word, entries in senses.items():
        collect(groups, word, entries)
    # Filter before capping. Otherwise six noun senses can hide every verb
    # sense of e.g. run, even for an explicitly listed past-tense form.
    parts = {"n": "noun", "v": "verb", "a": "adj", "s": "adj", "r": "adv"}
    for (lang, word), candidates in forms.items():
        if lang != "en" or groups.get(word):
            continue
        lemma = fallback(candidates, words, word)
        if not lemma:
            continue
        entries = senses.get(lemma, ())
        matches = [entry for entry in entries if word in entry[3]]
        tags = candidates[lemma] - {None}
        if not matches and tags:
            matches = [entry for entry in entries if parts.get(entry[1]) in tags]
        elif not matches:
            matches = entries
        collect(aliases, word, matches, lemma)
    return groups, aliases


def fallback(candidates, ranks, word):
    # Choose once, before looking up either mode. A missing mode on the best
    # lemma must never pull in an unrelated runner-up.
    ranked = sorted((ranks[w], w) for w in candidates if w in ranks and w != word)
    if ranked and (len(ranked) == 1 or ranked[-1][0] > ranked[-2][0]):
        return ranked[-1][1]
    return None


def grammar(path, ranks):
    """Intersect the audited fields over every raw record, including origin-free ones."""
    result = {}
    with gzip.open(path, "rb") as stream:
        for line in stream:
            row = json.loads(line)
            if row.get("redirect") or row["lang_code"] not in ranks:
                continue
            lang, title = row["lang_code"], row["word"]
            word = nfc(title)
            if word not in ranks[lang]:
                continue
            key = lang, word
            pos, article = labels([row])
            original = title if title != word else None
            if key in result:
                previous_pos, previous_article, previous_title = result[key]
                # A conflict never recovers on a later agreeing row. Suppress
                # labels if we cannot credit the spelling with a single title.
                if previous_pos != pos or previous_title != original:
                    pos = article = None
                elif previous_article != article:
                    article = None
            result[key] = pos, article, original if pos else None
    return result


def populate(db, inputs, ranks):
    fields = grammar(inputs["kaikki_raw"], ranks)
    forms = defaultdict(lambda: defaultdict(set))
    histories = wiktionary(inputs["kaikki"], ranks, forms)
    direct, english_aliases = english(inputs["oewn"], ranks["en"], forms)
    groups = {"de": german(inputs["ot"], ranks["de"]), "en": direct}
    # A shared group needs all headwords. For unshared groups omit the
    # queried word on disk as well as in the word_terms view.
    referrals = Counter(group for language in groups.values()
                        for lists in language.values() for group in lists)
    meanings = {}
    counts = {}
    for lang, words in ranks.items():
        stats = counts[lang] = dict(keys=len(words), synonyms=0, origins=0,
                                    synonym_aliases=0, origin_aliases=0, misses=0, pos=0, article=0)
        for word in sorted(words):
            key = (lang, word)
            lemma = fallback(forms.get(key, ()), words, word)
            origins = histories.get(key)
            if not origins and lemma:
                origins = histories.get((lang, lemma))
                stats["origin_aliases"] += bool(origins)
            lists = groups[lang].get(word)
            if not lists and lemma:
                if lang == "en":
                    lists = english_aliases.get(word)
                else:
                    lists = []
                    for gloss, terms in groups[lang].get(lemma, ()):
                        others = tuple(t for t in terms if t[0] not in (lemma, word))
                        if others and (gloss, others) not in lists:
                            lists.append((gloss, others))
                stats["synonym_aliases"] += bool(lists)
            part, article, title = fields.get(key, (None, None, None))
            stats["pos"] += bool(part)
            stats["article"] += bool(article)
            if not lists and not origins:
                stats["misses"] += 1
                if not part and not article:
                    continue
            stats["synonyms"] += bool(lists)
            stats["origins"] += bool(origins)
            eid = db.execute("INSERT INTO entry(lang,headword,pos,article,grammar_title) VALUES (?,?,?,?,?)",
                             (*key, part, article, title)).lastrowid
            for pos, group in enumerate(lists or (), 1):
                gloss, terms = group
                if referrals[group] == 1:
                    terms = tuple(t for t in terms if t[0] != word)
                    group = (gloss, terms)
                if group not in meanings:
                    mid = db.execute("INSERT INTO meaning(gloss) VALUES (?)", (gloss,)).lastrowid
                    meanings[group] = mid
                    db.executemany("INSERT INTO term VALUES (?,?,?,?,?)",
                                   ((mid, i, *t) for i, t in enumerate(terms, 1)))
                db.execute("INSERT INTO entry_group VALUES (?,?,?)", (eid, pos, meanings[group]))
            last = 0
            for number, prose in sorted(origins or (), key=lambda item: item[0]):
                last = max(last + 1, number)
                db.execute("INSERT INTO origin VALUES (?,?,?,?)",
                           (eid, last, prose, origins[number, prose]))
    return counts


def build(inputs, destination, *, check_coverage=True, verbose=False):
    ranks = dictionary(inputs["dictionary"])
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        stage = Path(tmp) / "wordinfo.db"
        with closing(sqlite3.connect(stage)) as db:
            db.execute("PRAGMA page_size=16384")
            db.executescript(Path(__file__).with_name("schema.sql").read_text(encoding="utf-8"))
            db.executemany("INSERT INTO metadata VALUES (?,?)", sorted(inputs["metadata"].items()))
            counts = populate(db, inputs, ranks)
            db.commit()
            db.execute("VACUUM")
            if (db.execute("PRAGMA user_version").fetchone() != (2,) or
                    db.execute("PRAGMA integrity_check").fetchall() != [("ok",)] or
                    db.execute("PRAGMA foreign_key_check").fetchone()):
                raise ValueError("Invalid WordInfo database")
            if check_coverage:
                from .verify import verify
                verify(db, ranks, counts, verbose)
        stage.replace(destination)
