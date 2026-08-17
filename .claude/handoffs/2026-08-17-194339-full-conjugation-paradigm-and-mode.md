# Handoff: The full conjugation paradigm and its own practice mode — shipped, pushed, on the phone but not yet launched

## Session Metadata
- Created: 2026-08-17 19:43:39 local
- Project: `/Users/admin/Documents/dev/palabra`
- Branch: `main`, pushed to `origin/main` (`git@github.com:DimaBinskyi/palabra.git`)
- Session duration: ~3h

### Recent Commits

```
15aeb4f  Add the standalone conjugation practice mode
e12377c  Show the full conjugation paradigm, all 25 tenses
b965a1d  Fix seven things the owner hit while using the app   <- the previous session's work
b7b8cda  Add a session handoff
2df8135  Fix the empty «Сегодня», and cover the app with real device tests
```

## Handoff Chain

- **Continues from**: [2026-08-17-164925-seven-owner-requests.md](./2026-08-17-164925-seven-owner-requests.md)
  - Previous title: Seven owner-requested changes to the review loop, capture and audio
  - That handoff's work was **uncommitted** when this session started. It is now `b965a1d`.
- **Supersedes**: None. Its gotchas all still apply and are not repeated here except where this
  session proved them wrong.

## Current State Summary

The owner asked for conjugation to be shown for **all tenses**, then clarified in a picker that
the ordinary review mix should show only the verb (no forms), with conjugation moved to a
**separate mode** where you choose tenses and get one card per person/tense slot. All of that is
built, tested and pushed in two commits, and the release is installed on the owner's iPhone.

**State: complete and green. 751 unit/widget tests pass, 1 skipped, `flutter analyze` clean,
working tree clean, everything pushed.** The remote `origin` was created this session — the repo
had none.

The one thing NOT done: **the app has never been launched with this build.** The install was
in-place via `devicectl` (archive preserved), but the phone was locked, so `devicectl process
launch` failed with `FBSOpenApplicationErrorDomain error 7 (Locked)` twice. The v2→v3 migration
therefore has not run on the real device — though it WAS run against a byte copy of the owner's
actual database (see "Verification performed"), which is the strongest check available without an
unlocked phone.

## Architecture Overview

### What the feature actually is, in four moving parts

1. **`tools/dictionary-pipeline/conjugate.py`** — rewritten from a presente-only generator into a
   full-paradigm one. 25 tenses, 58471 forms across 477 verbs, 123 for a regular verb.
2. **`app/lib/src/domain/conjugation/conjugation_paradigm.dart`** — the registry. The bundle
   stores `mood`/`tense` as free text; this is the one place that knows what those strings MEAN,
   what to call them, and where they go on screen. `ConjugationTense` is also the display order.
3. **The word card** renders the paradigm as collapsible sections grouped by mood.
4. **The standalone mode** — `conjugation_picker_screen.dart` → `ReviewQueue.conjugationSlots` →
   `ReviewSessionController.start(conjugation:)`.

### The three-queue shape of the review stack

`ReviewSessionController.start` is the ONLY place that chooses between them, and each answers a
different question:

| queue | question | schedules? |
|---|---|---|
| `ReviewQueue.build()` | what is due | yes |
| `ReviewQueue.practiceEntries()` | what did today already ask | **no** (`schedules: false`) |
| `ReviewQueue.conjugationSlots(filter)` | what did the user pick to drill | yes |

`build()` and `practiceEntries()` both filter on `queries.dart isMeaningUnit` — a verb's
inflected forms never reach an ordinary session however due they are.

### Lazy units: the single most important invariant

A verb owns 123 forms. **No form gets a `LearningUnit` until it is actually practised.**
`ConjugationSlot.unitId` is nullable and null is the normal state.
`ReviewSessionController._conjugationUnitIds` is the ONE place that creates them, bounded by
`ReviewQueue.conjugationSessionSize` (20). Twenty forms drilled makes twenty units, never 123.

If anyone reintroduces bulk creation, the arithmetic that killed it three times is in
`DECISIONS.md` entry 1.

### `is_irregular` is PER FORM

