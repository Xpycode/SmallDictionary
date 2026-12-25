"""Compare the approved 40 words with the 2026-12-11 trial, before promotion."""
from trial.sample import DE_SAMPLE, EN_SAMPLE

# Trial synonym-bearing senses (before cap, similarities or opposites), origins.
BASELINE = {
    "en": (EN_SAMPLE, [6, 36, 27, 31, 7, 5, 4, 0, 3, 26, 3, 28, 1, 1, 0, 0, 7, 3, 1, 0],
           [4, 1, 5, 5, 2, 3, 1, 1, 1, 3, 1, 4, 1, 1, 1, 1, 2, 2, 1, 0]),
    "de": (DE_SAMPLE, [2, 3, 3, 2, 5, 13, 2, 0, 0, 6, 0, 1, 1, 0, 1, 1, 2, 2, 2, 1],
           [2, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 1]),
}


def verify(db, ranks, counts, verbose):
    issues = []
    if db.execute("""SELECT 1 FROM origin WHERE instr(text,'Etymology tree')
                     OR instr(text,'[Term?]') LIMIT 1""").fetchone():
        issues.append("Uncleaned origin text")
    if verbose:
        print("Stored terms", dict(db.execute("SELECT relation,count(*) FROM term GROUP BY relation")))
        print("Glosses", db.execute("SELECT count(gloss) FROM meaning").fetchone()[0])
    for lang, (sample, synonyms, origins) in BASELINE.items():
        stats = counts[lang]
        actual = db.execute("SELECT count(pos),count(article) FROM entry WHERE lang=?", (lang,)).fetchone()
        if actual != (stats["pos"], stats["article"]) or not actual[0] or bool(actual[1]) != (lang == "de"):
            issues.append(f"{lang} invalid grammar coverage: {actual}")
        # Count through the views the app reads, so empty/self-only groups
        # and missing links can't satisfy the importer's own coverage checks.
        for mode, view in (("synonyms", "word_terms"), ("origins", "word_origins")):
            total = db.execute(f"SELECT count(DISTINCT headword) FROM {view} WHERE lang=?", (lang,))
            if total.fetchone()[0] != stats[mode]:
                issues.append(f"{lang} {mode}: stored coverage differs from importer")
        if verbose:
            print(lang, stats)
            print("word: trial synonym senses/origins -> usable groups/origins")
        # Count direct data separately so aliases can't conceal a source regression.
        # Three English trial keys have only a tree, with no prose to display.
        if stats["origins"] - stats["origin_aliases"] < {"de": 49863, "en": 65830}[lang]:
            issues.append(f"{lang} direct origins below trial")
        # The OEWN trial counted entries with no useful terms as hits.
        if stats["synonyms"] - stats["synonym_aliases"] < {"de": 53495, "en": 42257}[lang]:
            issues.append(f"{lang} direct groups below coverage floor")
        for (word, _), groups, expected in zip(sample, synonyms, origins, strict=True):
            terms = db.execute("""SELECT group_position, text, relation FROM word_terms
                WHERE lang=? AND headword=? ORDER BY group_position,term_position""", (lang, word)).fetchall()
            texts = [row[0] for row in db.execute("""SELECT text FROM word_origins
                WHERE lang=? AND headword=? ORDER BY position""", (lang, word))]
            found = len({row[0] for row in terms})
            if verbose:
                note = "" if word in ranks[lang] else " (no exact translation key)"
                print(f"{word}: {groups}/{expected} -> {found}/{len(texts)}{note}")
                if word in ("beautiful", "light", "Bank", "Fernweh", "dog"):
                    print(" ", terms)
                    print(" ", [s[:180] for s in texts])
            if word not in ranks[lang]:
                if terms or texts:
                    issues.append(f"{word}: invented key")
                continue
            if len(texts) < expected or found < min(groups, 6):
                issues.append(f"{word}: lost groups or origins")
            if word == "beautiful" and not any(relation == "similar" for _, _, relation in terms):
                issues.append("beautiful: no adjective links")
            if word == "light" and not {"heavy", "dark"} <= {w for _, w, r in terms if r == "opposite"}:
                issues.append("light: missing opposites")
            if word == "dog" and "uncertain" not in " ".join(texts):
                issues.append("dog: lost uncertainty")
    if issues:
        raise ValueError(", ".join(issues))
