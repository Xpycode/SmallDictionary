import sqlite3
import unittest
from pathlib import Path


CORRECTIONS = (Path(__file__).resolve().parents[1] / "dictionary-corrections.sql").read_text()


class DictionaryCorrectionTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.execute("CREATE TABLE lookup(lang, written_rep, fold, trans_list)")
        self.db.executemany("INSERT INTO lookup VALUES (?, ?, ?, ?)", [
            ("de", "Ausfall", "ausfall", "sortie | loss"),
            ("en", "brolly", "brolly", "Gewitterflinte"),
            ("en", "outage", "outage", "Ausfall | Stromausfall"),
        ])
        self.db.executescript(CORRECTIONS)
        self.db.executescript(CORRECTIONS)

    def translations(self, lang, query):
        rows = self.db.execute("SELECT trans_list FROM lookup WHERE fold=? AND lang=?",
                               (query.lower(), lang)).fetchall()
        self.assertEqual(len(rows), 1)
        return rows[0][0].split(" | ")

    def test_service_outage(self):
        self.assertEqual(self.translations("de", "Ausfall"), ["outage", "sortie", "loss"])
        self.assertEqual(self.translations("en", "outage"), ["Ausfall", "Stromausfall"])

    def test_british_brolly(self):
        self.assertEqual(self.translations("en", "brolly"), ["Regenschirm", "Gewitterflinte"])
        self.assertEqual(self.translations("de", "Regenschirm"), ["brolly"])
