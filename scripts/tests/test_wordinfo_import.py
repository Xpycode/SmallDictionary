"""Offline, disposable source and destination databases. No app startup."""
from contextlib import closing
import gzip
import importlib.util
import json
from pathlib import Path
import sqlite3
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from wordinfo.convert import build, synonym_heading


class SynonymHeadingTests(unittest.TestCase):
    def test_normalizes_whitespace_without_shortening_at_limit(self):
        self.assertIsNone(synonym_heading("  "))
        self.assertEqual(synonym_heading("a\n  " + "b" * 118), "a " + "b" * 118)

    def test_bank_heading_ends_at_last_whole_word(self):
        prefix = ("a slope in the turn of a road or track; the outside is higher "
                  "than the inside in order to reduce the effects of")
        self.assertEqual(synonym_heading(prefix + " centrifugal force"), prefix + "…")

    def test_keeps_word_ending_just_before_ellipsis(self):
        prefix = "a " + "b" * 117
        self.assertEqual(synonym_heading(prefix + " more"), prefix + "…")

    def test_no_partial_word_if_first_token_exceeds_limit(self):
        self.assertIsNone(synonym_heading("x" * 121))


class ImportTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.destination = self.root / "WordInfo.sqlite3"
        self.inputs = {name: self.root / name for name in ("dictionary", "ot", "oewn", "kaikki", "kaikki_raw")}
        rows = [
            dict(word="Haus", lang_code="de", pos="noun", senses=[dict(tags=["neuter"])],
                 forms=[dict(form="Haus", tags=["nominative", "singular"])]),
            dict(word="Ha\u0308user", lang_code="de", pos="noun", senses=[dict(tags=["plural"])]),
            dict(word="gehen", lang_code="de", pos="verb", senses=[{}]),
            dict(word="run", lang_code="de", pos="adv", senses=[{}]),
            dict(word="run", lang_code="en", pos="verb", senses=[{}]),
            dict(word="run", lang_code="en", pos="noun", senses=[{}]),
        ]
        self.inputs["kaikki_raw"].write_bytes(gzip.compress(b"\n".join(json.dumps(r).encode() for r in rows)))
        self.inputs["metadata"] = {"dictionary_sha256": "fixture"}
        with closing(sqlite3.connect(self.inputs["dictionary"])) as db:
            db.execute("CREATE TABLE lookup(lang,written_rep,rel_importance)")
            db.executemany("INSERT INTO lookup VALUES (?,?,?)", [
                ("de", "Haus", 3), ("de", "Häuser", 1), ("de", "gehen", 2),
                ("de", "ging", 1), ("de", "Bau", 1), ("de", "run", 9),
                ("en", "ran", 1), ("en", "run", 5), ("en", "rin", 1),
                ("en", "light", 2), ("en", "direct", 2), ("en", "tied", 1),
                ("en", "running", 1)])
            db.commit()
        with closing(sqlite3.connect(self.inputs["kaikki"])) as db:
            db.execute("CREATE TABLE entry(lang,word,etym_num,etym_text,form_of,pos)")
            db.execute("""INSERT INTO entry VALUES ('en','running',NULL,NULL,'["run"]','verb')""")
            db.executemany("INSERT INTO entry(lang,word,etym_num,etym_text,form_of) VALUES (?,?,?,?,?)", [
                ("de", "Ha\u0308user", None, None, '["Haus"]'),
                ("de", "ging", None, None, '["gehen"]'),
                ("de", "Haus", 2, "Uncertain.\nCognates\nCognate with house.", None),
                ("de", "Haus", 1, "From [Term?] Latin.", None),
                ("de", "Haus", 1, "From [Term?] Latin.", None),
                ("de", "gehen", None, "From German.", None),
                ("en", "rin", 1, "Japanese.", None),
                ("en", "ran", None, None, '["rin","run"]'),
                ("en", "direct", None, "Possibly.", '["run"]'),
                ("en", "run", None, "Etymology tree\nOld English X\nEnglish run\nProbably.", None),
                ("en", "light", 1, "Light.", None),
                ("en", "tied", None, None, '["light","direct","Haus"]')])
            db.commit()
        with zipfile.ZipFile(self.inputs["ot"], "w") as archive:
            archive.writestr("openthesaurus.txt", "# comment\nHaus;Bau (ugs.);Bau;Haus\ngehen;laufen\n")
        with gzip.open(self.inputs["oewn"], "wt") as stream:
            stream.write("<Lexicon>")
            for i in range(6):
                stream.write(f"""<LexicalEntry><Lemma writtenForm="run" partOfSpeech="n"/>
                   <Sense id="n{i}" synset="noun{i}"/></LexicalEntry>
                   <LexicalEntry><Lemma writtenForm="streak{i}" partOfSpeech="n"/>
                   <Sense id="s{i}" synset="noun{i}"/></LexicalEntry>
                   <Synset id="noun{i}"><Definition>sequence {i}</Definition></Synset>""")
            stream.write("""
            <LexicalEntry><Lemma writtenForm="run" partOfSpeech="v"/>
              <Form writtenForm="ran"/>
              <Sense id="r" synset="run"/></LexicalEntry>
            <LexicalEntry><Lemma writtenForm="hurry" partOfSpeech="v"/>
              <Sense id="h" synset="run"/></LexicalEntry>
            <LexicalEntry><Lemma writtenForm="light" partOfSpeech="a"/>
              <Sense id="l" synset="lit"><SenseRelation relType="antonym" target="d"/></Sense>
              <Sense id="l2" synset="lit2"/></LexicalEntry>
            <LexicalEntry><Lemma writtenForm="dark" partOfSpeech="a"/>
              <Sense id="d" synset="dark"/></LexicalEntry>
            <LexicalEntry><Lemma writtenForm="bright" partOfSpeech="s"/>
              <Sense id="b" synset="bright"/><Sense id="b2" synset="lit2"/></LexicalEntry>
            <Synset id="run"><Definition>move fast</Definition></Synset>
            <Synset id="lit"><Definition>pale</Definition>
              <SynsetRelation relType="similar" target="bright"/></Synset>
            <Synset id="lit2"><Definition>lit up</Definition></Synset>
            <Synset id="dark"/><Synset id="bright"/></Lexicon>""")

    def convert(self):
        build(self.inputs, self.destination, check_coverage=False)
        db = sqlite3.connect(self.destination)
        self.addCleanup(db.close)
        return db

    def test_exact_keys_aliases_and_numbering(self):
        db = self.convert()
        def origins(word):
            return db.execute("SELECT text, source_title FROM word_origins WHERE headword=? ORDER BY position",
                              (word,)).fetchall()
        self.assertEqual(origins("Häuser"), [
            ("From Latin.", "Haus"), ("Uncertain.\nCognate with house.", "Haus")])
        self.assertEqual(origins("ging"), [("From German.", "gehen")])
        self.assertEqual(origins("ran"), [("Probably.", "run")])
        self.assertEqual(origins("direct"), [("Possibly.", "direct")])
        self.assertEqual(origins("tied"), [])
        self.assertFalse(db.execute("SELECT 1 FROM entry WHERE headword='hurry'").fetchall())
        self.assertEqual(db.execute("SELECT text, tag FROM word_terms WHERE headword='Häuser'").fetchall(),
                         [("Bau", "ugs.")])
        self.assertEqual(db.execute("SELECT text FROM word_terms WHERE headword='ging'").fetchall(),
                         [("laufen",)])
        self.assertEqual(db.execute("SELECT count(*) FROM word_terms WHERE headword='direct'").fetchone(),
                         (6,))
        self.assertEqual(db.execute("""SELECT count(DISTINCT meaning_id) FROM entry_group g
            JOIN entry e ON e.id=g.entry_id WHERE headword IN ('Haus','Bau')""").fetchone(), (1,))

    def test_explicit_and_kaikki_verb_forms_filter_before_cap(self):
        db = self.convert()
        for word in ("ran", "running"):
            with self.subTest(word=word):
                self.assertEqual(db.execute("SELECT text FROM word_terms WHERE headword=?", (word,)).fetchall(),
                                 [("hurry",)])

    def test_sense_specific_opposites_and_stability(self):
        db = self.convert()
        self.assertEqual(db.execute("""SELECT gloss,text,relation FROM word_terms WHERE headword='light'
            ORDER BY group_position,term_position""").fetchall(), [
                ("pale", "bright", "similar"), ("pale", "dark", "opposite"),
                ("lit up", "bright", "synonym")])
        before = self.destination.read_bytes()
        self.convert()
        self.assertEqual(self.destination.read_bytes(), before)

    def test_qualifiers_duplicate_groups_and_cap(self):
        with zipfile.ZipFile(self.inputs["ot"], "w") as archive:
            archive.writestr("openthesaurus.txt",
                             "gehen;sich (her)anpirschen (an);laufen (ugs.);laufen (österr.);laufen (ugs.)\n"
                             "gehen (alt);sich (her)anpirschen (an);laufen (ugs.);laufen (österr.)\n"
                             + "".join(f"gehen;term{i}\n" for i in range(8)))
        db = self.convert()
        self.assertEqual(db.execute("""SELECT group_position,text,tag FROM word_terms
            WHERE headword='gehen' ORDER BY group_position,term_position""").fetchall(),
                         [(1, "sich anpirschen", "her, an"), (1, "laufen", "ugs., österr.")]
                         + [(i + 2, f"term{i}", None) for i in range(5)])

    def test_truncated_gzip_and_coverage_failure_preserve_previous_database(self):
        self.destination.write_bytes(b"previous")
        with self.assertRaises(ValueError):
            build(self.inputs, self.destination)
        self.assertEqual(self.destination.read_bytes(), b"previous")
        path = self.inputs["oewn"]
        path.write_bytes(path.read_bytes()[:-4])
        with self.assertRaises(EOFError):
            self.convert()
        self.assertEqual(self.destination.read_bytes(), b"previous")

    def cli(self):
        script = Path(__file__).resolve().parents[1] / "build-wordinfo.py"
        spec = importlib.util.spec_from_file_location("build_wordinfo", script)
        cli = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cli)
        self.destination = self.root / "Resources" / "WordInfo.sqlite3"
        self.destination.parent.mkdir()
        cli.BUNDLE = self.destination
        cli.CANDIDATE = self.root / "candidate"
        self.destination.write_bytes(b"bundle")
        cli.CANDIDATE.write_bytes(b"candidate")
        return cli

    def test_cli_checksum_failure_preserves_bundle_and_candidate(self):
        cli = self.cli()
        manifest = self.root / "sources.json"
        manifest.write_text(json.dumps({"dictionary": {
            "path": str(self.inputs["dictionary"]), "sha256": "0" * 64}}))
        with patch.object(sys, "argv", [cli.__file__, "--manifest", str(manifest), "--verify-sample"]):
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                cli.main()
        self.assertEqual(self.destination.read_bytes(), b"bundle")
        self.assertEqual(cli.CANDIDATE.read_bytes(), b"candidate")

    def test_cli_size_gate_retains_candidate_without_replacing_bundle(self):
        cli = self.cli()
        # Isolate the CLI's final promotion step after verified conversion.
        with (
            patch.object(sys, "argv", [cli.__file__, "--manifest", "fixture"]),
            patch.object(cli, "verified_sources", return_value=self.inputs),
            patch.object(cli, "build"),
            patch("builtins.print"),
        ):
            with cli.CANDIDATE.open("wb") as stream:
                stream.truncate(50_000_001)
            with self.assertRaisesRegex(SystemExit, "Bundle unchanged"):
                cli.main()
            self.assertEqual(self.destination.read_bytes(), b"bundle")
            self.assertEqual(cli.CANDIDATE.stat().st_size, 50_000_001)
            cli.CANDIDATE.write_bytes(b"smaller")
            cli.main()
            self.assertEqual(self.destination.read_bytes(), b"smaller")

    def test_candidate_only_exclusive_and_never_promotes(self):
        cli = self.cli()
        def run(path):
            with (patch.object(sys, "argv", [cli.__file__, "--manifest", "fixture",
                                             "--candidate-only", str(path)]),
                  patch.object(cli, "verified_sources", return_value=self.inputs),
                  patch.object(cli, "build", side_effect=lambda inputs, dest, **kw: dest.write_bytes(b"new"))):
                cli.main()

        fresh = self.root / "isolated" / "candidate"
        run(fresh)
        self.assertEqual(fresh.read_bytes(), b"new")
        link = self.root / "link"
        link.symlink_to(self.root / "missing")
        for path in (fresh, link, cli.CANDIDATE, self.destination, self.inputs["dictionary"]):
            with self.subTest(path=path), self.assertRaises(FileExistsError):
                run(path)
        self.assertEqual(self.destination.read_bytes(), b"bundle")
        self.destination.unlink()
        with self.assertRaises(ValueError):
            run(self.destination)
        alias = self.root / "alias"
        alias.symlink_to(self.destination.parent, target_is_directory=True)
        for folder in (self.destination.parent, alias, self.root / "resources"):
            path = folder / "nested" / "other.sqlite3"
            with self.subTest(path=path), self.assertRaises(ValueError):
                run(path)
            self.assertFalse(path.exists())
        self.assertFalse(self.destination.exists())
        self.assertEqual(cli.CANDIDATE.read_bytes(), b"candidate")

    def test_exact_grammar_includes_isolated_keys_and_excludes_aliases(self):
        db = self.convert()
        self.assertEqual(list(db.execute("""SELECT lang,headword,pos,article,grammar_title
                         FROM entry WHERE pos IS NOT NULL ORDER BY lang,headword""")), [
            ("de", "Haus", "noun", "das", None),
            ("de", "Häuser", "noun", None, "Ha\u0308user"),
            ("de", "gehen", "verb", None, None),
            ("de", "run", "adv", None, None)])

    def test_truncated_grammar_keeps_previous_database(self):
        self.destination.write_bytes(b"previous")
        path = self.inputs["kaikki_raw"]
        path.write_bytes(path.read_bytes()[:-3])
        with self.assertRaises(EOFError):
            self.convert()
        self.assertEqual(self.destination.read_bytes(), b"previous")

    def test_candidate_only_refuses_concurrent_destination(self):
        cli = self.cli()
        path = self.root / "race"

        def convert(inputs, stage, **kwargs):
            path.write_bytes(b"concurrent")
            stage.write_bytes(b"new")

        with (patch.object(sys, "argv", [cli.__file__, "--manifest", "fixture", "--candidate-only", str(path)]),
              patch.object(cli, "verified_sources", return_value=self.inputs),
              patch.object(cli, "build", side_effect=convert),
              self.assertRaises(FileExistsError)):
            cli.main()
        self.assertEqual(path.read_bytes(), b"concurrent")
        self.assertEqual(self.destination.read_bytes(), b"bundle")
