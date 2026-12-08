-- build-dictionary.sql
-- Merges the two WikDict source databases into the app's single `lookup` table.
--
-- This is a TEMPLATE: the @DE_DB@ / @EN_DB@ placeholders are substituted with the
-- absolute paths of the downloaded source databases by scripts/fetch-dictionary.sh.
-- scripts/make-fixture.sh reuses the block between @CORE-BEGIN@ and @CORE-END@
-- verbatim (against miniature source DBs attached under the same aliases), so the
-- fixture has an IDENTICAL schema, fold expression and import logic.
--
-- The fold column is the search key. It must match what the app computes for the
-- user's query. Rules (in order):
--   1. ASCII lowercasing via lower(). NOTE: SQLite's lower() only folds ASCII, so
--      capital diacritics (Ä Ö Ü É Å Á Ç Î Ú Č Š Ž Ś Ź Ż Ṣ Ł Đ Ř Æ Œ ẞ) get their
--      own explicit replace() entries below.
--   2. ß -> ss (before the diacritic pass; the diacritic replaces only consume
--      non-ASCII characters, so the 'ss' produced here can never be double-mapped).
--   3. Diacritics folded to the BASE VOWEL ONLY -- ä->a, ö->o, ü->u, é->e ... --
--      deliberately NOT ä->ae / ü->ue (German-style transliteration would break
--      'uber' -> 'über': typing 'uber' must find 'über'). ß is the only expansion
--      to a digraph ('strasse' -> 'Straße').
--   4. Invisible characters that occur in the data are cleaned up: soft hyphen
--      (U+00AD) removed, no-break space (U+00A0) -> space, U+FEFF and U+200E removed.
-- Characters covered are exactly the Latin-1 / Latin Extended-A..B letters that
-- actually appear in the current WikDict de-en / en-de data (verified by scanning
-- every headword of both source DBs; see scripts/README.md).
--
-- Expected result: 147,113 de rows + 128,436 en rows = 275,549 rows.

ATTACH DATABASE '@DE_DB@' AS deen;
ATTACH DATABASE '@EN_DB@' AS ende;

-- @CORE-BEGIN@ (reused verbatim by scripts/make-fixture.sh -- no ATTACH/DETACH in here)
DROP TABLE IF EXISTS lookup;

CREATE TABLE lookup (
  lang          TEXT NOT NULL,   -- 'de' (de->en) or 'en' (en->de)
  written_rep   TEXT NOT NULL,   -- headword as shown in the UI
  fold          TEXT NOT NULL,   -- search key: lowercased, diacritics-folded written_rep
  trans_list    TEXT NOT NULL,   -- pipe/blank-separated translations
  max_score     REAL,
  rel_importance REAL
);

-- Search index: serves exact (fold = ?) and prefix range (fold >= ? AND fold < ?)
-- lookups; (lang, max_score DESC) lets the app filter by direction and rank hits.
CREATE INDEX idx_lookup_fold ON lookup(fold, lang, max_score DESC);

-- Fold mapping applied in the INSERTs below (single pass, order safe -- see rules above):
--   -> 'a': ä à á â ã å ā ă ą ắ ạ ả Ä Å Á
--   -> 'ae': æ Æ
--   -> 'c': ç ć č Ç Č
--   -> 'd': đ ð Đ
--   -> 'e': ē ė é è ê ë ę ě ệ É
--   -> 'g': ğ ĝ ġ
--   -> 'i': ì í î ï ī ı Î
--   -> 'k': ķ
--   -> 'l': ł Ł
--   -> 'n': ń ň ñ ņ
--   -> 'o': ō ó ò ô ö ø õ ő ở Ö
--   -> 'oe': œ Œ
--   -> 'r': ř ṛ Ř
--   -> 's': ś š ş ș ſ ṣ Š Ś Ṣ
--   -> 't': ť ț
--   -> 'u': ū ú ù û ü ů ŭ ủ Ü Ú
--   -> 'y': ý
--   -> 'z': ź ž ż Ž Ź Ż