Each slot is generated twice in `conjugate.py` — once with the curated tables, once with only the
regular endings plus the sound-preserving spelling rules — and the flag is the difference.
`tengo` is flagged, `tenemos` is not. `busqué` is NOT flagged, because a learner is taught
`buscar` as a regular verb. The old flag was one boolean per verb, which made the word card's
terracotta tint lie on two rows in six and would have made the «only irregular» filter useless.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `tools/dictionary-pipeline/conjugate.py` | The whole generator, +1367 lines | Read `Verb` and the derivation chain before touching a table. 185 self-test slots run before it writes |
| `app/lib/src/domain/conjugation/conjugation_paradigm.dart` | Registry: mood/tense → name, order, tier, drillability | `ConjugationDrillFilter` lives here too. Enum ORDER is the display order |
| `app/lib/src/data/review_queue.dart` | All three queues + `spaceByKey` | `conjugationSlots` is new and heavily commented; `introducedToday` has a performance trap, see gotchas |
| `app/lib/src/data/db/app_database.dart` | v2→v3 migration + the paradigm backfill | `_backfillConjugationParadigm` inserts only missing slots so existing ids survive |
| `app/lib/src/features/review/conjugation_picker_screen.dart` | The mode's screen | Selection persists on «Начать», not on tap |
| `app/lib/src/ui/conjugation_labels.dart` | The 25-arm tense→Russian switch, once | Two copies is how one screen starts calling a tense something else |
| `app/lib/src/data/dictionary/bundled_dictionary.dart` | `bundleVersion = 3` | Without the bump the new tenses are invisible on every phone that already ran the app |
| `app/test/conjugation_fixture.dart` | `enrolPresente(db, capture, lemmaId)` | Replaces the deleted `createConjugationUnits`; four suites use it |

## Key Patterns Discovered

- **`loadCandidates` preserves the order of the ids it is given.** That is how a queue's ordering
  survives into the session; do not sort inside it.
- **The bundle's row ids never reach a user's database.** `SeedImporter` mints a fresh UUID for
  every row it copies. That is what made it safe to shorten the conjugation ids from
  `lem_00002_c_indicative_presente_1sg` to `lem_00002_ipr1sg` and save 2.5MB.
- **`meta.schema_version` is about the bundle's SHAPE; `bundleVersion` is about its CONTENT.**
  This change moved content only, so `supportedSchemaVersion` stayed 2 and only `bundleVersion`
  moved.
- **Spacing lives in `spaceByKey`,** shared by `spaceSiblings` and `conjugationSlots`. It must be
  applied BEFORE capping — see gotchas.
- The project's comment style carries the WHY and the rejected alternative. Every non-obvious
  line added this session says what it replaced and why that broke.

## Work Completed

### Tasks Finished

- [x] **Full-paradigm generator.** 5 simple indicative, 4 subjunctive, both imperatives, 9
      compound, 5 non-finite. Derives rather than tabulates: present subjunctive off the `yo`
      form, both imperfect subjunctives off the 3pl preterite, the imperative off the subjunctive
      except `tú`, every compound as `haber` + participle. Includes a small Spanish stress engine
      for enclitic imperatives (`acuéstate`, `acostémonos`, `vestíos`, `vámonos`, `idos`) and the
      hiatus in `leíste`. Weather verbs restricted to 3sg.
- [x] **Per-form `is_irregular`.**
- [x] **Bundle regenerated and shipped**: 1.4MB → 8.4MB (1.7MB gzipped). First attempt was
      14.5MB; 4MB of that was the tense spelled out inside 58000 primary keys.
- [x] **Dart paradigm registry** plus tests that check it against the SHIPPED BUNDLE in both
      directions.
- [x] **Word card accordion**, mood-grouped, `Presente` open, imperative labelled
      `usted`/`ustedes`, the navigated-to form's section force-opened.
- [x] **Conjugation removed from the ordinary mix**; promotion cascade deleted; the dead setting,
      the dead mode chip, the Inbox's «+6 форм» and the bulk sheet's form note all removed as
      newly-false copy.
- [x] **Schema v3**: backfills the 24 missing tenses onto already-captured verbs, plus the two
      columns the picker needs.
- [x] **The standalone mode**: picker screen, tense selection, «только нестандартные» filter,
      lazy unit creation, entry point on «Сегодня».
- [x] **Docs**: `DATA_MODEL.md` (v3, real numbers, per-form flag), `DECISIONS.md` (entry 1
      rewritten plus new entry 1b), `PROJECT_BRIEF.md` roadmap, pipeline `README.md`.
- [x] **Committed as two commits, pushed.** The previous session's work committed separately
      first, as the owner asked, and verified green in isolation before building on it.
- [x] **Signed release built and installed in place on the iPhone.**

### Files Modified

59 files across `e12377c` and `15aeb4f`: +5515 / −1126.

New paths:

