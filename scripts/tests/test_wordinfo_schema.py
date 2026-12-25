import sqlite3
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent


class WordInfoSchemaTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        for path in (HERE.parent / "wordinfo/schema.sql", HERE / "wordinfo-fixture.sql"):
            self.db.executescript(path.read_text(encoding="utf-8"))

    def test_exact_key_and_order(self):
        def terms(lang, word):
            return self.db.execute("""
                SELECT group_position, term_position, text, tag, relation, gloss
                FROM word_terms WHERE lang=? AND headword=?
                ORDER BY group_position, term_position
            """, (lang, word)).fetchall()

        self.assertEqual(terms("de", "Bank"), [
            (1, 2, "Sitzbank", "ugs.", "synonym", None),
            (2, 1, "Bankhaus", None, "synonym", None)])
        self.assertEqual(terms("de", "Sitzbank"), [(1, 1, "Bank", None, "synonym", None)])
        self.assertEqual(terms("en", "bank"), [
            (1, 1, "lender", None, "synonym", "money"),
            (1, 2, "similar", None, "similar", "money"),
            (1, 3, "opposite", None, "opposite", "money")])
        for key in [("de", "bank"), ("en", "Bank"), ("en", "missing")]:
            self.assertEqual(terms(*key), [])

    def test_origins_are_scoped_to_exact_entry(self):
        def origins(lang, word):
            return self.db.execute("""
                SELECT position, text, source_title FROM word_origins
                WHERE lang=? AND headword=? ORDER BY position
            """, (lang, word)).fetchall()

        self.assertEqual(origins("en", "bank"), [(1, "English", "bank")])
        self.assertEqual(origins("de", "Sitzbank"), [])
        self.assertEqual(origins("en", "missing"), [])

    def test_integrity(self):
        self.assertEqual(self.db.execute("PRAGMA user_version").fetchone(), (2,))
        self.assertEqual(self.db.execute("PRAGMA foreign_key_check").fetchall(), [])
        self.assertEqual(self.db.execute("SELECT value FROM metadata WHERE key='dictionary_sha256'").fetchone(),
                         ("fixture",))
        self.assertEqual(self.db.execute("SELECT pos,article FROM entry WHERE id=1").fetchone(),
                         ("noun", "die"))
        for statement in (
            "UPDATE entry SET pos='other' WHERE id=2",
            "UPDATE entry SET article='ein' WHERE id=1",
            "UPDATE entry SET pos='verb' WHERE id=1",
            "UPDATE entry SET pos=NULL WHERE id=1",
            "UPDATE entry SET pos='noun',article='die' WHERE id=2",
            "INSERT INTO entry(id,lang,headword) VALUES (4,'de','Bank')",
            "INSERT INTO entry(id,lang,headword) VALUES (4,'fr','Bank')",
            "INSERT INTO entry_group VALUES (1,1.5,12)",
            "INSERT INTO term VALUES (11,1.5,'test',NULL,'synonym')",
            "INSERT INTO origin VALUES (1,1.5,'test','Bank')",
            "INSERT INTO entry_group VALUES (1,7,12)",
            "INSERT INTO entry_group VALUES (1,1,12)",
            "INSERT INTO entry_group VALUES (1,3,11)",
            "INSERT INTO term VALUES (11,3,'test',NULL,'unknown')",
            "INSERT INTO origin VALUES (99,1,'test','test')",
            "INSERT INTO origin VALUES (1,1,'duplicate','Bank')",
        ):
            with self.subTest(statement=statement), self.assertRaises(sqlite3.IntegrityError):
                self.db.execute(statement)
