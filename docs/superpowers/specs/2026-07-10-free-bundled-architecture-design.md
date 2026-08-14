# Palabra — Free, fully-bundled architecture (design)

> Status: **design** (2026-07-10), **built 2026-08-14 with the amendments below.**
> Approved in principle by owner.
> Supersedes README build-order step 3 ("LLM proxy") and closes the cost question.
> See [`../../DECISIONS.md`](../../DECISIONS.md), [`../../DATA_MODEL.md`](../../DATA_MODEL.md),
> [`../../PROJECT_BRIEF.md`](../../PROJECT_BRIEF.md).

> **Amendments (2026-08-14).** The design is kept as written; where the build departed from
> it, the amendment is marked inline in the affected section. Four of them:
> **§5/§7** — the runtime half of PDF import is **cut**, and `seed_inbox.tsv` is not shipped;
> **§8.1** — "new-card rate is self-regulating" now has a second regulator;
> **§8.3/§8.5** — listening ships opt-in at weight 0, and MC distractors come from the bundle;
> **§13** — every open input is closed. The full reasoning for each lives in `DECISIONS.md`
> under 2026-08-14.

## 1. Goal

Ship Palabra with **zero recurring cost and no servers**. Everything the app needs at
runtime lives inside the app bundle. No LLM proxy, no sync service, no accounts, no cloud —
the app is fully offline and free to run forever. The only cost is one-time developer effort
to build the bundled content.

This resolves the single paid item in the original concept: the **live LLM enrichment
proxy**. Instead of enriching each captured word via a paid API at runtime, we pre-build a
reference dictionary from open data (once, at dev time) and bundle it. Runtime enrichment
becomes an offline lookup.

## 2. Locked decisions

1. **Audience — growth product, but no server now.** Free today on a bundled dictionary. A
   future paid "live enrichment" premium is kept *possible* via an interface seam, but **no
   server or remote provider is built** in this design.
2. **Default content — reference dictionary + PDF words.** Bundle a Spanish reference
   dictionary (the offline enrichment engine) **plus** the owner's PDF-extracted words as a
   ready-made starting Inbox.
3. **Gloss language — Russian first, language is a parameter.** First bundle is es→ru
   (owner is the first user). The pipeline and schema are language-agnostic; more language
   bundles can be added later without a rewrite.
4. **Enrichment source — hybrid (open data + dev-time LLM gap-fill).** Core is open data;
   an optional second dev-time pass uses an LLM only to fill gaps. **All output is baked into
   the bundle — the runtime never calls an LLM.** v1 ships pure open data; the gap-fill pass
   is a follow-up.
5. **Grading — derived from the test result, not self-rated.** The user just answers; the app
   derives the FSRS grade from correctness + speed (Section 8). No Anki-style self-assessment
   button as the primary path.
6. **Review methods — full set + modes.** MVP includes multiple-choice recognition/production,
   typed production, cloze, listening, and conjugation drills, with a **mode selector** and a
   default **mix mode** (Section 8).

## 3. Runtime architecture

On-device only. No network required for any core function.

Two databases:

- **`dictionary.sqlite`** — read-only asset shipped inside the app bundle. The reference
  dictionary (the "enrichment engine"). Never written to at runtime.
- **User Drift/SQLite DB** — read-write. Holds `LearningUnit`, `Source`, `ReviewLog`, and any
  user edits. This is the existing local-first store from `DATA_MODEL.md`.

Enrichment is hidden behind one interface so the free path and a possible future premium path
share a seam:

```dart
abstract class EnrichmentProvider {
  Future<LemmaEnrichment?> lookup(String word, {required String lang, required String glossLang});
}

// The ONLY implementation we build. Reads dictionary.sqlite. Free, offline.
class LocalDictionaryProvider implements EnrichmentProvider { ... }

// NOT built in this design — an empty seam only, so a future premium can slot in
// without rewriting the core. No server, no code, no runtime LLM.
// class RemoteLlmProvider implements EnrichmentProvider { ... }
```

Lookup flow:

1. User captures a word (typing, or via PDF import).
2. `LocalDictionaryProvider.lookup()` searches `dictionary.sqlite`.
3. **Hit** → return enrichment (senses, gloss, IPA, examples, conjugation) instantly, offline.
4. **Miss** → the user enters their own translation manually. Graceful degradation; no cost,
   no network.

## 4. Bundled ↔ user database relationship