INSERT INTO lookup (lang, written_rep, fold, trans_list, max_score, rel_importance)
SELECT 'de', written_rep, replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(lower(written_rep), 'ß', 'ss'), 'ẞ', 'ss'), 'Á', 'a'), 'Ä', 'a'), 'Å', 'a'), 'Æ', 'ae'), 'Ç', 'c'), 'É', 'e'), 'Î', 'i'), 'Ö', 'o'), 'Ú', 'u'), 'Ü', 'u'), 'à', 'a'), 'á', 'a'), 'â', 'a'), 'ã', 'a'), 'ä', 'a'), 'å', 'a'), 'æ', 'ae'), 'ç', 'c'), 'è', 'e'), 'é', 'e'), 'ê', 'e'), 'ë', 'e'), 'ì', 'i'), 'í', 'i'), 'î', 'i'), 'ï', 'i'), 'ð', 'd'), 'ñ', 'n'), 'ò', 'o'), 'ó', 'o'), 'ô', 'o'), 'õ', 'o'), 'ö', 'o'), 'ø', 'o'), 'ù', 'u'), 'ú', 'u'), 'û', 'u'), 'ü', 'u'), 'ý', 'y'), 'ā', 'a'), 'ă', 'a'), 'ą', 'a'), 'ć', 'c'), 'Č', 'c'), 'č', 'c'), 'Đ', 'd'), 'đ', 'd'), 'ē', 'e'), 'ė', 'e'), 'ę', 'e'), 'ě', 'e'), 'ĝ', 'g'), 'ğ', 'g'), 'ġ', 'g'), 'ī', 'i'), 'ı', 'i'), 'ķ', 'k'), 'Ł', 'l'), 'ł', 'l'), 'ń', 'n'), 'ņ', 'n'), 'ň', 'n'), 'ō', 'o'), 'ő', 'o'), 'Œ', 'oe'), 'œ', 'oe'), 'Ř', 'r'), 'ř', 'r'), 'Ś', 's'), 'ś', 's'), 'ş', 's'), 'Š', 's'), 'š', 's'), 'ť', 't'), 'ū', 'u'), 'ŭ', 'u'), 'ů', 'u'), 'Ź', 'z'), 'ź', 'z'), 'Ż', 'z'), 'ż', 'z'), 'Ž', 'z'), 'ž', 'z'), 'ſ', 's'), 'ș', 's'), 'ț', 't'), 'ṛ', 'r'), 'Ṣ', 's'), 'ṣ', 's'), 'ạ', 'a'), 'ả', 'a'), 'ắ', 'a'), 'ệ', 'e'), 'ở', 'o'), 'ủ', 'u'), '­', ''), ' ', ' '), '﻿', ''), '‎', ''), trans_list, max_score, rel_importance
FROM deen.simple_translation;

INSERT INTO lookup (lang, written_rep, fold, trans_list, max_score, rel_importance)
SELECT 'en', written_rep, replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(replace(lower(written_rep), 'ß', 'ss'), 'ẞ', 'ss'), 'Á', 'a'), 'Ä', 'a'), 'Å', 'a'), 'Æ', 'ae'), 'Ç', 'c'), 'É', 'e'), 'Î', 'i'), 'Ö', 'o'), 'Ú', 'u'), 'Ü', 'u'), 'à', 'a'), 'á', 'a'), 'â', 'a'), 'ã', 'a'), 'ä', 'a'), 'å', 'a'), 'æ', 'ae'), 'ç', 'c'), 'è', 'e'), 'é', 'e'), 'ê', 'e'), 'ë', 'e'), 'ì', 'i'), 'í', 'i'), 'î', 'i'), 'ï', 'i'), 'ð', 'd'), 'ñ', 'n'), 'ò', 'o'), 'ó', 'o'), 'ô', 'o'), 'õ', 'o'), 'ö', 'o'), 'ø', 'o'), 'ù', 'u'), 'ú', 'u'), 'û', 'u'), 'ü', 'u'), 'ý', 'y'), 'ā', 'a'), 'ă', 'a'), 'ą', 'a'), 'ć', 'c'), 'Č', 'c'), 'č', 'c'), 'Đ', 'd'), 'đ', 'd'), 'ē', 'e'), 'ė', 'e'), 'ę', 'e'), 'ě', 'e'), 'ĝ', 'g'), 'ğ', 'g'), 'ġ', 'g'), 'ī', 'i'), 'ı', 'i'), 'ķ', 'k'), 'Ł', 'l'), 'ł', 'l'), 'ń', 'n'), 'ņ', 'n'), 'ň', 'n'), 'ō', 'o'), 'ő', 'o'), 'Œ', 'oe'), 'œ', 'oe'), 'Ř', 'r'), 'ř', 'r'), 'Ś', 's'), 'ś', 's'), 'ş', 's'), 'Š', 's'), 'š', 's'), 'ť', 't'), 'ū', 'u'), 'ŭ', 'u'), 'ů', 'u'), 'Ź', 'z'), 'ź', 'z'), 'Ż', 'z'), 'ż', 'z'), 'Ž', 'z'), 'ž', 'z'), 'ſ', 's'), 'ș', 's'), 'ț', 't'), 'ṛ', 'r'), 'Ṣ', 's'), 'ṣ', 's'), 'ạ', 'a'), 'ả', 'a'), 'ắ', 'a'), 'ệ', 'e'), 'ở', 'o'), 'ủ', 'u'), '­', ''), ' ', ' '), '﻿', ''), '‎', ''), trans_list, max_score, rel_importance
FROM ende.simple_translation;

VACUUM;
PRAGMA integrity_check;
-- @CORE-END@

DETACH DATABASE deen;
DETACH DATABASE ende;
