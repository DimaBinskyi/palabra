# Decision log

Living record of decisions made after the concept brief (v0.3). The brief
([`PROJECT_BRIEF.md`](PROJECT_BRIEF.md)) is a frozen concept snapshot; this file tracks how
things change from it. Newest first.

---

## Two decisions the owner still has to make

Neither was taken by the build, because neither is an engineering decision. Both block a
public release.

**1. The licence of Palabra's own source code is unset.** There is **no `LICENSE` file at the
repo root** and nothing in the code declares one. Under default copyright that means "all
rights reserved" — nobody may copy, fork or redistribute the app, and the repository cannot
be made public in any meaningful sense until this is answered. This is a business decision
(it interacts with monetization, which is also deferred), so the build deliberately did not
invent one. Note that it is **independent** of the bundled dictionary's licence: the data is
CC BY-SA 4.0 by force of Wiktionary's share-alike, which is a consequence, not a choice
(see [`legal/BUNDLE_LICENSE.md`](legal/BUNDLE_LICENSE.md)); the *code* is unconstrained by it,
since the dictionary is an aggregated data file, not a derivative of the source.

**2. Nothing has ever run on a phone.** An Android **release APK does build** (66.1 MB), and
the two claims that can be checked without a device were checked against the *packaged*
manifest at
`build/app/intermediates/packaged_manifests/release/processReleaseManifestForPackage/AndroidManifest.xml`,
not against the source one: **zero `android.permission.INTERNET`** (so `tools:node="remove"`
really survives the manifest merger) and the **`TTS_SERVICE` query present** at
`targetSdkVersion="36"`.

**iOS builds and runs on the Simulator** (2026-08-14). Two things had to be fixed first, and
neither was in the code: `pod install` had never been run for iOS — `ios/Pods/` and
`Podfile.lock` did not exist, and `flutter_tts` has no Swift Package Manager support, so
CocoaPods is not optional there — and Xcode 26 ships platforms as separate components, with
the iOS one absent. Every iOS build failed on `iOS 26.5 is not installed`, *including
simulator builds*, because Flutter queries the generic "Any iOS Device" destination for
build settings before it looks at the requested one. After `xcodebuild -downloadPlatform iOS`
the app builds, installs and runs on an iPhone 17 simulator: capture is focused on launch,
Literata renders, the Russian UI renders.

What still has NOT happened is running any of it **on a physical phone**. `flutter doctor`
reports `cmdline-tools` missing and the Android SDK licences unaccepted; the two iPhones on
this network need a cable and Developer Mode. Everything that only a real device can show —
whether Android resolves a Spanish TTS voice, whether the Literata fallback looks right on a
phone with no Georgia, whether `dataExtractionRules` fires on restore — is still verified by
reading. Note also that the project's `DEVELOPMENT_TEAM` is `UJ222S5Q7Q` while the only
signing identity on this machine belongs to team `5VBHW7Q5K8`; that mismatch has never been
exercised, because a simulator build is not signed.

---

## 2026-08-25 — Frequency means the subtitle corpus, everywhere

**Decision:** Every sort, tiebreak, rank label and distractor window keys on `freq_global`
(the v3 subtitle-corpus rank, present on all 9000 lemmas). `frequency_rank` — the retired
textbook rank, NULL for 6080 catalog lemmas — stays as shipped data (CC BY-SA change notice,
schema stability) but drives nothing and renders nowhere. Distractor bands scaled ×3 to keep
the same relative window in the larger rank space; this also fixed catalog-only words getting
no near-frequency distractors at all. Copy says «по частоте в субтитрах»;
`copy_truthfulness_test` now rejects any user-facing «учебник».

---

## 2026-08-25 — Levels fill the Инбокс: the bypass is repealed

**Decision:** Enabling a CEFR level imports the WHOLE level into the Инбокс — status
`inbox`, nothing scheduled — and disabling it hard-removes the still-untriaged words
(everything the user decided — promoted, suspended, «убрано» — survives; re-enabling
brings the removed words back). This reverses 2026-08-19's «enabling a level IS the
triage decision»: real usage showed the queue-feed model and the Инбокс fighting each
other over who owns the decision, and the owner chose the Инбокс. «Nothing enters SRS
without a decision» is universal again; the one deliberate direct-to-active path left
is «Учить все значения», which runs through its own confirm sheet. The paced top-up,
its cursors and the boot feed are gone; `level_import_cursors` stays in the schema,
unread.

---

## 2026-08-24 — «Учить все значения»: a second deliberate Inbox bypass

**Decision:** Selecting words (Инбокс, «Словарь» or the word card) and confirming «Учить все
значения» creates a learning unit for every usable meaning DIRECTLY active — the level-import
exception extended to a user gesture, because the selection plus the confirm sheet IS the
triage decision the Inbox exists to collect. Two sub-decisions are the owner's own: suspended
meanings are RESUMED by the batch (chosen against the recommendation to leave them parked —
undo restores them to suspended exactly), and gloss-less senses are skipped silently, because
no exercise can ask about them. Full spec and rationale:
[`superpowers/plans/2026-08-24-study-all-meanings.md`](superpowers/plans/2026-08-24-study-all-meanings.md).

---

## 2026-08-19 — CEFR word levels: a course-like catalog channel

**Decision:** the bundle grows from 2 920 textbook lemmas to bundle v3's ~9 000-lemma CEFR
catalog (A1–C2), and the app gains a course-like channel where enabling a level **bypasses
the Inbox** entirely — words from enabled levels flow straight into the paced FSRS
introduction queue, ordered by global frequency across every enabled level. Full design:
[`superpowers/specs/2026-08-17-cefr-word-levels-design.md`](superpowers/specs/2026-08-17-cefr-word-levels-design.md).
Owner decision (grilled that session), 2026-08-17. Data pipeline (subsystem 1, this entry)
is done; the app schema/UX and the bundle browser's level/topic filters (subsystems 2–3)
shipped the same day (2026-08-19).

**The positioning shift, said out loud.** Every other word in this product enters SRS only
after a triage decision in the Inbox — "quiet archive, not a course" has meant that since the
brief. A CEFR catalog is a course by definition: ~9 000 words with a fixed level and a
syllabus order. Rather than force catalog words through a triage step they do not need, the
Inbox is bypassed for them on purpose — and that is not an exception to "nothing enters SRS
without a decision", it is a restatement of it: **enabling a level IS the triage decision.**
The user already decided, once, for the whole level; asking again per word would just be
Inbox theatre. Capture from real life keeps the Inbox exactly as it was.