```
app/lib/src/domain/conjugation/conjugation_paradigm.dart
app/lib/src/features/review/conjugation_picker_screen.dart
app/lib/src/ui/conjugation_labels.dart
app/test/conjugation_fixture.dart
app/test/conjugation_mode_test.dart          (20 tests)
app/test/conjugation_paradigm_test.dart      (18 tests)
app/test/conjugation_picker_test.dart        (7 tests)
```

Deleted APIs — anything still calling them will not compile:
`CaptureRepository.createConjugationUnits`, `PromotionService.promote(withConjugations:)`,
`PromotionRequest.withConjugations`, `InboxEntry.conjugationFormCount`, and the ARB keys
`inboxExtraForms` / `bulkPromoteConjugationNote` / `wordCardSectionPresente` /
`wordCardLearnPresente`. `SettingsRepository.setAutoConjugationOnPromote` still exists but
nothing reads what it writes.

### Decisions Made

| Decision | Rationale |
|---|---|
| Units created LAZILY, not at promotion | 123 forms/verb made every bulk timing a flood. Full argument in `DECISIONS.md` entry 1 |
| Conjugation gets its own SCREEN, not a mode chip | Chips pin how due cards are ASKED; this chooses WHAT is asked out of 123 forms. Wording it as a chip's peer is the mistake that had `conjugationDrill` pinnable and unable to serve a card |
| The mode does NOT spend `dailyNewUnitLimit` | That budget paces what the app introduces on its own schedule; this is the user asking |
| Fixed session size 20, not `dailyReviewLimit` | The mode is opened on purpose and must be bounded by neither the mix's pacing nor spend it |
| Archaic tenses shipped but never drilled | A reference table should be complete; a drill should be useful. `hablareis` is not a form to mark someone wrong on |
| Impersonal forms never drilled | «hablar — ?, gerundio» is not a question. Person 0 is the sentinel |
| Only verbs with an `active` sense unit are drilled | Conjugating a word still in the Инбокс drills a decision the user has not made |
| `rió` not RAE's post-2010 `rio` | Rule-consistent, matches teaching material, and the drill folds accents when grading so it never reaches the learner as a wrong answer |
| Selection stored on «Начать», not on tap | A half-made selection the user backed out of is not a preference |
| Selection stored as enum NAMES | A tense inserted mid-list would silently re-point every stored index |
| Empty selection column means «never chosen», resolved at READ time | So a later release changing which tenses are core reaches everyone who never opened the picker |
| `auto_conjugation_on_promote` column kept, unread | Dropping a column rewrites the table; this one costs a byte |
| srs simulation budget 30s → 90s | It is a smoke test for pathological slowness, not a benchmark, and it is a wall-clock assertion inside a parallel suite |

## Pending Work

### Immediate Next Steps

1. **Get the owner to unlock the phone and open the app.** Everything else is verified; this is
   not. First launch re-extracts the 8.4MB bundle and runs the v3 backfill — measured at
   **2043ms against a copy of the owner's real database**, so it should be unremarkable, but
   nobody has seen it happen. If it fails the symptom is `BootFailureScreen` («Не удалось открыть
   словарь»). To verify remotely once unlocked:
   ```sh
   xcrun devicectl device process launch --device 9A6B2CBD-C37A-5ADF-9F76-1071BACF412C \
     --console com.koolzone.palabra
   ```
2. **Run the integration suites on a device or simulator.** They were NOT run this session — only
   `flutter analyze` covers `integration_test/`, and two of those files were edited
   (`review_flow_test.dart` lost the `withConjugations` helper parameter,
   `triage_flow_test.dart`'s «takes back the six forms» test was rewritten into «promoting a verb
   creates no conjugation cards»). Both compile; neither has executed.
3. **Watch the first «Сегодня» after the migration.** ~2858 of the owner's 5656 units are presente
   forms from the old cascade. They keep their FSRS history but leave the mix, so the daily
   session will be visibly shorter and sense-only. That is intended — but it is a large visible
   change to their routine and worth confirming it reads as intended rather than as loss.

### Blockers/Open Questions

- [ ] **Phone locked** — cannot launch or verify on-device. Not a code problem.
- [ ] **Is a 20-card conjugation session the right size?** Guessed, not tested with a human.
      `ReviewQueue.conjugationSessionSize`.
- [ ] **Should the conjugation mode show a due count on «Сегодня»?** Deliberately omitted (what is
      due depends on tenses not yet chosen), but the owner may expect a number there.
- [ ] **Compound tenses in the drill are long strings** (`habría hablado`). Typed production on
      those may be tedious; nobody has tried it. The stage ladder makes the drill typed at
      `consolidate` and above.
