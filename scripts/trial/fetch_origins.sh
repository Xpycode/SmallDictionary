#!/usr/bin/env bash
# Trial tooling (docs/trials/synonyms-origins-trial.md): stream compressed Kaikki extracts
# through filter_kaikki.py into small SQLite files. Raw JSONL is never written to disk.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
W="$ROOT/04_Exports/DataTrial"
S="$ROOT/scripts/trial/filter_kaikki.py"
mkdir -p "$W"

run() { # url name edition lang
  rm -f "$W/kaikki-$2.sqlite3" "$W/$2.log"
  curl -sSfL "$1" | tee >(shasum -a 256 > "$W/$2.gz.sha256") | gunzip \
    | python3 -I "$S" "$W/kaikki-$2.sqlite3" "$3" "$4" 2> "$W/$2.log"
  echo "$2 exit=${PIPESTATUS[*]}" >> "$W/$2.log"
}

run https://kaikki.org/dictionary/German/kaikki.org-dictionary-German.jsonl.gz enwikt-de en-wikt de &
run https://kaikki.org/dewiktionary/Deutsch/kaikki.org-dictionary-Deutsch.jsonl.gz dewikt-de de-wikt de &
run https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz enwikt-en en-wikt en &
wait
cat "$W"/*.log
ls -la "$W"