**PCIC and KELLY — the obvious off-the-shelf CEFR word lists for Spanish — were deliberately
not used.** Either would have attached a second licence to an artifact that is single-licence
CC BY-SA 4.0 by construction ([`legal/BUNDLE_LICENSE.md`](legal/BUNDLE_LICENSE.md)); one file
under two incompatible share-alike terms is not something anyone downstream could reason
about. Levels are instead **self-produced**: an AI judgement per word, calibrated against
frequency anchors from the OpenSubtitles-derived Hermit Dave *FrequencyWords* list
(`freq_global`) — itself MIT-licensed (verified at retrieval, recorded in
[`legal/FREQUENCYWORDS.md`](legal/FREQUENCYWORDS.md); CC BY-SA was expected going in, MIT is
what it printed, and the difference turns out to be moot — only a derived rank and a
word-selection decision cross into the bundle, never the corpus text). Owning the levels
outright, rather than importing a licensed list, is what keeps the bundle single-licence.

**`ai_fill_v3.tsv` is a separate file from `ai_fill.tsv`, not an extension of it.**
`build_sqlite.py` feeds `ai_fill.tsv` into the frozen ranking pool — the 2 920 textbook
lemmas whose positional ids everything already captured on a real device depends on.
Appending new-lemma gap translations there would reshuffle ranks 1–2920 and trip the
lemma-id gate the same rebuild exists to protect. `ai_fill_v3.tsv` feeds only the appended
inventory (ids 2921+, ranked among themselves by `freq_global`), so the two pools stay
separate at the file level, not just by convention.

**`--no-ship` is a sequencing rule, not a flag of convenience.** `build_all.sh --no-ship`
runs every stage and every gate and leaves the built v3 bundle in `$PALABRA_BUILD`, never
copying it into `app/assets/`. Bundle v3 ships only atomically with subsystem 2's Task 1 —
the app's `BundledDictionary.bundleVersion` / `supportedSchemaVersion` gate bump — because
shipping v3 without that bump means a phone that already ran the app parses a
`level NOT NULL` column the running code has never heard of, and bumping the gate without the
new bundle means the app expects columns that are not there yet. Every run on this branch
uses `--no-ship` until that atomic pairing happens.

**War stories from getting the data right, in the order they were found:**

- *The inventory form-leak class.* A handful of ru-Wiktionary entries describe a conjugated
  FORM as if it were its own word — "es", "hay", "soy", "somos", "he" each gloss as "form of
  ser/haber" — and would otherwise have entered the bundle as free-standing lemmas, stealing
  frequency mass from `ser`/`haber`. Two independent mechanisms produce this, and
  `inventory.py` corrects both: an entry whose ONLY part of speech is verb folds onto a
  bundled verb instead of standing alone when michmech independently agrees
  (`is_verb_only_entry`); and michmech's own list is internally ambiguous for some forms
  ("ves" is listed under both `ve` and `ver`) and invents plausible-but-unattested regular
  stems for irregular forms it cannot place ("era"/"eran" → a phantom infinitive "erar" that
  is never itself used) — `resolve_michmech` prefers a candidate the bundle or ru-Wiktionary
  already vouches for over file order. A regression guard in the self-test re-derives, for
  every new lemma, whether its dominant contributing form was itself a michmech candidate for
  an already-bundled lemma — checked against the RAW candidate list so the guard cannot mark
  its own homework.

- *The `LEAKED_FORMS` denylist.* Seven more words leaked past both mechanisms and were only
  caught by `build_all.sh`'s verb-paradigm gate refusing to conjugate them (`conjugate.py`
  correctly declines a non-infinitive): `comporta`/`porta`/`ofenda`/`dobla`/`salio` (inflected
  forms with their own ru-Wiktionary headword entry), `buscarla` (the infinitive `buscar` plus
  the clitic `la`), and `bienaventurado` (an adjective/participle ru-Wiktionary mis-tags as
  verb-only). `bienaventurado` needed a second denylist check, on the RESOLVED lemma rather
  than the surface form: the corpus never attests the bare word, only its plural
  `bienaventuradas`/`bienaventurados`, which michmech folds onto the lemma through a different
  string than the one the surface-form denylist blocks. Removing the six already-glossed words
  from the fixed-size inventory freed six budget slots that the cut backfilled with six
  unrelated, legitimate words (`bagre`, `buggy`, `glacial`, `grasiento`, `separador`,
  `susceptible`); fixing `bienaventurado` properly then surfaced a seventh backfill,
  `señuelo`. All seven are filled now, and the 21 AI-data rows the removed seven left
  orphaned in `ai_levels.tsv` / `ai_tags.tsv` / `ai_examples.tsv` are pruned.

- *Eight frozen non-conjugable exceptions.* Bundle v2 already shipped eight lemmas that are
  not real infinitives — `fueron`, `hablando`, `vivido`, `comido`, `debe`, `hablado`, `serán`,
  `ama` — each a participle or finite form the original OCR/extraction mis-lemmatized and
  tagged `verb`. `conjugate.py` correctly refuses all eight, and `build_all.sh`'s
  verb-paradigm gate carries an explicit, narrow, by-id exception list for exactly these — not
  a blanket tolerance — because re-tagging them now would silently orphan whatever the owner
  already captured on a real device under `(language, text, part_of_speech)`. Wrong but
  frozen; not fixable from this script.

- *The AI-generation protocol.* Each of the five committed TSVs was produced by one
  generation subagent per 100-row batch, then one verification subagent re-checking every row
  of that batch against the same prompt (falsos amigos, level off by 2+ bands, missing or
  misplaced «» spans, slugs outside the closed list); a row still disputed after that went to
  a third vote (closed-set kinds — `levels`, `tags` — take the majority value; free-text kinds
  have the third agent pick one of the two candidate rows verbatim rather than author new
  text). 147 agents in total. The owner's spot-check accepted the resulting distribution:
  A1=522 A2=1937 B1=4081 B2=1932 C1=442 C2=86.

---

## 2026-08-14 — MVP built: what shipped, and every deviation from what was written

