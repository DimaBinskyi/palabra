# Plan corrections — binding amendments to the MVP completion plan

> These corrections OVERRIDE the synthesised plan in
> `2026-08-13-mvp-completion-plan.json` wherever they disagree. They come from two
> adversarial reviews that verified their claims against the real artifacts, plus
> decisions taken by the lead. Read this file AFTER the plan and treat it as the
> tie-breaker.

## A. Blockers — the plan does not build as sequenced

**A1. `@TableIndex` DOES support partial indexes in drift 2.34.** The plan claims it
does not and falls back to `customStatement` in `onCreate`/`onUpgrade`. That is wrong
and it guarantees `migration_test.dart` fails, because indexes created by raw statements
never appear in the dumped schema, so the generated migration and the live schema
diverge. Verified: `drift-2.34.3/lib/src/dsl/table.dart:307` defines
`TableIndex.createIndexStatement`. Declare every index — including the three partial
unique indexes on the polymorphic target — as
`@TableIndex(name: 'idx_units_sense', createIndexStatement: "CREATE UNIQUE INDEX idx_units_sense ON learning_units(sense_id) WHERE sense_id IS NOT NULL")`
on the table class. No `customStatement` for indexes anywhere.

**A2. Dump the v1 schema BEFORE editing `tables.dart`.** `drift_dev schema dump` exports
the schema *as currently declared in source*. Once the tables are edited to v2, v1 is
unrecoverable and the v1→v2 migration can never be tested. T1.2's first action, before
touching any table file:

```
cd app && dart run drift_dev schema dump lib/src/data/db/app_database.dart drift_schemas/
```

Only then edit to v2, dump again, and generate the migration steps and test helpers.

**A3. `computeWithDatabase` must never be called inside a transaction.** drift states
this explicitly (`isolate.dart:225`). Any task that batches DB work in an isolate must
use the pure/runner split that `SeedImporter`/`SeedImportRunner` already uses: a pure
`xIn(AppDatabase db, ...)` that opens its own transaction, and a runner that calls
`db.computeWithDatabase(...)` from OUTSIDE any transaction. This applies to
`PromotionService` too.

**A4. `ReviewCandidate`, `ReviewResult` and `AnswerOutcome` move to Wave 2**, into
`app/lib/src/domain/review/review_candidate.dart`, owned by T2.3. Otherwise T3.4 cannot
compile without T3.3 and Wave 3 is not parallel at all.

**A5. Corrected dependencies.** `T1.2 dependsOn [T1.4, T1.1]` (it uses `foldEs`/`foldRu`
and backfills examples). `T1.5 dependsOn [T1.3]` (it registers assets that only T1.3
adds to `pubspec.yaml`). `T2.3 dependsOn [T2.1]` (it copies `SenseEnrichment.examples`,
which T2.1 defines). Within Wave 1, T1.4 and T1.3 and T1.1 run first; T1.2 and T1.5
follow.

**A6. Resolve the `reps` invariant contradiction.** The rule is:
**`reps` counts only scheduled reviews**, i.e. `reps == COUNT(ReviewLogs WHERE new_stability IS NOT NULL)`.
An in-session re-exposure writes a log with `newStability: null` and does NOT bump
`reps`. State this in the doc comment on `LearningUnits.reps` and fix every test spec
that asserts the plain `reps == COUNT(ReviewLogs)` form.

**A7. Introduction pacing must be closed-loop.** `IntroductionScheduler.reserve()` at
promotion time is not enough: fresh units are due-by-day, so a skipped day piles them up
and the "~50 card session" promise breaks immediately. Add a per-review-day fresh-unit
cap to `review_queue.dart`: count first exposures inside `ReviewDay.today()` from
`ReviewLogs` and admit at most `dailyNewUnitLimit - alreadyIntroducedToday` fresh units.
The queue, not just the promotion, enforces the budget.

**A8. The conjugation cascade consumes introduction slots.** `reserve()` is called once
with the TOTAL unit count including the cascade. Verified against the shipped bundle:
rank 1–500 contains **115** verbs with conjugations, so promoting the 500-word slice
creates 500 + 690 = **1190** units; promoting all 2920 creates 2920 + 2850 = **5770**.
Every UI string and test expectation that quotes a date or a count must use these
numbers. `PromoteAction` carries the true `firstDueAt`/`lastDueAt`.

## B. Decisions taken by the lead (these settle open items)

**B1. Listening is REINSTATED, opt-in only.** The plan cut it because Android system TTS
may fetch a voice over the network, while keeping TTS for tap-to-hear behind the same
gate — which is inconsistent, as the second reviewer noted. Resolution: `listening` ships
as a sixth type, eligible only when `TtsService.isAvailable`, **weight 0 in the default
mix**, reachable only by explicitly choosing it in the mode selector. The user opts in
knowingly; the default graded loop still never auto-plays audio.

**B2. Grammatical gender IS added to the bundle.** For a Russian speaker learning
Spanish, gender is one of the densest error classes, `Lemmas.gender` already exists and
is permanently null, and it is recoverable from the dump's `categories` plus a suffix
fallback. T1.1 adds `gender TEXT` to the bundle `lemma` table with a self-test asserting
the two derivations never disagree, and records coverage in `meta`.

**B3. Typed answers subtract time-to-first-keystroke.** A Russian speaker's phone sits in
the Cyrillic layout, so every typed answer starts with a layout switch. Add
`int? timeToFirstKeystrokeMs` to `AnswerOutcome` and subtract it (capped at 8s) from the
graded duration for typed types, while still storing `durationMs` raw.

