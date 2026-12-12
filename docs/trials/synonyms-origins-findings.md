# Findings — offline synonyms and origins data trial

Trial run 2026-12-11 per [runbook](synonyms-origins-trial.md). Development-time only; no app,
UI or translation-database change. Raw reports and filtered databases: `04_Exports/DataTrial/`
(gitignored). Scripts: `scripts/trial/`.

## Recommendation

| Role | Recommended source | Sample coverage | Filtered offline size |
|---|---|---|---|
| German synonyms | **OpenThesaurus** (choose CC BY-SA 4.0 option) | 16/20 | ~11 MB with English synonyms, normalized |
| English synonyms + opposites | **Open English WordNet 2024** (CC BY 4.0) | 19/20 entries, 16 with synonyms | (included above) |
| English word origins | **English Wiktionary via Kaikki** (CC BY-SA 4.0) | 19/20 | ~21 MB for both languages, cleaned |
| German word origins | **English Wiktionary via Kaikki** — explanations in English | 19/20 | (included above) |
| German origins in German | German Wiktionary via Kaikki — **defer** to an optional later mode | 19/20 | +~8.5 M chars |

Estimated app data after adding both: 24 MB (current bundle) + ~11 MB + ~21 MB ≈ **56 MB uncompressed**,
roughly +13 MB in a compressed download. All lookups stay offline.

## Download footprint (development time only)

Compressed Kaikki extracts exist, so the trial transferred ≈ 0.96 GB instead of ≈ 4.9 GB, streamed
and filtered without storing raw JSONL. Snapshots: OpenThesaurus 2026-12-10, OEWN 2024 edition,
Kaikki en-wikt 2026-10-30, Kaikki de-wikt 2026-12-11. SHA-256 recorded in `04_Exports/DataTrial/`.

## Synonyms

**OpenThesaurus (German).** Meaning groups are explicit and useful (Bank → bench vs. financial
institution; Schloss → palace / lock mechanism / bolt). Register and region labels such as
`(ugs.)`, `(österr.)` and `(fachspr.)` are present and worth displaying. Gaps:
- No opposites in the text export.
- No inflected forms: `ging` and `Häuser` miss. Map to the base word with the Wiktionary
  `form_of` data from the origin source before lookup.
- Groups are unlabeled. For common words, such as `schön` with 13 groups, the user sees
  lists without a meaning heading. Show a cap or order by group size.
- Misses on the sample: ging, Häuser, Handschuh, Donaudampfschiff (expected).
- 53,495 of 147,113 German bundle headwords have at least one group.

**Open English WordNet (English).** Senses with definitions and explicit opposites (light ≠ heavy/dark,
quickly ≠ slowly, child ≠ parent). Irregular forms resolve (ran → run, children → child,
better → good/well). Gaps:
- Too many senses for common words (run 57, better 50, including `better` = “someone who bets”).
  Cap at about 6 senses, ordered by WordNet sense order.
- Adjective synonyms are mostly stored as “similar” links, not shared groups: **beautiful has
  no synonyms**, only “≠ ugly”. Include `similar` relations for adjectives before shipping.
- Some members are technical (Canis familiaris) or offensive slang (dog → frump). Consider filtering.
- 56,116 of 128,436 English bundle headwords have an entry.

**Size.** Naive per-word storage: 26.4 MB. Normalized (German groups stored once, English ≤ 6 senses,
no definitions): **11.3 MB**, 5.1 MB gzip. English definitions would add ~3.8 MB if shown as sense labels.

## Origins (etymology)

**English Wiktionary, English words.** Readable, numbered separate origins (bank ×4, spring ×2,
light, set); uncertainty is stated in plain words (dog “of uncertain origin”, OK “origin disputed”,
quiz “of unknown origin”). Gaps:
- 16,160 entries (≈13%) begin with an “Etymology tree” dump of ancestor lines. **Fixed in the trial**:
  cut after the line naming the headword (for example, `English house`); 0 entries lost.
- Inflected lookup can pick an unrelated lemma: `ran` → `rin` (Japanese unit) as well as `run`.
  Restrict lemma fallback to lemmas in the bundled dictionary, ordered by importance.
- Origins are per etymology, not per sense; the UI cannot reliably match “bank (river)” to its
  origin without extra work. Show all numbered origins with a short first line each.
- 65,833 of 128,436 English bundle headwords have an origin.

**English Wiktionary, German words (explained in English).** Cleanest of the three. Separate origins
numbered correctly (Bank ×2, Kiefer ×2); compounds explained (Fernweh = fern + Weh, “far pain”);
folk etymology and uncertainty preserved (Maulwurf, Schmetterling). Minor remnants: `[Term?]`
placeholders and a duplicated “Cognates Cognate with” heading; both removed by cleanup.
49,863 of 147,113 German bundle headwords have an origin.

**German Wiktionary, German words (explained in German).** Same sample coverage and higher
headword coverage (72,905), natural German prose. Not recommended yet:
- `^(→ goh)` link markers throughout (strippable).
- Separate origins are not numbered (both Bank origins labelled 1), so they cannot be grouped.
- Duplicate texts (Gift twice).
- `besser` falls back to `gut` and shows an unrelated history.
- Denser scholarly style with abbreviations (alts., mndl., nndl.).

**Size.** Recommended pair (en-wikt English + German words), cleaned: **21.3 MB**, 8.1 MB gzip.
Capping texts at 500 characters saves under 2 MB, because the median text is only 42 characters.
All three sources together: 41.6 MB.

## Licences and attribution (verify exact wording at build-pipeline time)

- OpenThesaurus: dual LGPL 2.1 / CC BY-SA 4.0; choose **CC BY-SA 4.0**, consistent with WikDict.
  Credit openthesaurus.de and Daniel Naber.
- Open English WordNet: **CC BY 4.0**; credit the Open English WordNet project, 2024 edition.
- Wiktionary via Kaikki/Wiktextract: Wiktionary text is **CC BY-SA 4.0** (with GFDL dual licensing
  for older text); credit Wiktionary contributors and Kaikki.org (Tatu Ylonen, Wiktextract).
- All belong in the About UI alongside the existing WikDict credit. Share-alike applies to the
  derived databases, not to the app code.

## Side observation

OpenThesaurus lists `Krankenkassa (österr.)` as a synonym of Krankenkasse. That supports the open
Inbox item “health maintenance organization → Krankenkassa”: it is an Austrian regional form,
not a typo.

## Decisions for the user

1. Accept the recommended sources and the ≈ +32 MB app-data growth? Alternatives: synonyms only
   (+11 MB) or origins only (+21 MB).
2. German origins in English for now, German-language explanations later as an option?
3. Then: design the Translations / Synonyms / Origins UI, followed by a build-time data script
   that includes the cleanup rules above.
