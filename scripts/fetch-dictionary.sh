#!/usr/bin/env bash
# fetch-dictionary.sh -- download the two WikDict source databases and build the
# merged app database at 01_Project/SmallDictionary/Resources/Dictionary.sqlite3.
#
# Idempotent: safe to rerun; the output database is rebuilt from scratch each time.
# Prerequisites: curl, sqlite3 (see scripts/README.md).
#
# Data: CC-BY-SA 4.0, from https://wikdict.com/ (Wiktionary-derived).
# Attribution ships in the app's About UI.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT"

URL_DE="https://download.wikdict.com/dictionaries/sqlite/2/de-en.sqlite3"
URL_EN="https://download.wikdict.com/dictionaries/sqlite/2/en-de.sqlite3"
OUT="01_Project/SmallDictionary/Resources/Dictionary.sqlite3"
SQL_TEMPLATE="scripts/build-dictionary.sql"

# Row counts of the source data this pipeline was verified against (2025 WikDict
# sqlite/2 dumps). A mismatch is a WARNING, not an error: WikDict may have
# published newer data. The de+en sum is always checked exactly.
EXPECTED_DE_ROWS=147113
EXPECTED_EN_ROWS=128436

# --- download into a temp dir -------------------------------------------------
WORK="$(mktemp -d "${TMPDIR:-/tmp}/smdict.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "Downloading WikDict databases..."
curl -fsSL --retry 3 -o "$WORK/de-en.sqlite3" "$URL_DE"
curl -fsSL --retry 3 -o "$WORK/en-de.sqlite3" "$URL_EN"

size_of() { stat -f %z "$1"; }
DE_BYTES="$(size_of "$WORK/de-en.sqlite3")"
EN_BYTES="$(size_of "$WORK/en-de.sqlite3")"

DE_ROWS="$(sqlite3 "$WORK/de-en.sqlite3" 'SELECT count(*) FROM simple_translation;')"
EN_ROWS="$(sqlite3 "$WORK/en-de.sqlite3" 'SELECT count(*) FROM simple_translation;')"
if [ "$DE_ROWS" -eq 0 ] || [ "$EN_ROWS" -eq 0 ]; then
  echo "ERROR: a source database has 0 rows in simple_translation" >&2
  exit 1
fi

# --- build the merged database ------------------------------------------------
mkdir -p "$(dirname "$OUT")"
STAGED="$(mktemp "$(dirname "$OUT")/.Dictionary.sqlite3.XXXXXX")"
trap 'rm -rf "$WORK"; rm -f "$STAGED" "$STAGED-journal"' EXIT

BUILD_SQL="$WORK/build.sql"
sed -e "s|@DE_DB@|$WORK/de-en.sqlite3|g" \
    -e "s|@EN_DB@|$WORK/en-de.sqlite3|g" \
    "$SQL_TEMPLATE" > "$BUILD_SQL"

echo "Building $OUT ..."
INTEGRITY="$(sqlite3 -bail "$STAGED" < "$BUILD_SQL")"
if [ "$INTEGRITY" != "ok" ]; then
  echo "ERROR: integrity_check failed: $INTEGRITY" >&2
  exit 1
fi

TOTAL_ROWS="$(sqlite3 "$STAGED" 'SELECT count(*) FROM lookup;')"
DE_OUT_ROWS="$(sqlite3 "$STAGED" "SELECT count(*) FROM lookup WHERE lang = 'de';")"
EN_OUT_ROWS="$(sqlite3 "$STAGED" "SELECT count(*) FROM lookup WHERE lang = 'en';")"

if [ "$TOTAL_ROWS" -ne "$((DE_ROWS + EN_ROWS))" ]; then
  echo "ERROR: imported $TOTAL_ROWS rows but sources had $((DE_ROWS + EN_ROWS))" >&2
  exit 1
fi
if [ "$DE_OUT_ROWS" -ne "$DE_ROWS" ] || [ "$EN_OUT_ROWS" -ne "$EN_ROWS" ]; then
  echo "ERROR: per-language row counts don't match the sources ($DE_OUT_ROWS/$DE_ROWS, $EN_OUT_ROWS/$EN_ROWS)" >&2
  exit 1
fi
if [ "$DE_ROWS" -ne "$EXPECTED_DE_ROWS" ] || [ "$EN_ROWS" -ne "$EXPECTED_EN_ROWS" ]; then
  echo "WARNING: source row counts changed since this pipeline was verified" >&2
  echo "  expected de=$EXPECTED_DE_ROWS en=$EXPECTED_EN_ROWS, got de=$DE_ROWS en=$EN_ROWS" >&2
fi

# --- summary ------------------------------------------------------------------
sqlite3 -bail "$STAGED" < scripts/dictionary-corrections.sql
[ "$(sqlite3 "$STAGED" 'PRAGMA integrity_check;')" = "ok" ]
chmod 644 "$STAGED"
mv -f "$STAGED" "$OUT"
OUT_BYTES="$(size_of "$OUT")"
mb() { awk -v b="$1" 'BEGIN { printf "%.1f", b / 1048576 }'; }
cat <<EOF
Done. $OUT
  downloaded : de-en $(mb "$DE_BYTES") MB, en-de $(mb "$EN_BYTES") MB
  source rows: de $DE_ROWS + en $EN_ROWS = $((DE_ROWS + EN_ROWS))
  imported rows: de $DE_OUT_ROWS + en $EN_OUT_ROWS = $TOTAL_ROWS
  db size    : $(mb "$OUT_BYTES") MB (after VACUUM)
  integrity  : ok
EOF
