#!/usr/bin/env bash
# make-fixture.sh -- build the tiny committed test fixture at
# 01_Project/SmallDictionaryTests/Fixtures/fixture.sqlite3 (~50 rows).
#
# The fixture has the IDENTICAL schema and fold expression as the real dictionary
# database: the @CORE-BEGIN@..@CORE-END@ block of scripts/build-dictionary.sql is
# reused verbatim. Instead of the full WikDict downloads, two miniature source
# databases are built first (same simple_translation shape) containing the
# curated headwords below plus a deterministic slice of ordinary rows.
#
# Idempotent: safe to rerun; the fixture is rebuilt from scratch each time.
# Prerequisites: curl, sqlite3 (see scripts/README.md).
#
# Set WIKDICT_DE / WIKDICT_EN to reuse local copies of the source databases
# instead of downloading them (e.g. a warm download cache).
#
# NOTE: the fixture is committed to the repo; the root .gitignore carries an
# explicit exception for it (01_Project/SmallDictionaryTests/Fixtures/fixture.sqlite3).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"

URL_DE="https://download.wikdict.com/dictionaries/sqlite/2/de-en.sqlite3"
URL_EN="https://download.wikdict.com/dictionaries/sqlite/2/en-de.sqlite3"
FIXTURE="01_Project/SmallDictionaryTests/Fixtures/fixture.sqlite3"
SQL_TEMPLATE="scripts/build-dictionary.sql"

# Curated rows so tests can rely on specific headwords (de headwords come from
# de-en, en headwords from en-de). 'zu Hause' is a real multi-word headword.
CURATED_DE="Haus,Straße,häuslich,über,beherbergen,Bauernhaus,zu Hause,nach Hause"
CURATED_EN="house,home"
# Deterministic filler: first N rows (by written_rep) with a non-empty trans_list.
FILLER_ROWS=18

fail() { echo "ERROR: $*" >&2; exit 1; }

# --- obtain the source databases ----------------------------------------------
WORK="$(mktemp -d "${TMPDIR:-/tmp}/smfixture.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# absolute path of a file that must exist
abspath() { local f; f="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"; [ -f "$f" ] || fail "not a file: $1"; echo "$f"; }

if [ -n "${WIKDICT_DE:-}" ] && [ -n "${WIKDICT_EN:-}" ]; then
  DE_SRC="$(abspath "$WIKDICT_DE")"; EN_SRC="$(abspath "$WIKDICT_EN")"
  echo "Using local source databases: $DE_SRC, $EN_SRC"
else
  echo "Downloading WikDict databases..."
  curl -fsSL --retry 3 -o "$WORK/de-en.sqlite3" "$URL_DE"
  curl -fsSL --retry 3 -o "$WORK/en-de.sqlite3" "$URL_EN"
  DE_SRC="$WORK/de-en.sqlite3"; EN_SRC="$WORK/en-de.sqlite3"
fi

# --- build miniature source databases (same simple_translation shape) ---------
# de list, expanded into a quoted SQL list
de_list="$(echo "$CURATED_DE" | tr ',' '\n' | sed "s/'/''/g" | sed "s/^/'/" | sed "s/$/'/" | paste -sd, -)"
en_list="$(echo "$CURATED_EN" | tr ',' '\n' | sed "s/'/''/g" | sed "s/^/'/" | sed "s/$/'/" | paste -sd, -)"

sqlite3 "$WORK/mini-de.sqlite3" <<EOF
ATTACH DATABASE '$DE_SRC' AS src;
CREATE TABLE simple_translation (written_rep TEXT, trans_list TEXT, max_score REAL, rel_importance REAL);
INSERT INTO simple_translation
  SELECT * FROM src.simple_translation WHERE written_rep IN ($de_list);
INSERT INTO simple_translation
  SELECT * FROM (SELECT * FROM src.simple_translation
                 WHERE trans_list IS NOT NULL AND trans_list != ''
                   AND written_rep NOT IN ($de_list)
                 ORDER BY written_rep LIMIT $FILLER_ROWS);
SELECT 'mini-de rows', count(*) FROM simple_translation;
EOF
sqlite3 "$WORK/mini-en.sqlite3" <<EOF
ATTACH DATABASE '$EN_SRC' AS src;
CREATE TABLE simple_translation (written_rep TEXT, trans_list TEXT, max_score REAL, rel_importance REAL);
INSERT INTO simple_translation
  SELECT * FROM src.simple_translation WHERE written_rep IN ($en_list);
