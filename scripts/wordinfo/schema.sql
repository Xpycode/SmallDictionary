-- WordInfo v2. Enable foreign keys on every writer connection.
-- Use NFC headwords on both sides of the binary key. Never fold case or accents.
PRAGMA foreign_keys = ON;
PRAGMA user_version = 2;

-- Builder records dictionary_sha256 and source-specific versions, hashes and notices.
CREATE TABLE metadata (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
) WITHOUT ROWID;

CREATE TABLE entry (
    id INTEGER PRIMARY KEY,
    lang TEXT NOT NULL CHECK (lang IN ('de','en')),
    headword TEXT NOT NULL CHECK (length(headword) > 0),
    pos TEXT CHECK (pos IN ('noun','verb','adj','adv')),
    article TEXT CHECK (article IS NULL OR
        (lang='de' AND pos IS 'noun' AND article IN ('der','die','das'))),
    -- The source page title is headword unless normalization changed it.
    grammar_title TEXT CHECK (grammar_title IS NULL OR (pos IS NOT NULL AND length(grammar_title)>0)),
    UNIQUE (lang, headword)
);

-- Store German lists once. English relations are relative to the queried sense,
-- so share a list only when gloss and all member relations are identical.
CREATE TABLE meaning (
    id INTEGER PRIMARY KEY,
    gloss TEXT
);

CREATE TABLE entry_group (
    entry_id INTEGER REFERENCES entry,
    position INTEGER CHECK (typeof(position) = 'integer' AND position BETWEEN 1 AND 6),
    meaning_id INTEGER NOT NULL REFERENCES meaning,
    PRIMARY KEY (entry_id, position),
    UNIQUE (entry_id, meaning_id)
) WITHOUT ROWID;

CREATE TABLE term (
    meaning_id INTEGER REFERENCES meaning,
    position INTEGER CHECK (typeof(position) = 'integer' AND position > 0),
    text TEXT NOT NULL CHECK (length(text) > 0),
    tag TEXT,
    relation TEXT NOT NULL CHECK (relation IN ('synonym','similar','opposite')),
    PRIMARY KEY (meaning_id, position)
) WITHOUT ROWID;

CREATE TABLE origin (
    entry_id INTEGER REFERENCES entry,
    position INTEGER CHECK (typeof(position) = 'integer' AND position > 0),
    text TEXT NOT NULL CHECK (length(text) > 0),
    source_title TEXT NOT NULL CHECK (length(source_title) > 0),
    PRIMARY KEY (entry_id, position)
) WITHOUT ROWID;

-- Order explicitly by group_position, term_position or by position for origins.
-- Retain original positions as IDs even where excluding self leaves gaps.
CREATE VIEW word_terms AS
SELECT e.lang, e.headword, g.position AS group_position, m.gloss,
       t.position AS term_position, t.text, t.tag, t.relation
FROM entry e JOIN entry_group g ON g.entry_id = e.id
JOIN meaning m ON m.id = g.meaning_id
JOIN term t ON t.meaning_id = m.id
WHERE t.text <> e.headword;

CREATE VIEW word_origins AS
SELECT e.lang, e.headword, o.position, o.text, o.source_title
FROM entry e JOIN origin o ON o.entry_id = e.id;