**State:** the app builds and runs (verified on macOS: onboarding and the four-tab shell by
screenshot). `flutter analyze` is clean; **603 tests pass, 1 skipped**. Flutter 3.47.0,
drift 2.34, schema v2 with a tested v1→v2 migration.

Every number below is read from the **shipped bundle's `meta` table** or measured against the
shipped artifact. Where a planning document quoted a different figure, the measured one wins
and the difference is called out.

### 1. Conjugation units are created LAZILY, when a form is first practised

*Supersedes both earlier answers — «at capture» (2026-06-26) and «at promotion» (2026-08-14) —
and with them the locked «auto-create, no per-form picking» decision. Superseded on 2026-08-17,
when the bundle grew from `presente` to the full paradigm.*

The same arithmetic killed each timing in turn, and the third time it killed the idea of
creating units in bulk at all. The bundle now carries **58471 forms across 477 verbs** — 25
tenses, 123 forms for a regular verb.

- At **capture**, importing the full seed would have put 2799 sense rows plus every form row in
  the Inbox.
- At **promotion**, one verb cost six cards. Tolerable at six forms per verb; at 123 a single
  promoted verb becomes a hundred cards in the deck, most of them tenses the user has not
  reached.
- **Lazily**, the deck holds only the forms the user chose to drill.

So capture copies the reference rows and stops; promotion creates one unit per meaning and
nothing behind it; and a form gets a `LearningUnit` the first time the standalone conjugation
mode asks it, through `CaptureRepository.ensureUnitForForm` — directly `active`, never `inbox`,
because practising a form IS the decision. `ReviewQueue` filters conjugation units out of every
ordinary session (`queries.dart isMeaningUnit`), so `due_at` on such a unit means «when the
conjugation mode should ask again», not «put this in tomorrow's session».

Consequences worth naming, because each was a visible behaviour that had to go:

- `AppSettings.autoConjugationOnPromote` and the per-verb switch on the word card are gone. The
  column stays, unread — dropping one rewrites the table.
- `ExerciseType.conjugationDrill` left the ordinary mode selector. Pinned, it could serve
  nothing: the queue filters its units out, so it produced an empty screen and a «пропущено»
  count. It lives in the standalone mode instead — see below.
- The Inbox's «+6 форм» line and the bulk sheet's «вместе с глаголами добавятся N форм» are
  gone. They quoted a cascade that no longer runs, and the number would now read 123.
- `is_irregular` became a **per-form** flag. It was one flag per verb, so `tenemos` was tinted
  as an irregular stem beside `tengo`, and the «only irregular forms» filter would have been
  useless.

Two migrations touch these rows. `_upgradeV1ToV2` hard-deletes the conjugation units the
capture-time path had already written to the Inbox — hard, not soft, because `deleted_at` does
not exempt a row from the unique index. `_upgradeV2ToV3` backfills the 24 missing tenses onto
already-captured verbs, matching on `(mood, tense, person, number)` and inserting only what is
absent, so existing rows keep their ids and every unit hanging off one keeps its FSRS history.

### 1b. The standalone conjugation mode

The other half of entry 1: if conjugation leaves the mix, it needs somewhere to go.

**A screen, not a chip.** The «Сегодня» mode chips pin how the day's due cards are ASKED;
this mode chooses WHAT is asked, out of 123 forms per verb, and that needs 21 rows and a
filter. Wording it as a peer of the chips is exactly the mistake that had `conjugationDrill`
sitting among them, pinnable and unable to serve a single card. So it is a text button below
them, and deliberately carries **no count**: what is due in the conjugation pool depends on
tenses the user has not chosen yet.

`ReviewQueue.conjugationSlots` is the second queue, and it differs from `build()` in four ways,
each on purpose:

| | ordinary session | conjugation mode |
|---|---|---|
| draws | units | **forms**, most of which have no unit yet |
| bounded by | `dailyReviewLimit` + `dailyNewUnitLimit` | a fixed 20 |
| spends the day's pace | yes | **no** — `introducedToday()` skips conjugation units |
| serves not-yet-due cards | no | no; with 123 forms per verb the never-drilled pool is inexhaustible |

Only verbs whose MEANING is already `active` are drawn from: conjugating a word still sitting in
the Инбокс would drill a decision the user has not made. Impersonal forms (person 0) are never
asked — «hablar — ?, gerundio» is not a question — and neither are the two archaic tenses, which
stay visible on the word card because a reference table should be complete while a drill should
be useful.

Three bugs this shook out, all found by its tests rather than by using it:

1. `introducedToday()` counted conjugation answers, so a ten-minute drill on the subjunctive
   silently cancelled tomorrow's new words. Now joined against `isMeaningUnit`.
2. The slot query joined the unit on `inDictionary`, so a **suspended** form failed to join, read
   as «never practised» and was offered as a new card — the drill handing back the exact form the
   user had just put away. Now joined on liveness alone, with the status judged in Dart.
3. Slots were capped before being spaced, so the twenty cards came off the first three verbs and
   no reordering could keep two forms of one verb apart. Spacing now runs over the full set.

The first version of `introducedToday()`'s fix used `IN (SELECT ...)`, which is correct and
uncorrelated — SQLite scanned every learning unit once per call, on every session build, and took
the test suite from 1:23 to 3:08. It is an inner join on the primary key now.

### 2. FSRS is VENDORED into the repo, not taken as a dependency

`fsrs` is **not** in `pubspec.yaml` and must not be added. The algorithm lives at
[`app/lib/src/domain/srs/fsrs/fsrs_algorithm.dart`](../app/lib/src/domain/srs/fsrs/fsrs_algorithm.dart)
as a marked copy of `fsrs` 2.0.1, with its provenance and re-sync recipe in `VENDORED.md`
next to it.

Why: the port needs patching, and **five behavioural differences** separate dart-fsrs 2.0.1
from py-fsrs 6.3.2 — the reference implementation. Each patch is marked `// PALABRA-PATCH Pn`
in the source:

