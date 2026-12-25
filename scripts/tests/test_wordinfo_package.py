"""Exercise only release.sh's read-only resource check on disposable bundles."""
from contextlib import closing
import json
import sqlite3
from pathlib import Path
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1]
RESOURCES = SCRIPTS.parent / "01_Project/SmallDictionary/Resources"
HELP = RESOURCES / "Help"
TOPICS = json.loads((HELP / "help-manifest.json").read_text())["topics"]
FILES = ("Dictionary.sqlite3", "WordInfo.sqlite3", "WordInfoCredits.txt", "appHELP-LICENSE.txt",
         "help-manifest.json", *(topic["markdownFile"] for topic in TOPICS))


class PackageTests(unittest.TestCase):
    def test_release_resources(self):
        with tempfile.TemporaryDirectory() as directory:
            resources = Path(directory) / "Mock App.app/Contents/Resources"
            resources.mkdir(parents=True)
            for name in FILES:
                (resources / name).write_bytes(b"fixture")

            def check():
                return subprocess.run(
                    ["bash", SCRIPTS / "release.sh", "--check-resources", resources],
                    text=True, capture_output=True,
                )

            result = check()
            self.assertEqual(result.returncode, 0, result.stderr)
            for name in FILES:
                with self.subTest(name=name):
                    path = resources / name
                    path.unlink()
                    for state in ("missing", "empty"):
                        result = check()
                        self.assertNotEqual(result.returncode, 0, state)
                        self.assertIn(name, result.stderr)
                        path.touch()
                    path.write_bytes(b"fixture")

            nested = resources / "Help"
            nested.mkdir()
            for path in resources.glob("help-*"):
                path.rename(nested / path.name)
            self.assertNotEqual(check().returncode, 0, "Help files must be at the bundle resource root")

    def test_credits_match_sources(self):
        credits = (RESOURCES / "WordInfoCredits.txt").read_text(encoding="utf-8")
        sources = json.loads((SCRIPTS / "wordinfo/sources.json").read_text())
        for source in sources.values():
            self.assertIn(source["version"], credits)
            self.assertIn(source["url"], credits)
        for notice in (
            "Daniel Naber", "Open English Wordnet Community",
            "WordNet 3.0 Copyright 2006 by Princeton University", "LICENSEE agrees to preserve same.",
            "English Wiktionary contributors", "Tatu Ylonen", "Wiktextract", "Kaikki.org",
            "https://en.wiktionary.org/wiki/", "https://creativecommons.org/licenses/by-sa/4.0/",
            "https://creativecommons.org/licenses/by/4.0/",
        ):
            self.assertIn(notice, credits)

    def test_grammar_credits_and_metadata_when_packaged(self):
        path = RESOURCES / "WordInfo.sqlite3"
        if not path.exists():
            self.skipTest("Bundled WordInfo is an untracked build artifact")
        with closing(sqlite3.connect(path.as_uri() + "?mode=ro&immutable=1", uri=True)) as db:
            version, = db.execute("PRAGMA user_version").fetchone()
            if version == 1:
                self.skipTest("Legacy WordInfo has no grammar")
            self.assertEqual(version, 2)
            metadata = dict(db.execute("SELECT key,value FROM metadata"))
        sources = json.loads((SCRIPTS / "wordinfo/sources.json").read_text())
        for key, source in sources.items():
            for field in ("version", "url", "notice", "sha256"):
                self.assertEqual(metadata[f"{key}_{field}"], source[field])
        self.assertEqual(metadata["kaikki_filtered_sha256"], sources["kaikki"]["filtered_sha256"])
        credits = (RESOURCES / "WordInfoCredits.txt").read_text(encoding="utf-8")
        for phrase in ("NFC normalization", "parts of speech", "der, die and das",
                       "nominative singular", "page history", "entry.grammar_title"):
            self.assertIn(phrase, credits)