`dictionary.sqlite` is purely a **lookup source**, not the live store. When a word is actually
captured / promoted, the relevant `Lemma` / `Sense` / `ExampleSentence` / `ConjugationForm`
rows are **copied** from the bundled DB into the user DB.

Why copy-on-capture (not cross-DB references):

- Keeps the existing single-DB `Lemma → Sense → LearningUnit → Source` model intact; all FKs
  stay local to the user DB.
- User data is self-contained → sync-ready later (matches the sync-readiness section of
  `DATA_MODEL.md`).
- The bundled dictionary can be replaced by a newer version without touching user data.

## 5. Dictionary pack (bundled content)

Contents (subset of the `DATA_MODEL.md` reference tables):

- `Lemma` (with `frequency_rank`), `Sense` (es→ru `gloss`, `definition`), `ExampleSentence`,
  IPA, `ConjugationForm`, common `Phrase` entries.

Scale for v1: **no fixed target — driven by the vocabulary of the owner's PDFs.** Every lemma
extracted from the source PDFs is enriched from open data and bundled; the pack is as large as
the PDF vocabulary requires (owner's call: "however many come out of the PDFs"). Broader
frequency-based coverage can be added to later bundle versions if offline enrichment of
out-of-PDF words becomes desirable.

Sources (all open, free, redistributable):

- **kaikki.org / Wiktextract** (machine-readable Wiktionary dump, Spanish entries with Russian
  translations) — senses, glosses, IPA, examples.
- **Frequency list** (e.g. an OpenSubtitles-derived Spanish frequency list) — `frequency_rank`.
- **Conjugation** — generated algorithmically (Spanish conjugation rules + an irregular-verb
  table). No LLM needed; deterministic.

Licensing: Wiktionary-derived data is **CC BY-SA** → the app must show an attribution screen
and preserve share-alike terms. The build tool records source + license in the pack manifest.

> **AS BUILT — bundle v2, 2026-08-13** (`meta.bundle_version = 2`, 1,413,120 bytes ≈ 1.35 MB).
> Read these from `meta`, not from here, if they matter:
>
> | | |
> | --- | --- |
> | lemmas / senses | 2920 / 5272 — 121 senses ship with an empty gloss and are skipped on import |
> | conjugation forms | 2850 across 475 verbs (485 verb lemmas exist) |
> | example sentences | 512 on 494 senses / 360 lemmas; 498 translated; 352 with a blank |
> | gender | 1695 lemmas (868 m · 807 f · 20 common), 1004 cross-checked |
> | IPA | 1438 lemmas |
> | provenance | 2716 open-data · 204 ai-filled |
>
> Three departures from this section. **(a) The frequency list is not OpenSubtitles** — it is
> the owner's *Nuevo español en marcha* A1–A2 textbooks, which is why every UI string says
> «частых в учебниках A1–A2» and never «самых частых слов испанского» (`pizza` sits at rank
> 1500 here). **(b) There is no `phrase` table in the bundle**; the user DB has one but no open
> source filled it. **(c) Gender was added in v2** — for a Russian speaker learning Spanish it
> is one of the densest error classes and the column was permanently null.
>
> The whole artifact, including the 204 ai-filled senses and the conjugations we generated
> ourselves, is redistributed under **CC BY-SA 4.0** — see
> [`../../legal/BUNDLE_LICENSE.md`](../../legal/BUNDLE_LICENSE.md). Attribution is satisfied
> **offline**: the licence text ships as an asset and source URIs are rendered as selectable
> text, never as tappable links.

## 6. Build pipeline — dictionary pack (dev-time tool, NOT shipped)

A standalone script (Python or Dart) that produces `dictionary.sqlite`. Reproducible and
re-runnable; lives in a `tools/` (or separate) location, never inside the app.

1. **Acquire** open data: download the kaikki es→ru extraction and a frequency list.
2. **Parse & normalize** into the Lemma/Sense/Example schema (POS, gender, IPA, glosses).
3. **Rank** — join the frequency list → set `frequency_rank`.
4. **Conjugate** — for verbs, generate conjugation forms algorithmically. MVP marks
   `presente` indicative as unit-eligible; other tenses stored as reference only.
5. **Restrict to PDF vocabulary** — keep the lemmas that appear in the owner's PDFs
   (Section 7), plus their senses/conjugations. (No fixed top-N; see Section 5.)
6. **(Pass 2, hybrid — optional/follow-up)** LLM gap-fill for entries with a missing gloss or
   example. Output is written into the pack and tagged `data_source = 'ai-filled'`. Still
   dev-time; **nothing runs at app runtime.**
7. **Emit** `dictionary.sqlite` + a manifest (version, language pair, row counts, source +
   license attribution).

v1 = stages 1–5 + 7 (pure open data). Stage 6 is a later quality pass on visible gaps.

## 7. PDF → starter Inbox (dev-time tool)

Implements the owner's original idea: hand over PDFs, extract words, ship them as a ready-made
starting Inbox. This is the MVP "PDF import" pipeline, run at dev time to produce a seed
rather than only at runtime.

**OCR is required (scope update).** The original design put OCR out of v1 scope, but **all
four source PDFs are image scans with no text layer** (`Nuevo español en marcha A1` libro +
cuaderno, `en marcha A2` libro + cuaderno; 435 pages total). So the **dev-time** seed pipeline
must OCR them. This is acceptable: OCR runs locally via Tesseract (Spanish), is free, needs no
server, and its output is baked into the bundle. **Runtime / in-app OCR remains out of scope.**

Pipeline:

1. **OCR** — render each PDF page to a 300dpi grayscale image (`pdftoppm`) and OCR with
   Tesseract `spa`. Output: one text file per book. (Tooling verified: `pdftoppm`, `tesseract`
   + `spa` traineddata installed locally.)
2. **Tokenize → lemmatize** — map surface forms back to lemmas (using the dictionary's
   lemma/form index + algorithmic verb forms).
3. **Filter** — drop stopwords, exercise-scaffolding/grammar-meta noise, and already-known
   words; dedupe. **The dictionary lookup also filters OCR noise**: only tokens that resolve
   to a real dictionary lemma survive, so OCR misreads are dropped automatically.
4. **Rank** by frequency.
5. **Enrich** each candidate from the dictionary pack → emit a seed list.

On first launch the seed list is loaded as **Inbox candidates** (`status = inbox`), never
directly into active SRS — the deck is not flooded. The owner triages them into `active` at
their own pace (consistent with the Inbox→Dictionary lifecycle in `DATA_MODEL.md`).

> **AMENDED 2026-08-14 — the dev-time pipeline shipped; the runtime import did not, and the
> seed file is not the seed.**
>
> 1. **The runtime PDF import is CUT** (reversing the 2026-06-26 scope decision). Stage 2
>    above — surface form → lemma — needs a form index at runtime, and the usable open ones
>    are **ODbL**, which would attach a second, incompatible share-alike obligation to an
>    artifact already bound by CC BY-SA. `pdfrx` also drags `http` and `url_launcher` into the
>    graph of an app whose headline claim is that it makes no network calls. And decisively:
>    **the bundle was built from these four textbooks**, so importing them into the app returns
>    an almost empty list. Everything in this section that runs at dev time is unaffected and
>    was used to build the shipped bundle.
> 2. **`seed_inbox.tsv` is not a shipped asset.** All 2920 bundle lemmas carry `in_seed = 1`,
>    so the TSV duplicated the bundle — lossily, since its gloss column is a `;`-join (`ir`
>    reads «идти; ехать» where the bundle holds three senses). The first-run import reads the
>    **bundle** instead, after asking: «500 самых частых» / «Все 2920» / «Пока ничего».
>    Measured: 496 and 2799 importable lemmas respectively, since a lemma whose every gloss is
>    empty is skipped.

## 8. Review & testing subsystem

### 8.1 Scheduling — "hard words resurface more often" (FSRS)

Each `LearningUnit` carries FSRS state: **Stability (S)** (days until recall probability hits
the retention threshold — bigger S ⇒ longer interval), **Difficulty (D)** (intrinsic hardness;
higher D ⇒ S grows slower), and derived **Retrievability (R)** (predicted recall right now).

Each review produces a grade that updates S and D:

| Grade | Effect | Next appearance |
|-------|--------|-----------------|
| Again | S drops sharply, D rises (lapse) | minutes / same day |
| Hard  | S grows a little | soon |
| Good  | S grows normally | standard interval |
| Easy  | S jumps | far out |

So a word you keep forgetting has low S + high D ⇒ short intervals ⇒ **surfaces often**;
words you recall reliably stretch out to weeks/months. No manual "frequency" tuning.

Additional rules:

- **Leeches** — units with many lapses are flagged (not nagged forever). When surfaced they
  show their `Source` context (photo / audio / place) to re-anchor memory differently — the
  product's "emotional return."
- **New-card rate** — self-regulating: units enter SRS only when the owner promotes them from
  the Inbox. No forced daily influx; fits the "quiet archive" principle.

> **AMENDED 2026-08-14 — there is now a second regulator, and it was necessary.** "Promotion
> is the only tap" is true and still insufficient, because the sentence quietly assumes
> promotion is a **one-at-a-time act**. It is not: the first-run seed import puts 496 (or
> 2799) words in the Inbox, and a bulk promote is one gesture that would have made every one
> of them due tomorrow morning. So `dailyNewUnitLimit` (default 10) spreads promoted units
> over future days via `IntroductionScheduler`, and the review queue enforces the same budget
> a second time per day, since fresh units are due by *day* and a skipped day would otherwise
> pile them up.
>
> It only ever **reduces** influx, never creates it: no unit is ever introduced that the user
> did not promote, so the principle above is intact — the budget is a rate limit on the user's
> own decision, not a daily quota imposed on them. The second, separate knob
> `dailyReviewLimit` (40) caps *review-state* units in a session so that time away produces a
> normal session rather than a backlog counter. **The overdue count is never displayed.**

### 8.2 Grading — derived from the test result (decision #5)

The user just answers; the app derives the FSRS grade:

| Outcome | Derived grade |
|---------|---------------|
| Correct, fast | Good |
| Correct, slow / after a hint / on 2nd attempt | Hard |
| Incorrect / gave up / revealed | Again |

- **Default is 3-grade** (Again / Hard / Good). "Easy" is an optional explicit tap ("knew it
  cold"); FSRS runs fine with 3 grades.
- **Typo/accent tolerance** on typed answers: a missing accent or a single-character typo is
  counted as **Hard**, not **Again**.
- "Fast/slow" thresholds use `ReviewLog.duration_ms`; start with sane defaults, tune later.

### 8.3 Exercise types (all auto-gradable)

| Type | Prompt | Input |
|------|--------|-------|
| **MC recognition** (es→ru) | Spanish word + 4 meaning options | choose |
| **MC production** (ru→es) | meaning + 4 Spanish-word options | choose |
| **Typed production** (ru→es) | meaning | type the Spanish word |
| **Cloze** | example sentence with a blank | type / choose |
| **Listening** | audio (captured `Source` clip or on-device TTS) | identify (choose/type) |
| **Conjugation drill** | `hablar · yo · presente` | produce the form (type/choose) |

- **Recognition is delivered as multiple-choice** (auto-gradable), since a plain
  flip-and-self-rate card cannot be graded from a result. A classic reveal + self-rate variant
  can be added later as an option.
- **MC distractors** are generated at runtime from the dictionary (same part of speech /
  similar frequency). Nothing extra is stored.
- All types work offline and free (on-device TTS/STT; captured audio from `Source`).

> **AS BUILT 2026-08-14.** Distractors come from the **read-only bundle**, not from the user's
> own collection, with a scoring boost toward lemmas the user already owns. The bundle always
> holds 2920 lemmas, so multiple choice works on the very first review of a three-word deck,
> and because the artifact is byte-identical on every install, tests can assert exact option
> sets. The boost fixes a real ru→es flaw: if the answer is always a word being learned and
> the distractors are always unseen, familiarity alone gives it away. Options are rejected on
> Russian gloss prefix-key overlap against **all** of the answer lemma's senses — 147 gloss
> strings in this bundle are shared by more than one lemma, so that is not theoretical — and
> every option, correct one included, goes through the same display cap, because option length
> is otherwise a tell.
>
> **A unit with no usable gloss is SKIPPED**, with no `ReviewLog` and no FSRS call, never
> graded: 121 senses ship with an empty gloss, and silently grading them Again would train the
> scheduler to resurface a word the app cannot ask about.

### 8.4 Modes

- **Mode selector** — drill a single type ("today only listening" / "only conjugations").
- **Mix mode (default)** — for each due unit, pick an *eligible* exercise type and interleave.

Mix eligibility & selection:

- Cloze requires an example sentence; listening requires audio/TTS; conjugation drill applies
  only to `kind = conjugation_form`; MC requires enough distractor candidates in the dictionary.
- **Stage-based easing**: new units favor easier types (MC / recognition); matured units
  (higher S) favor harder types (typed production / cloze). The *difficulty of the task* grows
  with mastery, not just the interval.
- Types with missing data are simply not selected — the mix degrades gracefully.

### 8.5 Build order within the subsystem

1. Text-data types first: **MC recognition, typed production, cloze** (work on data already in
   the dictionary).
2. Then **listening** (needs audio `Source` / TTS) and **conjugation drills** (need verbs in
   the deck).

> **AS BUILT 2026-08-14.** Stage 1 shipped, plus MC production and conjugation drills.
> **Listening is deferred exactly as this build order implies** — it is the one type that
> depends on data the app cannot yet capture (no audio `Source` exists, because media capture
> is not built) and on a system voice that may not be installed. It therefore ships
> **opt-in**: eligible only when `TtsService.isAvailable`, **weight 0 at every stage of the
> default mix**, reachable only by choosing it in the mode selector. The default graded loop
> never plays audio by itself; TTS elsewhere is a tap-to-hear affordance outside the graded
> loop. Cutting it outright was considered and rejected as inconsistent — the same system
> voice sits behind the tap-to-hear button either way.

## 9. Data-model changes

- Add **`data_source`** enum to `Sense` (and `Phrase`): `open-data | ai-filled | user`.
  Tracks provenance for the hybrid approach and for licensing/attribution.
- Extend **`ReviewLog`** with `exercise_type` (which exercise was shown) and `is_correct` (raw
  outcome). `duration_ms` already exists. These feed grade derivation and later tuning.
- **Settings** (user DB): default review mode (`mix` | specific type); later, target retention.
- Document the **bundled↔user copy-on-capture** relationship (Section 4) in `DATA_MODEL.md`.
- The `dictionary.sqlite` schema mirrors the reference subset of the tables
  (`Lemma`, `Sense`, `ExampleSentence`, `ConjugationForm`, `Phrase`) — read-only, no
  `LearningUnit` / `Source` / `ReviewLog` (those are user-only).

## 10. Documentation updates (follow-up commits) — ✅ done 2026-08-14

- `README.md` build order: replace step 3 ("LLM proxy service") with **3a) build dictionary
  pack** and **3b) `LocalDictionaryProvider`**; move the LLM proxy to a "future premium" note.