- [ ] Still open from before, both owner decisions: **no `LICENSE` file** (and the repo is now on
      GitHub, so the default is all-rights-reserved), and the signing profile **expires
      2026-08-21T18:32:34Z** — reinstall weekly or move to a paid account.

### Deferred Items

- Branch `feat/free-bundled-dictionary` (`ee20f4c`) exists locally and was NOT pushed. Only `main`
  went to the remote.
- `tools/verify_release.sh` was NOT run this session. Its source-level network guards are covered
  by the green `no_network_test.dart`; its iOS checks are not. Note it rebuilds iOS with
  `--no-codesign` and would overwrite the signed `Runner.app`.
- No golden was added for the conjugation picker screen.
- The word card golden at 1x only reaches the «СПРЯЖЕНИЕ» heading and the first mood row; the
  tense sections themselves are below the fold and ungoldened.

## Context for Resuming Agent

### Important Context

**Read this first if you touch the conjugation code.**

The single invariant that makes the feature safe is that **nothing creates conjugation units in
bulk**. Three separate mechanisms enforce it and all three must hold together: promotion creates
none, `ReviewQueue` filters them out of ordinary sessions, and `_conjugationUnitIds` creates at
most `conjugationSessionSize` of them. Break any one and a promoted verb becomes 123 cards.

**Four bugs this session were found by tests, not by using the app.** Each is the kind that would
have looked like correct behaviour for weeks:

1. `introducedToday()` counted conjugation answers, so a ten-minute subjunctive drill silently
   cancelled tomorrow's new words.
2. `conjugationSlots` joined the unit on `inDictionary`, so a **suspended** form failed to join,
   read as «never practised», and came back as a new card — the drill handing back the exact form
   the user had just put away.
3. Slots were capped before being spaced, so twenty cards came off the first three verbs and no
   reordering could keep two forms of one verb apart.
4. Drill distractors were drawn from the whole paradigm, so «hablar — tú, presente» could offer
   `hablado` or `no hables` — answers to different questions.

**Two more the data growth exposed** in code that had been correct with one tense: `findByForm`
used `LIMIT 1` with no ORDER BY and `hablamos` now fills several slots, so capture could announce
«pretérito indefinido» one launch and «presente» the next; and `_FormRow`'s Row overflowed at
AX5 — a defect the presente-only grid had all along, which only escaped notice because its rows
sat too far down the card to be laid out at 3x.

**The owner's real data, measured:** 2798 lemmas, 5656 units, 2850 conjugation forms, 71 review
logs, schema v2. After migration: 58235 forms, everything else identical, no duplicate slots,
2043ms.

### Assumptions Made

- The owner wants FSRS scheduling in the conjugation mode (they chose it explicitly in the
  picker), so answers there schedule normally rather than being free practice.
- Existing presente units keep their history and simply leave the mix (their explicit choice).
- 20 cards is a session somebody finishes. Guessed.
- Frequency rank is the right order to meet new verbs in. It is the only signal the app has.
- The two archaic tenses are worth shipping for completeness. Nobody asked for them; the «полный
  набор» option in the picker implied them.
- `mood` values stay English (`indicative`) while `tense` values are Spanish
  (`preterito_indefinido`). Ugly but deliberate: `presente`/`indicative` are what the v2 bundle
  shipped and what rows already on the phone carry, so renaming either would orphan them.

### Potential Gotchas

Everything in the previous handoff's gotchas still applies, **except** that `create_handoff.py`
DOES run under Python 3.9.6 — but it reads git context from the **current working directory**, so
run it from the project root or it writes the handoff into the skill's own directory (this
happened; the stray file was deleted).

New ones:

- **`introducedToday()` is called on every session build.** Its `isMeaningUnit` filter was first
  written as `IN (SELECT ...)`, which is correct, uncorrelated, and made SQLite scan every
  learning unit once per call — the test suite went from 1:23 to 3:08. It is an inner join on the
  primary key now. Do not "simplify" it back.
- **`spaceByKey` must run before capping, not after.** Capping first takes the top N by frequency,
  which is the first few verbs' whole paradigms, and no reordering of that can keep two forms of
  one verb apart.
- **A regular verb has 123 forms, not 122.** 122 is the integer mean across 477 verbs, dragged
  down by weather verbs (8 slots). Several test constants are exact bundle facts, not
  multiplications: `kFirstSliceForms = 14168`, `conjugationFormsCopied = 58471`.
- **`app/test/golden/failures/` is tracked in git** and golden runs rewrite it.
  `git checkout -- app/test/golden/failures/` after any `--update-goldens`. (Inherited, hit again
  this session.)
