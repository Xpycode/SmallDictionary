# Offline word data verification — 2026-12-12

**Approved and installed on 2026-12-12.** The third build passed the revised 50 MB / 20 MB gzip limits and matched the two earlier candidates.

Both initial offline builds passed integrity, foreign keys, schema version,
stored coverage and sample checks. Both exited 1 at the size check before installing.
Their reports matched byte for byte. SHA-256 of both indexed candidates was
`5b00b446f223657551c6add04c1ae3b558bb02dabe8cab31c468a268419a58e0`.
The original Dictionary.sqlite3 still matches the [manifest](../../scripts/wordinfo/sources.json).

## Sources and coverage

One [English Wiktionary raw extract](https://kaikki.org/dictionary/rawdata.html)
from 2026-10-30, 3,082,476,978 compressed bytes, filtered to 344,184 German and
1,064,215 English records with etymologies or form links. Compared with the trial's
per-language files, the distinct normalized headword, origin number and cleaned text
tuples for bundled keys matched exactly (50,939 German and 73,210 English, including
empty cleanup results). Three English keys had trees alone and no prose to display.
OpenThesaurus ZIP and OEWN XML came from the pinned trial archives.

| Language | Exact keys | With terms (via lemma) | With origins (via lemma) | Neither |
|---|---:|---:|---:|---:|
| German | 147,113 | 55,745 (2,245) | 52,886 (3,023) | 71,717 |
| English | 128,436 | 43,369 (1,112) | 68,197 (2,367) | 51,076 |

Bank retains separate seating and financial groups and two origins. Fernweh explains
the compound in English. Beautiful has similar adjectives and the opposite ugly.
Light retains heavy and dark as explicit opposites. Dog preserves uncertainty.
Rode resolves to six verb senses of ride. No new translation keys were introduced.

## Size decision G1

| Measurement | Indexed bytes | gzip bytes |
|---|---:|---:|
| Approved approximate estimate | 32,000,000 | 13,000,000 |
| Full candidate | 41,467,904 | 16,783,155 |
| Diagnostic copy with glosses cleared | 39,026,688 | 15,600,020 |
| Diagnostic copy with glosses and similar terms removed | 38,043,648 | 15,236,828 |

Diagnostic measurements used disposable in-memory copies and VACUUM. They are estimates,
not alternative deliverables. Indexes, relationships, lemma coverage and attribution survive
in the full build. The initial 10% allowance blocked promotion. The user approved keeping all content.
The new limits are recorded in [D-0012](../decisions.md).
Gzip measures the database alone. Actual packaged download size is still unknown.

## Sample

Each pair counts groups / origins. Trial counts synonym-bearing senses before the cap.
The app counts at most six useful groups, including explicit opposites and adjective links.
Absent exact keys are intentionally unavailable even when a source has data.

| Language | Word | Trial | Candidate |
|---|---|---|---|
| en | bank | 6/4 | 6/4 |
| en | run | 36/1 | 6/1 |
| en | light | 27/5 | 6/5 |
| en | set | 31/5 | 6/5 |
| en | spring | 7/2 | 6/2 |
| en | house | 5/3 | 5/3 |
| en | maintenance | 4/1 | 4/1 |
| en | beautiful | 0/1 | 2/1 |
| en | quickly | 3/1 | 3/1 |
| en | ran | 26/3 | 0/0 (no exact translation key) |
| en | children | 3/1 | 0/0 (no exact translation key) |
| en | better | 28/4 | 6/4 |
| en | toothbrush | 1/1 | 1/1 |
| en | firefighter | 1/1 | 1/1 |
| en | kindergarten | 0/1 | 0/1 |
| en | angst | 0/1 | 0/1 |
| en | dog | 7/2 | 6/2 |
| en | OK | 3/2 | 3/2 |
| en | quiz | 1/1 | 1/1 |
| en | maintenancee | 0/0 | 0/0 (no exact translation key) |
| de | Bank | 2/2 | 2/2 |
| de | Schloss | 3/1 | 3/1 |
| de | Kiefer | 3/2 | 3/2 |
| de | Gift | 2/1 | 2/1 |
| de | Haus | 5/1 | 5/1 |
| de | schön | 13/1 | 6/1 |
| de | schnell | 2/1 | 2/1 |
| de | ging | 0/1 | 0/0 (no exact translation key) |
| de | Häuser | 0/1 | 0/0 (no exact translation key) |
| de | besser | 6/1 | 6/1 |
| de | Handschuh | 0/1 | 0/1 |
| de | Krankenkasse | 1/1 | 1/1 |
| de | Kühlschrank | 1/1 | 1/1 |
| de | Donaudampfschiff | 0/0 | 0/0 (no exact translation key) |
| de | Kindergarten | 1/1 | 1/1 |
| de | Fernweh | 1/1 | 1/1 |
| de | Zeitgeist | 2/1 | 2/1 |
| de | Maulwurf | 2/1 | 2/1 |
| de | Schmetterling | 2/1 | 2/1 |
| de | Computer | 1/1 | 1/1 |