- `DECISIONS.md`: add entries for free-first/no-server architecture, the enrichment-provider
  seam, the chosen open-data sources, derived grading, and the review-method set.
- `DATA_MODEL.md`: add `data_source`, the `ReviewLog` fields, and the bundled↔user relationship.

## 11. Cost summary

| Item | Cost |
|------|------|
| Flutter/Dart, Drift/SQLite, FSRS | free |
| App at runtime (fully on-device, offline) | free |
| Bundled dictionary + PDF starter Inbox | free at runtime (one-time dev build) |
| Dev-time OCR + open-data processing + optional LLM gap-fill | one-time dev effort, no runtime cost |
| Servers / sync / accounts / runtime LLM / runtime OCR | **none** |

## 12. Non-goals (YAGNI for this design)

- No server, no sync, no accounts, no runtime LLM/network dependency.
- No `RemoteLlmProvider` implementation (interface seam only).
- No runtime / in-app OCR (dev-time OCR of the seed PDFs only).
- No Groups / shared decks (still gated on sync).

## 13. Status & open inputs

- **PDFs provided** — 4 scanned textbooks in `~/Downloads/Palabra_PDFS`; dev-time OCR in
  progress (Tesseract `spa`, 300dpi). Output → `~/Downloads/Palabra_build/ocr`. ✅ **Done**
  (2026-07-10); it produced the bundle.
- Bundle size — resolved: **driven by PDF vocabulary, no fixed target** (Section 5). ✅ 2920
  lemmas.
- Confirm the specific frequency list to use (for `frequency_rank`). ✅ **Resolved:** the
  textbooks themselves, not an external corpus — which constrains the copy, see §5.
- **Flutter SDK install** — blocks app-side work (Sections 3–4, 8 runtime), but **not** the
  data pipeline (Sections 6–7 dev-time), which is already underway. ✅ Installed 2026-08-13
  (native arm64 via `/opt/homebrew`); the app was built on it 2026-08-14.

**Nothing in this spec is open any more.** What remains open is outside it and is recorded at
the top of [`../../DECISIONS.md`](../../DECISIONS.md): the licence of the app's own source
code, and an unconfigured Android toolchain on which no build has ever run.