- **`flutter` is not on the default PATH.** Use `/opt/homebrew/bin/flutter`; for device builds
  `export PATH="/opt/homebrew/bin:$PATH" && arch -arm64 flutter …`.
- **`flutter install` uninstalls first and wipes the owner's archive.** Use `xcrun devicectl device
  install app --device 9A6B2CBD-… <Runner.app>`. This matters more than ever now: the v3 migration
  is the only thing that will bring their captured verbs up to 25 tenses, and it cannot run on a
  database that has been deleted.
- **`timeout` does not exist in this shell** (no coreutils). Use `(cmd &); sleep N; pkill -f …`.
- **`flutter test`'s reporter uses `\r`, not `\n`.** Pipe through `tr '\r' '\n'` or greps silently
  find nothing.
- **drift's `&` on `Expression<bool>` needs the drift import unhidden.** Several test files import
  it with `hide`, and a compound `where` there fails to compile.
- The bundle is 6× larger, so bundle-reading suites are genuinely slower now. That is inherent,
  not a regression.

## Environment State

### Tools/Services Used

- Flutter 3.47.0 / Dart at `/opt/homebrew/bin` (shell runs under Rosetta; prefix device builds
  with `arch -arm64`)
- Xcode 26.6; `xcrun devicectl` for the in-place install and for `copy from` / `info files`
- Python **3.9.6 only** (`/usr/bin/python3`), stdlib — the pipeline's own convention
- `sqlite3` CLI, used to audit the regenerated bundle

### Active Processes

None. `app/build/ios/iphoneos/Runner.app` holds the **signed** release that is on the phone.

### Environment Variables

- `PATH` must put `/opt/homebrew/bin` first
- `PALABRA_BUILD` (default `~/Downloads/Palabra_build`), `PALABRA_PDFS` — only for rebuilding the
  dictionary bundle. `PALABRA_BUILD` currently holds a `dictionary.sqlite` identical to the
  shipped one

### Verification performed

- `flutter analyze` — clean over `lib`, `test` and `integration_test`
- `flutter test` — **751 passed, 1 skipped**, 0 failures (45 tests added this session)
- The previous session's commit verified **in isolation** before building on it: stashed this
  session's work, ran the suite, 705 passed as its handoff claimed
- `conjugate.py` self-test — 185/185 reference slots; then a sweep over all 477 bundle verbs,
  58671 generated forms, **0** implausible spellings (no impossible digraphs, no double accents,
  no empty forms), and the 15 hardest verbs printed and read by eye
- Bundle audited with `sqlite3`: 25 distinct `(mood, tense)` pairs, 58471 rows, all ids unique,
  lemma-id gate against the committed bundle passed
- Registry checked against the shipped bundle **in both directions**
- Goldens regenerated and re-verified clean; the 1x word card read by eye
- iOS release built signed (33.2MB), asset inside the `.app` confirmed to be the new 8.4MB bundle
  with 58471 rows, `codesign -dv` shows team `UJ222S5Q7Q`
- Installed in place on the device; container listing confirms the pre-existing
  `Library/Application Support/dictionary.sqlite` is still the OLD 1.3MB copy with stamp `2`,
  which is exactly why `bundleVersion` had to move
- **The real v2→v3 migration run against a byte copy of the owner's on-device database**: 2043ms,
  2850 → 58235 forms, 2798 lemmas / 5656 units / 71 review logs all preserved, zero duplicate
  `(lemma, mood, tense, person, number)` slots. The copies were deleted immediately afterwards

### NOT verified

- The app has never been launched with this build (phone locked)
- No integration suite was executed this session
- `tools/verify_release.sh` not run
- Nothing Android — the Kotlin from the previous session is still untested on hardware

## Related Resources

- `docs/DECISIONS.md` entry 1 — why bulk creation died three times; entry 1b — the mode's design
  and the four bugs
- `docs/DATA_MODEL.md` — `ConjugationForm` (per-form flag, person 0), the v3 migration, the bundle
  counts, `AppSettings.conjugation_*`
- `tools/dictionary-pipeline/README.md` — stage 9, the 25 tenses, why the row ids are short
- `app/lib/src/data/queries.dart` — `isMeaningUnit` / `isConjugationUnit` and the argument for the
  split
- Device: iPhone 15 Pro Max, devicectl `9A6B2CBD-C37A-5ADF-9F76-1071BACF412C`, bundle
  `com.koolzone.palabra`, team `UJ222S5Q7Q`, profile expires **2026-08-21T18:32:34Z**
- Remote: `git@github.com:DimaBinskyi/palabra.git`, created this session, `main` tracked