- **P1** — the short-term stability floor must include `Hard`
  ([py-fsrs PR #155](https://github.com/open-spaced-repetition/py-fsrs/pull/155), in 6.3.2).
  Measured, not assumed: a Good followed by a Hard one minute later drops stability
  **3.2602 → 1.6644 (−48.9%)** under dart-fsrs 2.0.1's own defaults and **2.3065 → 1.3334
  (−42.2%)** under the weights we actually ship; patched, S is unchanged in both. Palabra
  requeues a failed card at `index + 4` *within the same session by design*, so this is not an
  edge case, it is the normal path for every word the user is currently struggling with — the
  unpatched algorithm would punish them for the extra practice.
- **P2** — the mean-reversion anchor `D0(Easy)` must be computed unclamped (**−4.7716**, not
  the clamped 1.0). Clamping moves the attractor of the entire difficulty series by 5.77, on
  every review, forever.
- **P3** — py-fsrs 6.3.2's retuned FSRS-6 weights, replacing dart-fsrs's older FSRS-5-era set
  (initial stability for Good: 2.3065 vs 3.2602).
- **P4** — the first-review guard is `||`, not `&&`; upstream's `&&` throws on a card with
  exactly one of stability/difficulty set, which is the branch every `fresh` unit takes.
- **P5** — `Random?` on the public constructor, so a session is reproducible from a seed
  without calling a `@visibleForTesting` member from `lib/`.

The "just pass different parameters" workaround was rejected as **silently unfaithful**: it
fixes P3 and nothing else, while P1, P2 and P4 are code paths, not numbers — the app would
claim FSRS-6 conformance while computing something else. Conformance is pinned by
`test/srs/fixtures/fsrs_vectors.json`, generated by py-fsrs 6.3.2 itself
([`tools/fsrs-vectors/`](../tools/fsrs-vectors/)), and `fsrs_conformance_test.dart` asserts our
weight constant is literal-equal to the vector file's.

**MIT obligation, and it is ours now.** The vendored file carries
`Copyright (c) 2022 Open Spaced Repetition` and MIT requires the notice to travel with the
copy. It ships as `app/assets/legal/MIT-fsrs.txt`, registered through `LicenseRegistry` in
`main.dart` so it appears in the app's own «Лицензии» screen. Copying the file did not create
that obligation — it made an existing one visible.

### 3. Grade derivation: what the user did, never what they say they felt

The grade is derived from correctness, tolerance tier, retries, hints and speed. Rules are
evaluated strictly in order and `grade_derivation_test.dart` pins the order and every
threshold, so changing 6s to 7s fails a test instead of silently reshaping every schedule.

- **Slow thresholds, per exercise:** mcProduction 5s · mcRecognition 6s · conjugationDrill 9s ·
  typedProduction 10s · cloze 12s, plus 300 ms per character over six for typed types, capped
  at 2×.
- **A sub-350 ms answer writes nothing at all** — no ReviewLog, no FSRS call, requeue. No
  human reads four Russian glosses in 350 ms; letting a fat-finger count as a fast correct
  would push the word weeks into the future.
- **`durationMs` is clamped at 120 s for grading and stored raw**, and the timer excludes
  audio playback.
- **Typed answers subtract time-to-first-keystroke** (capped at 8 s). A Russian speaker's
  phone sits in the Cyrillic layout, so every typed Spanish answer begins with a layout
  switch; charging the user for it would mark them slow for their own keyboard.
- **`ñ` is never folded.** `año`/`ano` is not a typo, and treating it as one is the single
  most embarrassing thing this app could do.
- **Tolerance tiers are Hard, never Again:** `accentOnly`, `typo` (edit distance 1, guarded so
  that a typo landing on another word the user already knows counts as wrong), and `synonym`
  (matched on Russian gloss prefix keys).

**Deviation NOT taken, deliberately.** A design proposed that `accentOnly` should be `Again`
*in conjugation drills specifically*. It is not implemented: it contradicts the locked
2026-07-10 rule that accent tolerance counts as Hard, and grading the same miss differently
depending on which screen it happened on is not a rule a user can learn. If accent precision
in drills ever matters, the fix is to stop offering accent tolerance for that exercise, not
to harden the grade behind the user's back.

### 4. Scheduling: one `due_at`, two predicates, two independent pacing knobs

- **Two due predicates on one column.** `learning`/`relearning` are due by exact instant with
  20 minutes of learn-ahead (their steps are measured in minutes and must mean minutes inside
  a 3–8 minute session). `fresh`/`review` are due by day. When FSRS returns a card in `review`,
  the stored `due_at` is **snapped back to the day cutoff** — otherwise a card reviewed at
  09:00 and scheduled "+2 days" is due at 09:00 two days later, and an 08:00 studier is a day
  late forever. The predicate lives in exactly two places that must agree, `PalabraScheduler.isDue`
  and the queue SQL, and the SQL takes its bounds from the scheduler rather than reimplementing them.
- **Day cutoff 04:00 local** (`AppSettings.dayCutoffHour`), so a 01:30 session belongs to the
  evening it started in.
- **`dailyNewUnitLimit` = 10** throttles *introductions*, via `IntroductionScheduler`, which
  derives a fresh unit's queue position from a live `COUNT(*)` and needs no new table. The
  review queue enforces the same budget a second time, per day, because fresh units are due
  by day: without that, a skipped day piles them up and the ~50-card session promise breaks
  immediately.
- **`dailyReviewLimit` = 40** caps review-state units in a session, oldest-due-first. Maximum
  session ≈ 50 cards.
- **The overdue count is never displayed anywhere.** Three weeks away must produce a normal
  session, not «412 просрочено» — the exact guilt mechanic the brief forbids. `review_queue.dart`
  does not even compute it.
- **Leeches at 6 lapses, never auto-suspended.** A flagged unit surfaces its `Source` context
  («где / от кого») on a lapse to re-anchor the memory differently. Dismissing the suggestion
  starts a refractory of four further lapses — which is why `leech_flagged_at_lapses` stores a
  count and not a boolean.

### 5. The seed comes from the BUNDLE. `seed_inbox.tsv` is not shipped — **deviation**

*Contradicts `DATA_MODEL.md`, which promised «First launch additionally loads
`seed_inbox.tsv`». That sentence is now corrected there.*

All 2920 bundle lemmas carry `in_seed = 1` with ranks 1–2920, so the TSV is a strict
duplicate — and a **lossier** one: its gloss column is a `;`-join, so `ir` reads
«идти; ехать» in the TSV where the bundle holds three separate senses (идти / ехать /
собираться). Importing it would collapse meanings on day one, which is precisely what a
sense-level model exists to prevent. The file stays in the repo as a pipeline artifact and is
no longer registered in `pubspec.yaml` assets.

**First run asks**, rather than deciding for the user: «500 самых частых» (default) · «Все
2920» · «Пока ничего». Measured against the shipped bundle: ranks 1–500 yield **496**
importable lemmas and the full list yields **2799**, because **121 senses ship with an empty
gloss** and each is its lemma's only sense — a word the app cannot ask about is skipped rather
than imported and silently graded Again. Everything lands as `inbox`, never straight into SRS.
The progress line reports the real number, not the round one.

Promotion arithmetic, for the strings that quote it: promoting the 500-slice creates **496**
units and promoting everything creates **2799** — one per meaning, nothing behind it. It used to
be 1186 and 5649, because each verb cascaded six presente forms; see entry 1 for why that
stopped. At 10 introductions a day the confirm sheet can state an honest last date instead of a
reassuring lie, and now the honest date is also the simple one.

`BundleBrowseScreen` in the Словарь tab is the permanent path to the rest, backed by a
`DismissedLemmas` table for «я это уже знаю».

### 6. Bundle v2: example sentences and grammatical gender

Rebuilt 2026-08-13 (`bundle_version = 2`, `built_at = 2026-08-13T15:14:22Z`, 1,413,120 bytes
≈ 1.35 MB). Counts from `meta`:

| | |
| --- | --- |
| lemmas / senses | 2920 / 5272 (5151 with a usable gloss) |
| conjugation forms | **v3: 58471 across 477 verbs** — 25 tenses, 123 forms for a regular verb (485 verb lemmas exist; 8 are OCR artefacts like `hablado` and `fueron`, not infinitives). Was 2850 across 475 verbs in v2 |
| example sentences | **512**, on 494 senses / 360 lemmas; 498 translated; **352 carry a blank** |
| gender filled | **1695** (868 masc · 807 fem · 20 common), 1004 cross-checked |
| IPA | 1438 lemmas |
| provenance | 2716 open-data · 204 ai-filled |

**Examples** attach to the **sense**, not the lemma — which meaning a sentence illustrates is
the whole point of a sense-level model. The blank is stored as a **span**
(`blank_start` inclusive / `blank_end` exclusive) rather than a pre-rendered `___` string:
the graded answer is the *surface form found in the sentence* (`hago`, not `hacer`), and only
a span preserves it. The blank renders as a fixed-width `_____` regardless of the answer's
length, because answer length is a free hint, and since our grade is derived from correctness
and speed rather than self-rated, a free hint does not merely flatter the user — it corrupts
the scheduler's input.

**Cloze coverage from open data is thin, and that is the honest number:** 360 of 2920 lemmas
(12.3%) have any example at all and only **265 (9.1%)** have one with a usable blank. Planning
documents quoted 514 sentences / 362 lemmas / 12.4%; the shipped artifact says 512 / 360 /
9.1% cloze-ready. No sentence is ever invented — a generated filler would need a runtime LLM,
which this app does not have and will not get — so cloze is simply ineligible for ~91% of
lemmas at first, and **the user's own captured context phrases are the mechanism that raises
it**.

**Gender was added** because for a Russian speaker learning Spanish it is one of the densest
error classes, the column already existed and was permanently null. It is derived from the
dump's `categories` with a suffix fallback, and the pipeline self-test asserts the two
derivations never disagree. 229 nouns still have no gender; the pipeline leaves them null
rather than guessing.

### 7. PDF import is **CUT** — deviation, and a reversal

*This reverses the 2026-06-26 "MVP scope: add PDF import" decision and removes step 6 from
the README build order. The dev-time OCR pipeline that BUILT the bundle is untouched.*

Four reasons, in order of weight:

1. **Licensing.** A runtime lemmatiser needs a surface-form → lemma index, and the usable open
   ones are **ODbL** — a second, incompatible share-alike obligation attached to the same
   shipped artifact that is already CC BY-SA. One file cannot honestly carry both.
2. **The network claim.** `pdfrx` pulls `http` and `url_launcher` into the dependency graph of
   an app whose headline promise is that it makes no network calls. `no_network_test.dart`
   fails on exactly this, at any depth of `pubspec.lock`, and that guard is worth more than
   the feature.
3. **Toolchain risk.** PDFium native builds are unvalidated here (see the Android note above),
   and the pure-Dart alternative is commercially licensed.
4. **It would find almost nothing.** Decisive, and easy to miss: **the bundle was built from
   the owner's four textbooks**. Importing those same PDFs into the app yields essentially no
   new words — the feature's first and best test case is the one case where it returns an
   empty list.

Cut with it: the `lemma_form` index, `ipa_fill.py`, both import-candidate tables, both
screens, `pdfrx` and `file_picker`. Kept from that design: the bundle v2 `example` table and
the four `ExampleSentences` columns. `SourceKind.pdfImport` stays in the enum — removing an
enum value is a migration for nothing, and a future import would want it back.

### 8. The listening exercise ships **opt-in**, not cut — deviation

*The synthesised plan cut it outright; that is reversed here.*

Cutting it while keeping TTS as a tap-to-hear affordance was inconsistent: both use the same
system voice, and if Android's TTS can fetch a voice over the network then the tap-to-hear
button has the same property. Resolution: `listening` ships as a sixth exercise type, eligible
only when `TtsService.isAvailable`, with **weight 0 at every stage of the default mix** —
reachable only by explicitly choosing it in the mode selector. The user opts in knowingly and
the default graded loop still never plays audio by itself.

The availability probe branches by platform: `isLanguageInstalled` is Android-only in
flutter_tts 4.2.5 and raises `MissingPluginException` on iOS, which a naive `catch → false`
would turn into "TTS is permanently invisible on iPhone".

The copy discipline that follows: the app may claim **it makes no network calls**, and must
not claim that no network activity can result from using it. A user-tapped Android system
voice is the OS's business, not ours, but pretending otherwise is a claim a user can catch.

### 9. UI stack: nothing that could be a package is one

- **No state-management package.** Drift `.watch()` streams + one `PalabraAsync<T>` wrapper +
  `ChangeNotifier`/`InheritedNotifier` for the single genuinely ephemeral thing (the review
  session). Every list in this product is a projection of the user DB and drift already gives
  an auto-invalidating stream per query; a state package would be a second cache over a cache
  that is already correct.
- **No `go_router`.** It earns its keep with web URLs, deep links and redirect guards, none of
  which exist here. Plain `Navigator` behind typed `PalabraRoutes` helpers; two routes need to
  return a value, which `Navigator.push<T>` gives for free. The future Siri/Share-Sheet entry
  points deliver a *string* over a method channel, handled by `HomeShellScope.captureText`,
  not by URL parsing.
- **Four tabs, capture as home:** 0 Слово · 1 Сегодня · 2 Инбокс · 3 Словарь, settings behind
  a gear. Lazily materialised `IndexedStack`; deep routes pushed on the root navigator.
- **Russian UI via ARB + gen_l10n**, one `app_ru.arb`, locale forced to `ru`. Code, comments
  and docs stay English.
- **Light theme only.** `darkTheme` points at the light theme deliberately: without it a phone
  in dark mode gets Material's default dark scheme, which is not this product's palette.
- **Bundled Literata + Inter as committed OFL assets** (variable fonts, true italic
  mandatory). **`google_fonts` is permanently forbidden** — it fetches over HTTP on first use.
  This was a correctness bug, not polish: the previous theme asked for `Georgia` with a
  `Literata` fallback and **neither exists on Android**, so "Spanish words are always italic
  serif" — the single most identity-defining rule in the product — silently evaporated on half
  of target devices.
- **IPA renders in Inter, and that is a constraint, not a style choice.** Measured against the
  shipped bundle: of the 1438 lemmas carrying IPA, **Literata is missing 22 of the characters
  they use** — ɾ (443 occurrences), ʎ, ɣ, ʃ, ɲ, ʝ, the U+0361 tie bar and 15 more — so **37%
  of the bundle's IPA strings would render as tofu** in the serif. Inter lacks only six
  combining diacritics, affecting 3%, and `PalabraTypography.ipaFallback` exists for exactly
  those six.
- **A grep test fails the build** if any file under `lib/src/features/**` constructs a raw
  `TextStyle`, `Color(0x` or `fontFamily:`. Crude, but with one developer and no design review
  it is the only mechanism that holds.

### 10. Local export/import is the only recovery path

There is no server and no sync, so the copy on the phone is the only copy of the archive in
existence. Two layers, and both are needed:

1. **Platform backup, made correct.** Android `dataExtractionRules` + `fullBackupContent`
   including the user DB and *excluding* the regenerable 1.35 MB dictionary copy (it was being
   backed up pointlessly against the user's iCloud quota); iOS `NSURLIsExcludedFromBackupKey`
   via a ~20-line MethodChannel; a WAL checkpoint on `AppLifecycleState.paused`.
2. **A user-driven `.palabra` zip** through the system share sheet. The database is produced
   by `VACUUM INTO`, never by copying the file — a live WAL-mode database keeps recent writes
   in a sidecar, so a plain copy is silently missing the last session, for exactly the user who
   needed a backup. **Import replaces, never merges**, behind a typed confirmation and an
   automatic pre-import safety copy: reconciling two divergent FSRS schedules needs the sync
   machinery this product deliberately does not have, and a merge that guesses produces review
   histories that are wrong in ways nobody can see.

**The trade-off is said out loud rather than hidden.** Settings opens with «Все ваши слова
хранятся только на этом устройстве. Ни один байт не уходит в сеть. Резервная копия — на вас.»
immediately above the export button and the date of the last export. Stating the weakness next
to the fix converts it into the strongest trust signal the app has; a one-time scary modal is
dismissed and forgotten, and saying nothing leaves a total silent failure mode.

### 11. Identity, licensing and attribution

- **App identity is `com.koolzone.palabra`** on both platforms (it was the Flutter template
  default before).
- **The whole bundle is redistributed under CC BY-SA 4.0**, including the 204 ai-filled senses
  and the algorithmically generated conjugations we own outright. Mixing licences inside one
  SQLite file would produce an artifact nobody downstream could reason about; putting all of it
  under the strictest applicable term costs nothing and makes the file unambiguous. Details and
  the compliance checklist: [`legal/BUNDLE_LICENSE.md`](legal/BUNDLE_LICENSE.md).
- **Attribution is offline.** The full CC BY-SA 4.0 text ships as an asset, because an app that
  makes no network calls cannot satisfy attribution with a URL. Source URIs are rendered as
  *selectable text, never tappable links* — a link that launches a browser would break the
  no-network promise on the one screen whose entire subject is honesty.
- **Copy discipline that is factually load-bearing:** `frequency_rank` comes from the owner's
  *Nuevo español en marcha* A1–A2 textbooks, so every UI string says «частых в учебниках
  A1–A2» and never «самых частых слов испанского». `pizza` sits at rank 1500 in this bundle,
  which makes the broader claim visibly false the first time anyone scrolls the browser.

### 12. Cut from this push, with reasons

| Cut | Why |
| --- | --- |
| **PDF import** | See §7. Reverses 2026-06-26. |
| **Audio & photo capture, geolocation** | The `Source` columns exist and are written by nothing. Each needs a permission prompt, a media lifecycle and a backup story; shipping the columns keeps the schema honest without shipping half a feature. **Consequence, stated plainly: the brief's "contextual return" is materially thinner than designed — a text-only «где / от кого» line instead of the speaker's voice.** |
| **Notifications** | A daily reminder is the first step toward the streak-guilt mechanic the brief forbids, and the product's promise is a quiet archive. Nothing about the SRS needs a push. |
| **Dark mode** | The palette is the identity (terracotta, cream, espresso) and a dark variant is a second design system to keep correct, not a colour flip. |
| **Statistics dashboard** | Every number it would show is a scoreboard. `ReviewLogs` keeps the raw history, so an honest version can be built later from real data instead of guessed metrics. |
| **Sync / accounts / server** | Unchanged from 2026-06-26. Export/import is the recovery story. |
| **Rolling weekly snapshots** | Disk cost and a second restore path for a case the export already covers. |
| **`StarterChips` triage UI** | Four separate surfaces for "get more words in" is three too many. One line on the capture empty state links into the bundle browser. |
| **`BundleSyncService` + `AppSettings.bundleDataVersion`** | A new bundle only ever arrives with a new app version, which always carries a migration — so the example backfill lives in `onUpgrade` and the version column is unnecessary state to keep in step. |

### 13. Already recorded on 2026-08-13, restated because the code depends on both

`frequency_rank` lives on **Lemma**, not Sense (frequency is computed per lemma; no per-sense
data exists to fill a Sense-level column with), and `part_of_speech` is **free text**, not an
enum (the bundle inherits Wiktionary's open-ended, multi-valued tagging: 27 distinct values,
of which 129 lemmas carry a multi-valued one — `adj|noun` alone on 83 of them; a closed enum
would mean discarding real data).

---

## 2026-08-13 — App scaffolded; repo layout and toolchain

**Built:** the Flutter app now exists and runs. Drift schema for the whole data model,
`LocalDictionaryProvider` (offline lookup in the bundle), copy-on-capture into the user DB,
and the capture screen. 19 tests, run against the **real shipped bundle** rather than fixtures,
so they fail if the dictionary regresses. Flutter 3.47.0, drift 2.34.

**Repo layout:** the app lives in **`app/`**, a sibling of `docs/` and `tools/` — not at the
repo root. Consequence: the dictionary artifacts moved to `app/assets/dictionary/`, because
Flutter cannot bundle assets from outside the package directory. The pipeline is unaffected
(it writes to a scratch dir and the artifacts are copied in).

**Toolchain:** Flutter installed **native arm64** via `/opt/homebrew`, not the x86_64 build the
Rosetta shell picks up by default from `/usr/local`. Also updated CocoaPods 1.9.3 → 1.17.0,
which the native plugins need. To use them: `export PATH="/opt/homebrew/bin:$PATH"`.

**Open, deliberately not decided yet:** conjugation units are created at *capture* time with
`status = inbox` (six extra Inbox rows per verb). Whether they should instead appear on
*promotion*, and whether promoting a verb should cascade to its forms, is a question for the
triage step (build order #5) — the answer depends on how triage actually feels to use.

> **RESOLVED 2026-08-14: at promotion, cascading.** Capture no longer creates conjugation units
> at all; the migration deletes the ones it already made.
>
> **RE-RESOLVED 2026-08-17: lazily, when a form is first practised.** The bundle grew to the full
> paradigm and 123 forms per verb made any bulk creation a flood. See §1 of the 2026-08-14 entry,
> rewritten there rather than duplicated here.

## 2026-07-10 — Free-first, fully-bundled architecture (no servers)

**Decision:** Palabra runs at **zero recurring cost with no servers** — everything the
app needs is in the bundle, fully offline. This removes the only paid item from the
concept: the **live LLM enrichment proxy is dropped**. Full design:
[`superpowers/specs/2026-07-10-free-bundled-architecture-design.md`](superpowers/specs/2026-07-10-free-bundled-architecture-design.md).

- **Enrichment** = offline lookup in a bundled read-only `dictionary.sqlite`, behind an
  `EnrichmentProvider` interface. Only `LocalDictionaryProvider` is built; a paid
  `RemoteLlmProvider` premium is a future seam only (no server, no code now).
- **bundled↔user DBs**: copy-on-capture (reference rows copied into the user DB on
  capture) — keeps the single-DB model + sync-readiness intact.
- **Dictionary source (hybrid):** open data first — es→ru glosses from Russian
  Wiktionary via kaikki.org (Wiktextract, CC BY-SA); lemmatization via
  michmech lists; frequency from the owner's A1/A2 textbooks. Dev-time LLM only fills
  genuine gaps the open data lacks; **all output baked into the bundle, no runtime LLM.**
- **Bundle scope:** driven by the textbook vocabulary (no fixed target).
- **OCR (scope change):** the seed PDFs are scans, so **dev-time** OCR (Tesseract `spa`)
  is in scope; runtime/in-app OCR stays out.

**Built 2026-07-10:** `app/assets/dictionary/dictionary.sqlite` — 2920 lemmas (2716
open-data + 204 ai-filled), 5272 senses, es→ru, ~908KB; `seed_inbox.tsv` (2920 Inbox
candidates); plus 2850 presente conjugation forms across 475 verbs (algorithmic,
`conjugation` table). Pipeline: [`tools/dictionary-pipeline/`](../tools/dictionary-pipeline/).
Data-side build complete; app-side pending Flutter SDK install.

> **Superseded 2026-08-13 by bundle v2** (examples + gender, 1.35 MB) and **2026-08-14:
> `seed_inbox.tsv` is NOT shipped** — the seed import reads the bundle instead, because the
> TSV is a lossier duplicate of it. See §5 and §6 of the 2026-08-14 entry.

## 2026-07-10 — Review: grading derived from result; exercise types + mix mode

**Decision:** FSRS grade is **derived from the test result** (correct+fast → Good,
slow/hint/2nd-try → Hard, wrong → Again; 3-grade default, optional "Easy" tap), not
Anki-style self-rating. Typo/accent tolerance counts as Hard, not Again.

**Exercise types (MVP):** MC recognition (es→ru), MC production (ru→es), typed
production, cloze-in-context, listening (Source audio / on-device TTS), conjugation
drill. Plus a **mode selector** and a default **mix mode** (per due unit, pick an
eligible type; new units favor easier types, matured units harder ones). All offline,
free. Recognition is delivered as multiple-choice (auto-gradable). See the design spec.

> **As shipped (2026-08-14):** all six exist; **listening carries weight 0 in the default
> mix** and is reachable only through the mode selector (§8). "Typo/accent tolerance counts
> as Hard" survived intact, including in conjugation drills, where a proposal to harden it to
> Again was rejected (§3). Difficulty grows *within* a type by stage (cloze choice→typed at
> master, conjugation choice→typed at consolidate) rather than by adding enum values.

## 2026-06-26 — MVP scope: add PDF import

> **REVERSED 2026-08-14 — PDF import is CUT.** Licensing (an ODbL lemma-form index on a
> CC BY-SA artifact), the network claim (`pdfrx` pulls `http` + `url_launcher`), unvalidated
> native builds, and the fact that the bundle was built from the very PDFs it would import.
> Full reasoning in §7 of the 2026-08-14 entry. Dev-time OCR is unaffected. The "import
> candidate tables" this entry promised were never built and are gone from `DATA_MODEL.md`.

**Decision:** Add **PDF upload / import** to the MVP (V1) capture sources.

**Flow:** upload a PDF → extract text → lemmatize → filter out already-known → show candidate
new words → user reviews → selected words land in the Inbox.

**Scope note (to keep MVP achievable):** start with **text-based PDFs** (direct text extraction).
**Scanned / image-only PDFs need OCR** — heavier; treat as a fast-follow, not the first cut.

**Implication:** this pulls forward the text → lemmatize → filter-known → candidate-review
pipeline that the brief (§6) tied to V2 recording capture. For PDF/text it is more tractable
than audio (no STT) and the same pipeline later serves recordings/photos. Adds a small set of
"import candidate" tables feeding the existing Lemma/Sense/Unit core (see DATA_MODEL.md).

---

## 2026-06-26 — Conjugation: auto-create learning units (supersedes brief "user pick")

**Decision:** When a verb is added, its generated conjugation forms become learning units
**automatically** — no manual per-form picking.

**Guardrail (important):** auto-creating units for *all* tenses would flood the SRS deck (dozens
of forms per verb). MVP generates **presente indicative only** (6 forms/verb), matching the brief.
When more tenses are enabled later, add a cap or a per-tense toggle so the deck stays manageable.

> **Still stands; only the TIMING moved (2026-08-14).** "When a verb is added" now means *when
> its sense is promoted*, not when it is captured: the units are created directly as `active`,
> one day behind the parent, and never enter the Inbox. Auto-creation with no per-form picking
> is unchanged, and there is now a settings toggle plus a per-verb switch. See §1 of the
> 2026-08-14 entry.

---

## 2026-06-26 — Platform: cross-platform (supersedes brief §7 "iOS-first")

**Decision:** Build Palabra as a **cross-platform** app (iOS + Android from one codebase),
not iOS-first native.

**Status:** Decided by owner. Framework: **Flutter** (confirmed 2026-06-26).

**Why Flutter is recommended:**
- The "Palabra Editorial System" design (warm terracotta, italic serif for Spanish words,
  calm non-native look) is custom-rendered — Flutter's pixel-perfect canvas fits it better
  than native-widget theming.
- Mature local-first storage (Drift / SQLite, `sqflite`), good offline story.
- Single rendering pipeline → consistent look across platforms.

**Trade-off accepted:** The system integrations that the brief calls critical for the
"capture ≤ Notes" positioning — Siri / App Intents, Share Sheet, home & lock-screen widgets,
CarPlay, Apple Watch, on-device STT/OCR — are **harder** cross-platform. They need native
platform channels / per-platform plugins, and some (CarPlay, Watch) are effectively native
work regardless of framework. Plan: implement the capture core in Dart; add system entry
points as thin native plugins per platform, prioritizing iOS first within the cross-platform app.

**Implications for the stack (tentative, pending framework confirmation):**
- UI/logic: Flutter (Dart) — or React Native if reversed.
- Local DB: Drift / SQLite (local-first, offline-first).
- Sync: TBD — iCloud is iOS-only, so a cross-platform app needs a different sync strategy
  (platform cloud per-OS, or a thin sync service). **Revisit brief §6 "sync via iCloud".**
- LLM proxy: Cloudflare Workers / Vercel (unchanged from brief).
- STT/OCR/TTS: on-device via platform plugins where available; cloud as premium (unchanged).

**Follow-ups opened by this decision:**
- Confirm Flutter vs React Native.
- Redesign the sync approach (iCloud assumption no longer holds across platforms).
- Decide native-integration priority order (likely iOS system features first).

---

## 2026-06-26 — Framework: Flutter (confirms cross-platform decision above)

**Decision:** Flutter (Dart). React Native dropped.

**Why:** custom editorial UI renders better on Flutter's canvas; mature local-first storage
(Drift/SQLite); single rendering pipeline for consistent look across iOS/Android.

---

## 2026-06-26 — SRS algorithm: FSRS

**Decision:** Use **FSRS** (Free Spaced Repetition Scheduler) as the review scheduler, not
SM-2 or a custom algorithm.

**Why:** modern open standard, better-calibrated intervals than SM-2, well-documented.

**Implications:** each `LearningUnit` carries FSRS memory state — **stability (S)**,
**difficulty (D)**, last review timestamp, and due date. Reviews record a grade
(again / hard / good / easy) that updates S and D. Plan to use a Dart FSRS implementation
(e.g. an `fsrs` package) or port the reference algorithm. Default parameters at first;
per-user optimization is a later optimization, not MVP.

> **Settled 2026-08-14: VENDORED, not depended on.** `fsrs` never enters `pubspec.yaml`; the
> algorithm is a marked copy with five patches that bring it in line with py-fsrs 6.3.2, and
> the MIT notice ships in-app. See §2 of the 2026-08-14 entry.

---

## 2026-06-26 — Sync: none for MVP (supersedes brief §6 "iCloud sync")

**Decision:** **No sync at all for now.** All data lives only on the user's device.
This resolves the iCloud-is-iOS-only problem by deferring sync entirely.

**Why:** simplest path; matches local-first and privacy principles; avoids a cross-platform
sync design before there's a product to sync.

**Implications:**
- Single-device, offline-only. No accounts, no cloud, no backup at MVP.
- The Groups (shared decks) mode is therefore out of scope until sync exists — consistent
  with it being a later roadmap version.
- Design the local schema so a sync layer can be added later (stable IDs, updated-at
  timestamps, soft deletes) without a rewrite — but build none of it now.

---

## 2026-06-26 — Name: keep "Palabra" for now

**Decision:** Proceed under the working name **Palabra**. Not a final commitment; revisit
(and check domains / App Store availability) before any public launch.

---

## Open (not yet decided)

- **The licence of the app's own source code** — no `LICENSE` file exists; see the block at
  the top of this file. Blocks publishing the repository.
- **The Android toolchain** — unconfigured, never built; see the block at the top of this
  file. Blocks any Android release claim.
- **Groups server layer** — out of scope until sync exists (see sync decision above).
- **Auth & monetization** — deferred; MVP is local, no auth.
- **Media capture (audio / photo / place)** — the `Source` columns are shipped and unwritten.
  Deciding this decides how close the product gets to the brief's "contextual return".
