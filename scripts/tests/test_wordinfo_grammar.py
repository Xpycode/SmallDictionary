from contextlib import redirect_stdout
import gzip
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from scripts.wordinfo import audit_grammar as audit, sources


def noun(gender="neuter"):
    return {"word": "Haus", "lang_code": "de", "pos": "noun",
            "senses": [{"tags": [gender]}],
            "forms": [{"form": "Haus", "tags": ["nominative", "singular"]}]}


class GrammarAuditTests(unittest.TestCase):
    def test_independent_conflicts(self):
        self.assertEqual(audit.labels([noun()]), ("noun", "das"))
        self.assertEqual(audit.labels([noun(), noun("masculine")]), ("noun", None))
        self.assertEqual(audit.labels([noun(), dict(noun(), pos="verb")]), (None, None))
        self.assertEqual(audit.labels([dict(noun(), lang_code="en")]), ("noun", None))

    def test_missing_and_plural(self):
        self.assertEqual(audit.labels([]), (None, None))
        self.assertEqual(audit.labels([dict(noun(), senses=[])]), (None, None))
        self.assertEqual(audit.labels([dict(noun(), forms=[])]), ("noun", None))
        for tags in ([], ["plural", "neuter"], ["neuter", "feminine"]):
            row = noun()
            row["senses"].append({"tags": tags})
            self.assertEqual(audit.labels([row]), ("noun", None))

    def test_verified_input_includes_rows_without_origins(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "raw.gz"
            rows = [noun(), dict(noun(), word="haus"), dict(noun(), word="U\u0308bersetzen")]
            raw.write_bytes(gzip.compress(b"\n".join(json.dumps(r).encode() for r in rows)))
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                audit.sample(raw, "0" * 64, 50)
            result = audit.sample(raw, sources.digest(raw), 50)
            self.assertEqual(result["de", "Haus"], [rows[0]])
            self.assertEqual(result["de", "Übersetzen"], [rows[2]])
            for limit in (0, 51):
                with self.assertRaises(ValueError):
                    audit.sample(raw, sources.digest(raw), limit)

    def test_limit_cannot_hide_a_late_conflict(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "raw.gz"
            rows = [noun(), noun(), noun(), noun("feminine")]
            raw.write_bytes(gzip.compress(b"\n".join(json.dumps(r).encode() for r in rows)))
            with self.assertRaisesRegex(ValueError, "grammar unknown"):
                audit.sample(raw, sources.digest(raw), 3)
            raw.write_bytes(raw.read_bytes()[:-3])
            with self.assertRaises(EOFError):
                audit.sample(raw, sources.digest(raw), 50)

    def test_cli_prototype(self):
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "raw.gz"
            raw.write_bytes(gzip.compress(json.dumps(noun()).encode()))
            manifest = Path(tmp) / "sources.json"
            manifest.write_text(json.dumps({"kaikki": {"path": str(raw), "version": "fixture",
                                                       "sha256": sources.digest(raw)}}))
            output = io.StringIO()
            with patch.object(sources, "MANIFEST", manifest), patch("sys.argv", ["audit", "--limit", "50"]):
                with redirect_stdout(output):
                    audit.main()
            self.assertIn("de Haus 1 noun das", output.getvalue())
            self.assertIn("article (1, 3)", output.getvalue())

    def test_conflicting_nominative_forms(self):
        for tags in (["plural"], ["masculine"], ["neuter", "feminine"]):
            row = noun()
            row["forms"].append({"form": "Haus", "tags": ["nominative", "singular"] + tags})
            self.assertEqual(audit.labels([row]), ("noun", None))
        row = noun()
        row["forms"][0]["tags"].append("neuter")
        self.assertEqual(audit.labels([row]), ("noun", "das"))


class GrammarImportTests(unittest.TestCase):
    def test_conflicts_cannot_recover_during_streaming(self):
        from scripts.wordinfo.convert import grammar
        with tempfile.TemporaryDirectory() as tmp:
            raw = Path(tmp) / "raw.gz"
            ranks = {"de": {"Haus": 1}}
            for middle in (noun(), noun("feminine"), dict(noun(), forms=[]),
                           dict(noun(), senses=[]), dict(noun(), pos="verb")):
                with self.subTest(middle=middle):
                    rows = [noun(), middle, noun()]
                    records = [dict(redirect="Haus"), *rows, dict(noun(), word="haus")]
                    raw.write_bytes(gzip.compress(b"\n".join(json.dumps(r).encode() for r in records)))
                    self.assertEqual(grammar(raw, ranks), {("de", "Haus"): (*audit.labels(rows), None)})