INSERT INTO simple_translation
  SELECT * FROM (SELECT * FROM src.simple_translation
                 WHERE trans_list IS NOT NULL AND trans_list != ''
                   AND written_rep NOT IN ($en_list)
                 ORDER BY written_rep LIMIT $FILLER_ROWS);
SELECT 'mini-en rows', count(*) FROM simple_translation;
EOF

# --- build the fixture with the SAME core SQL as the real database ------------
# Everything between @CORE-BEGIN@ and @CORE-END@ in build-dictionary.sql is
# schema + fold + import logic; only the ATTACH lines differ.
CORE_SQL="$WORK/core.sql"
awk '/^-- @CORE-BEGIN@/{f=1; next} /^-- @CORE-END@/{f=0} f' "$SQL_TEMPLATE" > "$CORE_SQL"
grep -q 'CREATE TABLE lookup' "$CORE_SQL" || fail "could not extract core SQL from $SQL_TEMPLATE"

mkdir -p "$(dirname "$FIXTURE")"
rm -f "$FIXTURE" "$FIXTURE-wal" "$FIXTURE-shm"

echo "Building $FIXTURE ..."
INTEGRITY="$(sqlite3 -bail "$FIXTURE" <<EOF
ATTACH DATABASE '$WORK/mini-de.sqlite3' AS deen;
ATTACH DATABASE '$WORK/mini-en.sqlite3' AS ende;
.read $CORE_SQL
EOF
)"
[ "$INTEGRITY" = "ok" ] || fail "integrity_check returned: $INTEGRITY"

# --- verification (the script fails if any check fails) -----------------------
q() { sqlite3 "$FIXTURE" "$1"; }

[ "$(q "SELECT count(*) FROM lookup;")" -ge 20 ] || fail "fixture suspiciously small"
[ "$(q "SELECT fold FROM lookup WHERE lang='de' AND written_rep='Straße';")" = "strasse" ] \
  || fail "fold('Straße') != 'strasse'"
[ "$(q "SELECT written_rep FROM lookup WHERE lang='de' AND fold='strasse';")" = "Straße" ] \
  || fail "exact match fold='strasse' does not return Straße"
[ "$(q "SELECT count(*) FROM lookup WHERE lang='de' AND fold >= 'hau' AND fold < 'hau' || char(255) AND written_rep='Haus';")" -ge 1 ] \
  || fail "prefix query on 'hau' does not return Haus"
[ "$(q "SELECT count(*) FROM lookup WHERE lang='en' AND written_rep='house';")" -ge 1 ] \
  || fail "en headword 'house' is missing"
q "SELECT trans_list FROM lookup WHERE lang='en' AND written_rep='house';" | grep -q 'Haus' \
  || fail "en 'house' trans_list does not contain 'Haus'"
[ "$(q "SELECT fold FROM lookup WHERE lang='de' AND written_rep='über';")" = "uber" ] \
  || fail "fold('über') != 'uber'"
[ "$(q "SELECT count(*) FROM lookup WHERE written_rep LIKE '% %';")" -ge 1 ] \
  || fail "no multi-word headword in fixture"
[ "$(q "SELECT count(*) FROM lookup WHERE written_rep IN ('Bauernhaus','zu Hause','häuslich','beherbergen','home');")" = 5 ] \
  || fail "a curated headword is missing"

FIXTURE_BYTES="$(stat -f %z "$FIXTURE")"
[ "$FIXTURE_BYTES" -lt 102400 ] || fail "fixture is $FIXTURE_BYTES bytes (must stay < 100 KB)"

# --- summary -------------------------------------------------------------------
cat <<EOF
Done. $FIXTURE
  rows      : $(q 'SELECT count(*) FROM lookup;') ($(q "SELECT count(*) FROM lookup WHERE lang='de';") de + $(q "SELECT count(*) FROM lookup WHERE lang='en';") en)
  size      : $FIXTURE_BYTES bytes
  integrity : $INTEGRITY
  verified  : fold('Straße')='strasse'; fold='strasse' -> Straße; prefix 'hau' -> Haus; en 'house' -> trans 'Haus | beherbergen | ...'; fold('über')='uber'; multi-word headwords present
EOF
