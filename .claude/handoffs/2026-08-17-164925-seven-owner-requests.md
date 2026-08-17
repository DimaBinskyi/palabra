# Handoff: Seven owner-requested changes to the review loop, capture and audio — done, tested, on the phone

> Continues from [2026-08-17-144040-palabra-mvp-on-device.md](2026-08-17-144040-palabra-mvp-on-device.md).
> That handoff's «Next Steps» are NOT what this session did — the owner arrived with
> seven concrete complaints instead, and those took the session. See
> [Deferred Items](#deferred-items) for what is still outstanding from it.

## Session Metadata
- Created: 2026-08-17 16:49:25 local
- Project: `/Users/admin/Documents/dev/palabra`
- Branch: `main` (clean at `b7b8cda` when the session started)
- Session duration: ~2h
- **State: all seven items implemented, 705 unit/widget tests + 58 integration tests green,
  release build installed on the owner's iPhone. NOTHING IS COMMITTED.**

## Current State Summary

The owner used the app and sent seven separate requests in Russian, one at a time, while work
was already in progress. All seven are implemented and verified; the working tree holds 29
modified files and 3 new paths, **uncommitted**. A signed iOS release was built and installed
in place on the owner's iPhone 15 Pro Max via `devicectl` (data preserved). The last exchange
was the owner asking whether the app has review reminders — it does not, by a logged decision
— and asking for the build, which was delivered.

The immediate next action is almost certainly **to commit this work**, which has not been
done and was not asked for. See [Immediate Next Steps](#immediate-next-steps).

## Architecture Overview

Nothing structural changed. What this session had to understand, and what a resuming agent
needs:

- **The exercise engine is four collaborating pure classes** plus the session controller on
  top: `ExerciseEligibility` (what a unit CAN be asked) → `ExerciseSelector` (a weighted draw
  over the eligible set, per stage) → `ExerciseBuilder` (one candidate in, one question out,
  seeded from a stable FNV-1a of `(unitId, sessionSeed, questionIndex)`) →
  `ReviewSessionController` (the queue, the requeues, the tally). "Mix mode is monotonous"
  turned out to live entirely in `ExerciseSelector.stageWeights`, not in the controller.
- **`ReviewRepository.recordAnswer(schedules:)` is the single write path into FSRS**, and
  `schedules: false` was already the mechanism for an in-session re-exposure: one
  `review_logs` row with `new_stability: null`, no scheduler call, no change to the unit.
  **That existing flag is what made repeat practice cheap and safe** — practice needed no new
  write path, just a queue and a flag.
- **`new_stability IS NOT NULL` is the app's one discriminator** between "a review happened"
  and "this is evidence". `LearningUnits.reps`, `ReviewQueue.introducedToday()` and
  `ReviewRepository.statsForToday()` all count exactly that predicate. Anything that must not
  spend the day's pace must write with `schedules: false`.
- **There are two platform channels now**, both hosted in the Runners rather than in plugins:
  `palabra/backup` (iOS only, backup exclusion) and the new `palabra/sound`.

## Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `app/lib/src/domain/review/exercise_selector.dart` | The weighted draw, the stage table, the dampers | **The whole of the «микс скучный» fix.** The table IS the product decision; do not tune it without reading the comment |
| `app/lib/src/features/review/review_session_controller.dart` | Session loop; now also the `practice` flag | The `schedules:` expression in `submit()` is the safety property of practice — the `!practice &&` guard is first on purpose |
| `app/lib/src/data/review_queue.dart` | Both queues: `build()` (what is due) and the new `practiceEntries()` (what today already asked) | The handoff before last called this file "subtle, well-commented, do not simplify". Still true |
| `app/lib/src/platform/answer_sounds.dart` | Dart side of the sound channel + the `debugPlayer` test seam | Explains at length WHY this is a channel and not an audio package. Read before "simplifying" it to `SystemSound` |
| `app/ios/Runner/AppDelegate.swift` | Hosts both channels; caches two `SystemSoundID`s | The only Swift in the project |
| `app/android/app/src/main/kotlin/com/palabra/palabra/MainActivity.kt` | Android sound host via `SoundPool` | Was a 5-line stub before this session |
| `tools/sounds/generate.py` | Generates the two committed WAVs; stdlib only | The sound design as arguable code rather than two opaque binaries |
| `app/lib/src/features/capture/capture_screen.dart` | Capture; `_syncWithShell` now owns the launch-focus rule | Three-clause focus condition, each clause a different past bug |

## Key Patterns Discovered

Everything the previous handoff said about house style holds. Two additions this session
learned the hard way:

- **The repo is NOT `dart format`-clean.** `dart format --output=none --set-exit-if-changed
  lib test integration_test` reports **25 files changed**, most untouched by this session.
  Running `dart format` broadly would bury a real diff in unrelated churn. The rule used
  here: check whether a file was format-clean AT HEAD, and only format the ones your edits
  regressed. Five files needed it this session.
- **Platform seams get an injectable override, not a mock channel.** `AnswerSounds.play`
  short-circuits off iOS/Android, so on a developer Mac the channel is never invoked and a
  `setMockMethodCallHandler` would observe nothing. `@visibleForTesting static SoundPlayer?
  debugPlayer` is the pattern that actually works, and it mirrors the existing `TtsEngine` /
  `ArchiveSharer` seams.

## Tasks Finished

- [x] **1. Slower speech.** iOS rate 0.45 → 0.38. **Found a latent cross-platform bug while
      doing it:** `flutter_tts` passes the rate straight through and the scales differ — on
      iOS 0.5 is `AVSpeechUtteranceDefaultSpeechRate`, on Android **1.0 is normal**. One
      shared constant was "slightly slow" on iPhone and a drawl on Android. Now
      `TtsService.iosSpeechRate = 0.38` / `androidSpeechRate = 0.7`, chosen by
      `rateFor(android:)`.
- [x] **2. Mix mode serves varied exercise shapes.** Root cause was `stageWeights`: at
      `introduce` (which a fresh archive is almost entirely) recognition held 60 of 90 points
      with typing on 5 and cloze on **0**, so ~90% of a new session was "pick the
      translation". Now 35/25/18/12. Dampers strengthened too: `recentWindow` 2 → 3,
      `recentPenalty` 0.6 → 0.45, plus a new harder `previousPenalty = 0.25` applied
      exclusively to the type asked immediately before. Back-to-back repeats went from ~55%
      to <13%.
- [x] **3. Capture every meaning at once.** «Добавить все N значений» under the sense list,
      only when the lemma has >1 usable sense. Loops `captureSense` sequentially (the first
      call copies the lemma the rest then find), attaches a `Source` per unit, and reports
      only what was NEW.
- [x] **4. No keyboard on launch.** `_syncWithShell` gained a `_firstSync` guard. Focus is
      still taken on the edge BACK into the tab and after a save.
- [x] **5. Right/wrong answer sounds.** New `palabra/sound` channel + two generated WAVs
      (rising fourth ~234ms, falling minor third ~294ms, both quiet). Hooked in
      `review_session_screen._playAnswerSound`, keyed on `AnswerFeedback` **identity** so it
      fires once per answer. Mis-taps and rejected writes are silent.
- [x] **6. Autofocus the typed-answer field**, reversing a deliberate decision whose comment
      was updated with the reason the old argument lost.
- [x] **7. Repeat practice in «Сегодня».** New `ReviewQueue.practiceEntries()` (words today
      already asked, risk-first, sibling-spaced, capped by `dailyReviewLimit`),
      `ReviewOverview.practiceSize`, a `practice` flag threaded route → screen → controller,
      and a «Ещё раз» text button that appears only once the day has an answer.
- [x] Built, signed and installed the iOS release on the owner's phone in place.
- [x] Answered the owner's notification question from the code and the decision log.

## Files Modified

29 modified, 3 new. Grouped rather than listed line by line; `git diff` is authoritative.

| File(s) | Changes | Rationale |
|------|---------|-----------|
| `app/lib/src/domain/speech/tts_service.dart` | Platform-aware rate constants + `rateFor` | Item 1, and the Android scale bug |
| `app/lib/src/domain/review/exercise_selector.dart` | `stageWeights` rebalanced; `previousPenalty` added; `recentWindow` 3 | Item 2 |
| `app/lib/src/data/review_queue.dart` | `+practiceEntries()` (~100 lines) | Item 7 |
| `app/lib/src/data/review_repository.dart` | `ReviewOverview.practiceSize` + one query in `overview()` | Item 7; a button that cannot lie |
| `app/lib/src/features/review/review_session_controller.dart` | `practice` field, `_practiced` counter, `_noteUnsettled` split out of `_tally`, `schedules:` guard, requeue on `wasWritten` | Item 7 |
| `app/lib/src/features/review/review_session_screen.dart` | `practice` param; `_sounded` + `_playAnswerSound` | Items 5, 7 |
| `app/lib/src/features/review/review_home_screen.dart` | `_startPractice` + the «Ещё раз» block | Item 7 |
| `app/lib/src/features/review/review_summary_screen.dart` | Practice headline, "schedule did not move" line, practice-specific shaky line | Item 7 — a practice run must not promise «они придут завтра» |
| `app/lib/src/features/review/exercise_views.dart` | `autofocus: !answered` | Item 6 |
| `app/lib/src/features/capture/capture_screen.dart` | `_captureAllSenses`, the bulk button, `_firstSync` | Items 3, 4 |
| `app/lib/src/navigation/palabra_routes.dart` | `reviewSession(practice:)` | Item 7 |
| `app/lib/src/l10n/app_ru.arb` (+2 generated files) | 7 new keys | Items 3, 7 |
| `app/pubspec.yaml` | `assets/sounds/` | Item 5 |
| `app/ios/Runner/AppDelegate.swift` | `palabra/sound` host, `AudioServices` | Item 5 |
| `app/android/app/src/main/kotlin/com/palabra/palabra/MainActivity.kt` | `palabra/sound` host, `SoundPool` (was a stub) | Item 5 |
| **NEW** `app/lib/src/platform/answer_sounds.dart` | Channel + `AnswerSound` + `debugPlayer` seam | Item 5 |
| **NEW** `app/assets/sounds/correct.wav`, `wrong.wav` | The two cues | Item 5 |
| **NEW** `tools/sounds/generate.py` | Reproducible generator | Item 5 |
| 8 test files + 1 golden | 20 new tests; 5 contracts inverted on purpose | Below |

**Tests whose CONTRACT was deliberately inverted** (a resuming agent should not "fix" these
back): `capture_screen_test` «is NOT taken on launch»; `navigation_test` «opens on Слово, and
does not open the keyboard»; `capture_flow_test` reachability (rewritten to tap the field
before asserting the drag-dismiss); `exercise_builder_test` «the stage a unit is at drives
what it is asked»; `exercise_selector_test` introduce-distribution and damper tests. The
`capture_hit@1x.png` golden was regenerated because `foro` has six senses and now shows the
bulk button.

## Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Sounds via a method channel + committed WAVs | `SystemSound`; add `audioplayers`/`just_audio`; native channel | `SystemSound` **cannot** do it: on iOS `click` is the keyboard click, `tick` the picker tick, `alert` is ignored on mobile — two near-identical clicks cannot mean right vs wrong (verified in the Flutter engine source). A package would be the first new plugin in a dependency list every entry of which was argued against the no-network rule. The channel is ~40 lines of Swift / ~30 of Kotlin against the existing `palabra/backup` precedent |
| Practice = the words today ALREADY asked | all active units; only failed ones; today's words | The owner's words were «проходить одни и те же слова несколько раз». Also makes the offer self-gating: no answers today ⇒ no button |
| Practice writes `schedules: false` | schedule normally; write nothing at all | Scheduling twice for one recall corrupts `elapsed_days` and inflates stability. Writing nothing would lose the evidence — the logs are the only data a future FSRS re-optimisation could use |
| `practiceSize` is a real query on every overview pulse | derive from `stats.reviewed > 0` | A word answered today and then suspended would otherwise offer a button that opens an empty session |
| Two TTS rate constants, not one | keep one shared value | The scales are not comparable; one constant is wrong on one platform and the symptom is only ever *heard* |
| Rebalanced the stage table rather than adding a coverage damper | compounding session-usage penalty; round-robin; reweight | A compounding damper still left recognition ~7:1 ahead over a 10-card run, because the mass was in the table. Fixing the table is also the honest fix — the old numbers said "mostly recognition" and meant "only recognition" |
| Sounds always on, no setting | add an `AppSettings` column | Not asked for, and it would need a schema migration. Flagged to the owner instead |
| Practice keeps the `again` requeue | drop it (it was gated on `write == scheduled`) | Ending a failed word on something you get right is the point of drilling. Changed the gate to `result.wasWritten`; the per-unit cap keeps the run finite |

## Immediate Next Steps

1. **Commit.** The tree has 29 modified files and 3 new paths and nothing is staged. The
   owner never asked for a commit, so none was made — but this is a lot of verified work to
   leave loose, and `git status` is the first thing to resolve. Suggested split, matching the
   repo's one-concern-per-commit history: (a) mix-mode variety + the TTS rate, (b) capture:
   all-senses + no launch keyboard, (c) answer sounds including both Runners and the
   generator, (d) repeat practice. Each of (a)–(d) has its own tests.
2. **Keep the `dart format` discipline** described in Key Patterns for anything new. Do not
   format the repo wholesale.
3. **Ask the owner about the two open product questions** in Blockers below (notifications, a
   sound toggle) before building either.

## Blockers/Open Questions

- [ ] **Question: does the owner want review reminders after all?** They asked whether the app
      has them. It does not, and `DECISIONS.md` §12 cuts them as "the first step toward the
      streak-guilt mechanic". **But the BRIEF does not forbid them** — `PROJECT_BRIEF.md` §3
      says «Notifications are functional only ("12 words to review today")». The cut was an
      implementation-time judgement, and that discrepancy was pointed out to the owner. If
      they say yes: a local-notification package (no network), text that states a fact and
      never a debt, and no overdue count (there is no API for one and `ReviewRepository`
      documents that there never will be).
- [ ] **Question: a settings toggle for the answer sounds?** Offered; no answer yet. Needs an
      `AppSettings` column and therefore a schema v2→v3 migration.
- [ ] **Deadline, not a blocker: the free provisioning profile expires 2026-08-21 18:32 UTC**
      — four days after this session. The app on the owner's phone stops launching then.
      Either reinstall weekly or move to a paid Apple Developer account. The owner has been
      told.

## Deferred Items

- **The previous handoff's own next steps were not touched** and remain open: Android has
  never run on a physical device (the Kotlin written this session compiles and builds a debug
  APK, but `SoundPool` playback is unverified on real hardware); `android/key.properties` is
  missing, so `tools/verify_release.sh` still fails its one Android upload check.
- **The first Android sound per launch may be dropped.** `SoundPool.load` is asynchronous and
  a play issued before the decode finishes is silently discarded. Documented in
  `MainActivity.kt`; an `OnLoadCompleteListener` plus a pending-play queue was judged
  disproportionate for the first answer of a session.
- **No `DECISIONS.md` entry was written for this session's reversals.** Four of the seven
  items overturned decisions that file or the code argued for in prose. The code comments were
  updated; the decision log was not. Worth an entry if the owner wants the history legible.
- No golden for «Сегодня» in the practice state (there is no review-home golden at all in this
  repo; adding the first one was out of scope). The state is covered by a widget test.

## Important Context

**The owner drives this by using the app and reporting what is wrong, in Russian, often
mid-turn.** Seven requests arrived across this session, three of them after work had already
started. Expect to re-plan; expect requests that contradict comments in the code. Four of the
seven explicitly reversed decisions the codebase argued for at length. **The right move was to
make the change AND rewrite the comment with the reason the old argument lost** — not to leave
a stale rationale sitting above changed behaviour, and not to push back twice.

**Two of the seven were paired opposites and must stay that way:** no keyboard when the app
opens (item 4), but the keyboard immediately in a typed exercise (item 6). A future
"consistency" cleanup that unifies them breaks one of the owner's explicit requests.

**Practice must never schedule.** This is the one invariant in this session's work whose
violation would be silent and destructive: it corrupts the only review history the user will
ever have (no server, no sync). `review_session_test.dart` has a test literally named
`WRITES NO SCHEDULE — the whole safety property` that snapshots every `learning_units` row and
every scheduled log before and after a practice run. If it ever fails, stop.

**The mix weights are now the owner's stated preference, not a derivation.** They said «в
основном это выбрать перевод, я хочу чаще разные режимы». If someone later argues the
introduce stage should lean harder on recognition for pedagogical reasons, that is a
conversation with the owner, not a refactor.

## Assumptions Made

- **Practice = today's answered words** (not all active units). Stated to the owner in the
  summary; not explicitly confirmed by them.
- **`androidSpeechRate = 0.7`** is a reasoned guess at "clearly slower than native, still
  natural" on Android's 1.0-is-normal scale. It has never been heard on an Android device. It
  is numerically *faster* than the old 0.45, which was called out to the owner.
- **The sound design** (rising fourth / falling minor third, ~0.3 peak) was chosen to fit the
  product's no-reward-no-punishment voice. Nobody has confirmed they sound right — the audio
  was verified to *register and play*, not to be pleasant.
- **The cloze weight of 12 at `introduce`** assumes a choice-input cloze is a fair first
  question for a new word. It is, per `inputFor` (cloze is typed only at `master`), but it is a
  judgement.

## Potential Gotchas

Everything in the previous handoff's gotchas still applies. New ones:

- **`tools/verify_release.sh` rebuilds iOS with `--no-codesign`**, overwriting a signed
  `app/build/ios/iphoneos/Runner.app`. Run the gate FIRST, then `flutter build ios --release`,
  then install — in that order, or you will try to install an unsigned app.
- **`flutter install` uninstalls first and wipes the owner's archive.** Use `xcrun devicectl
  device install app --device 9A6B2CBD-… <Runner.app>`. (Already in the previous handoff; it
  matters more now that the owner has real data on the phone.)
- **Do not run two `flutter test -d <simulator>` invocations at once, and do not kill one
  mid-flight.** Doing so made `settings_flow_test` report T3/T4/T5 as failures; all 11 passed
  when re-run in isolation. A "failing" integration suite may be this, not a regression.
- **`app/test/golden/failures/` is tracked in git** and holds committed artifacts from earlier
  sessions. `--update-goldens` rewrites some of them and a naive `rm -rf` deletes files that
  were already committed. Restore with `git checkout -- test/golden/failures/`.
- **The skill scripts under `~/.claude/skills/session-handoff/scripts/` mostly do not run
  here** — `list_handoffs.py` and `check_staleness.py` use `X | None` runtime annotations and
  the only Python is 3.9.6. `validate_handoff.py` does run. This handoff was written by hand.
  (`tools/sounds/generate.py` is fine: it has `from __future__ import annotations`.)
- **`validate_handoff.py` only matches `#` and `##` headings**, so `###` subsections are
  invisible to it and it reports its own template's required sections as missing. That is why
  this document is flat.
- **`firstOrNull` was avoided** in `exercise_selector.dart` in favour of `isNotEmpty && first`
  because it is a `package:collection` extension and that file imports only `dart:math`.
- **At 2x/3x text scale the capture bulk button is below the fold**, so a `ListView` never
  builds it and `find.text` cannot see it. The golden test asserts it only at 1x.
- `flutter` is **not on the default PATH** in this shell. Use `/opt/homebrew/bin/flutter`, and
  for device builds `export PATH="/opt/homebrew/bin:$PATH" && arch -arm64 flutter …`.

## Environment State

### Tools/Services Used

- Flutter 3.47.0 / Dart 3.13.0 at `/opt/homebrew/bin` (the shell runs under Rosetta; prefix
  device builds with `arch -arm64`)
- Xcode 26.6; `xcrun devicectl` for the in-place install
- Python **3.9.6 only** (`/usr/bin/python3`) — stdlib, used for `tools/sounds/generate.py`
- `sqlite3` CLI, used to find multi-sense fixtures in the shipped bundle (`ir` = 3 senses,
  `foro` = 6, `casa` = 1)

### Active Processes

None. The iPhone 17 simulator (`9DECB97E-8BA8-43F5-8500-B59A95B055D1`) may still be booted.
`app/build/` holds a **signed** release `Runner.app` and a debug APK.

### Environment Variables

- `PATH` must put `/opt/homebrew/bin` first
- `PALABRA_BUILD`, `PALABRA_PDFS` — only for rebuilding the dictionary bundle; untouched

### Verification performed

- `flutter analyze` — clean (lib + test + integration_test)
- `flutter test` — **705 passed, 1 skipped** (20 tests added this session)
- `flutter build ios --simulator --debug` and `flutter build apk --debug` — both compile the
  new native code
- On the iPhone 17 simulator, every integration suite: capture 5, review 10, walkthrough 11,
  settings 11, triage 6, vocabulary 15 — **all green**. `walkthrough`'s «nothing failed
  silently» error-log check passed with sounds playing.
- A dedicated on-device test (`review_flow_test`: «the platform can actually play both answer
  sounds») proves the assets ship, `lookupKey(forAsset:)` resolves them, and
  `AudioServicesCreateSystemSoundID` accepts the WAV format. **Only a device can prove this** —
  every failure mode is silence, and silence looks identical to a muted phone.
- `tools/verify_release.sh` — all network guards and all iOS checks pass; the single failure is
  the pre-existing missing `android/key.properties`.

## Related Resources

- `docs/DECISIONS.md` §12 — the notification cut and its reasoning; the decision log to append
  to if any of this session's reversals should be recorded there (**they are not yet**)
- `docs/PROJECT_BRIEF.md` §3 — the brief's own, weaker, position on notifications
- `README.md:139` — "No notifications, no streaks, no dark mode…" — would need editing if
  reminders are ever added
- `app/lib/src/platform/answer_sounds.dart` — the argument for the channel, in full
- `tools/sounds/generate.py` — the sound design, as code
- Device: iPhone 15 Pro Max, devicectl `9A6B2CBD-C37A-5ADF-9F76-1071BACF412C`, bundle
  `com.koolzone.palabra`, team `UJ222S5Q7Q`, profile expires **2026-08-21T18:32:34Z**
