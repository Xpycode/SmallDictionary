-- Local editorial additions to WikDict. Keep upstream senses and their order.
BEGIN;
CREATE TEMP TABLE correction (
    lang TEXT, headword TEXT, translation TEXT, PRIMARY KEY (lang, headword)
);
INSERT INTO correction VALUES
    ('de', 'Ausfall', 'outage'),       -- interruption of a service
    ('en', 'outage', 'Ausfall'),
    ('en', 'brolly', 'Regenschirm'),   -- British informal
    ('de', 'Regenschirm', 'brolly');

-- These four headwords have ASCII spellings, so lower() is their folded key.
UPDATE lookup AS l
SET trans_list = c.translation || ' | ' || l.trans_list
FROM correction AS c
WHERE l.fold = lower(c.headword) AND l.lang = c.lang AND l.written_rep = c.headword
  AND instr('|' || replace(l.trans_list, ' | ', '|') || '|', '|' || c.translation || '|') = 0;

INSERT INTO lookup (lang, written_rep, fold, trans_list)
SELECT c.lang, c.headword, lower(c.headword), c.translation FROM correction AS c
WHERE NOT EXISTS (
    SELECT 1 FROM lookup AS l WHERE l.fold = lower(c.headword)
      AND l.lang = c.lang AND l.written_rep = c.headword
);
DROP TABLE correction;
COMMIT;
