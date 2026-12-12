import gzip
import json
from pathlib import Path
import sqlite3
import tempfile
import unittest

from scripts.wordinfo import sources


class SourceTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.source = self.root / "raw.jsonl.gz"
        self.output = self.root / "filtered.sqlite3"
        self.output.write_bytes(b"previous")
        self.source.write_bytes(gzip.compress(b'\n'.join(json.dumps(row).encode() for row in [
            {"lang_code": "en", "word": "bank", "etymology_texts": ["one", "two"]},
            {"lang_code": "fr", "word": "chat", "etymology_text": "skip"},
            {"redirect": "bank", "title": "test", "pos": "hard-redirect"},
            {"lang_code": "de", "word": "ging", "senses": [{"form_of": [{"word": "gehen"}]}]},
        ])))

    def test_extract_both_languages(self):
        sources.prepare(self.source, self.output, sources.digest(self.source))
        db = sqlite3.connect(self.output)
        self.addCleanup(db.close)
        self.assertEqual(list(db.execute("SELECT lang, word, etym_text, form_of FROM entry ORDER BY rowid")),
                         [("en", "bank", "one\ntwo", None), ("de", "ging", None, '["gehen"]')])

    def test_wrong_digest_and_truncation_preserve_cache(self):
        with self.assertRaises(ValueError):
            sources.prepare(self.source, self.output, "0" * 64)
        self.assertEqual(self.output.read_bytes(), b"previous")
        self.source.write_bytes(self.source.read_bytes()[:-3])
        with self.assertRaises(EOFError):
            sources.prepare(self.source, self.output, sources.digest(self.source))
        self.assertEqual(self.output.read_bytes(), b"previous")