**B4. Empty glosses fall through to the manual path.** 121 senses have an empty gloss and
each is its lemma's only sense. When every sense of a dictionary hit is empty, the capture
screen must show the manual-translation field (keeping IPA/POS/rank visible), not an empty
list. Same rule in the bundle browser.

**B5. `StarterChips` is CUT.** The plan cut two triage UIs for being second UIs for one
job; four separate surfaces for "get more words in" fails the same test. Keep only the
one-line link into `BundleBrowseScreen` on the capture empty state.

**B6. `BundleSyncService` is CUT.** Fold the example backfill into T1.2's `onUpgrade`. A
new bundle only ever arrives with a new app version, which always carries a migration.
Drop `AppSettings.bundleDataVersion`.

**B7. Sibling spacing keys on the LEMMA, not the form.** After the promotion cascade a
verb has seven units on one lemma; the sense unit is the one that gives the conjugation
away. Resolve the sibling key via `sense.lemma_id` or `conjugation_form.lemma_id`
depending on `kind`. The guarantee is "gap of ≥3 while non-sibling cards remain";
state it once in `review_queue.dart` and make every test assert that weaker property.

**B8. Mis-tap requeues are capped at 2 per unit per session.** Unbounded requeue on a
sticky digitizer is a soft lock. On the third, grade it normally.

**B9. The TTS availability probe must branch by platform.** `isLanguageInstalled` is
Android-only in flutter_tts 4.2.5; on iOS it raises `MissingPluginException`, which the
plan converts to `false`, making TTS permanently invisible on iOS. Use
`Platform.isAndroid ? isLanguageInstalled('es-ES') : isLanguageAvailable('es-ES')`.

**B10. `no_network_test.dart` is split.** A Dart test cannot read a merged Android
manifest. (a) A pure Dart test parses `app/pubspec.lock` and fails if `http`,
`url_launcher`, `web_socket_channel`, `googleapis*` or `firebase*` appear at ANY depth —
this is the guard that actually catches the pdfrx class of failure. (b) A manual
`tools/verify_release.sh` greps the merged manifest after a real release build.

**B11. Licensing split.** `docs/legal/BUNDLE_LICENSE.md` (the data is CC BY-SA 4.0 — not
a choice, a consequence) and `app/assets/legal/` texts are OWNED BY T1.5 and must ship.
The licence for **the app's own source code** is the owner's business decision and is NOT
taken here: leave the repo root `LICENSE` absent and record the open question in
`DECISIONS.md`. Do not invent one.

**B12. Golden tests do not detect overflow.** Use `expect(tester.takeException(), isNull)`
and `meetsGuideline(textContrastGuideline)` / `androidTapTargetGuideline` for the stated
failure criteria; keep goldens as a small explicitly-regenerable visual-regression set.

**B13. The design-system grep test lands in Wave 1 with a documented allowlist entry for
`capture_screen.dart`.** Removing that entry is an acceptance criterion of T5.1. A test
that is red for four waves is not a test.

**B14. Bundle browse excludes captured lemmas in memory.** The bundle and the user DB are
two separate SQLite handles with no ATTACH, so no JOIN is possible.
`VocabularyRepository.excludedLemmaKeys()` returns a `Set<String>` of
`language|text|part_of_speech`, loaded once when the browser opens and updated in memory;
the bundle query over-fetches to keep pagination correct.

**B15. Counts to use (verified against the shipped bundle).** 475 verbs carry
conjugations (not 485); 2850 conjugation rows (not 2910); 115 verbs in rank 1–500; 121
empty-gloss senses; 2920 lemmas; 5272 senses. T1.1 emits real example counts into `meta`
and T6.2 reads all numbers from the shipped bundle, never from the plan.

**B16. `accentOnly ⇒ Again` in conjugation drills is a deviation from a locked
constraint** ("typo/accent tolerance counts as Hard, not Again") and is NOT taken. Keep
**Hard** everywhere. If accent precision in conjugation drills matters later, the correct
fix is to stop offering accent tolerance for that type, not to harden the grade.

## C. Deviations from written decisions — recorded, not hidden

These reverse or resolve something already written down. All are taken deliberately; T6.2
must record each in `docs/DECISIONS.md` with its reasoning.

1. **PDF import is cut** (reverses the 2026-06-26 MVP-scope decision and README step 6).
   Reasons: the runtime lemmatiser needs an ODbL-licensed form index, adding a second
   incompatible share-alike licence to the shipped artifact; `pdfrx` pulls `http` and
   `url_launcher` into the graph of an app whose headline claim is that it makes no
   network calls; and — decisively — the bundle was BUILT from the owner's textbooks, so
   importing those same PDFs yields essentially no new words. The dev-time OCR pipeline
   that produced the bundle is unaffected.
2. **`seed_inbox.tsv` is dropped as a shipped asset** (contradicts DATA_MODEL.md). It is a
   strict, lossier duplicate of the bundle: its gloss column is a `;`-join, so `ir` is
   "идти; ехать" where the bundle has three distinct senses. The file stays in the repo as
   a pipeline artifact.
3. **Conjugation units are created at promotion, not capture** (resolves the deliberately
   open 2026-08-13 question; the 2026-06-26 auto-create decision stands, only the timing
   moves).
4. **Listening ships opt-in** rather than being cut (see B1).
