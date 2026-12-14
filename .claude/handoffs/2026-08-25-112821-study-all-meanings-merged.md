# Handoff: Batch «Учить все значения» — merged to main; phone install blocked on lock screen

## Session Metadata
- Created: 2026-08-25 11:28:21
- Project: /Users/admin/Documents/dev/palabra
- Branch: main
- Session duration: ~1 day across two sittings (spec + plan 2026-08-24 afternoon; execution 2026-08-24 evening; merge + phone attempt 2026-08-25 morning)

### Recent Commits (for context)
  - 6c112fe Say which failure happened, keep cancelled selections, log the decision
  - d41e874 Close out review minors: pinned fallbacks, first-wins order, total sort
  - b39964b Guard the inbox study-all button and say when nothing can be studied
  - 96998ab Инбокс: select-all and study-with-all-meanings on the selection bar
  - d60e65d Selection that tells the truth: exits, tiebreaks and semantics for Словарь

## Handoff Chain

- **Continues from**: [2026-08-19-173239-cefr-levels-shipped.md](./2026-08-19-173239-cefr-levels-shipped.md)
  - Previous title: CEFR word levels — feature shipped to main and installed on the phone
- **Supersedes**: None

> Review the previous handoff for full context before filling this one.

## Current State Summary

The batch "study all meanings" feature (one gesture makes EVERY usable meaning of selected words active) was specced via a grill-me interview, planned (`docs/superpowers/plans/2026-08-24-study-all-meanings.md`), executed task-by-task via subagent-driven development with per-task spec + quality reviews and fix rounds, given a final whole-branch review (READY FOR OWNER QA), and **fast-forward merged to main at the owner's instruction** — main HEAD is `6c112fe`, 18 feature commits, byte-identical to the fully verified branch tip (815 tests passed / 1 pre-existing skip / 0 failed, analyze clean). The last action of the session was updating the owner's iPhone: `flutter build ios --release` succeeded (54.8 MB, signed), but `xcrun devicectl device install app` failed three times with `kAMDMobileImageMounterDeviceLocked` — **the phone was locked and the install never landed**. Device QA of the feature has not happened.

## Codebase Understanding

### Architecture Overview

Flutter + Drift (sqlite), local-only, no network, no state-management package — `AppScope` InheritedWidget + Drift streams; Russian-only UI via ARB (`flutter gen-l10n`). Words (`lemmas`) have many meanings (`senses`); studying is per-sense via `learning_units` (status `inbox`/`active`/`suspended`, soft-delete via `deleted_at`). `PromotionService` owns all status transitions with a load-bearing pure/runner split (static `xIn(db, …)` methods open their own transactions; `_run` decides in-process vs isolate at 200 units). Undo = one `TriageAction` per gesture carrying `UnitSnapshot`s (restored verbatim, incl. `updatedAt`) + `createdUnitIds` (hard-deleted by `undoIn`). Introduction pacing is stateless: a fresh unit's `due_at` is a queue position derived from a live COUNT (`IntroductionScheduler`).

### Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| `app/lib/src/domain/promotion/promotion_service.dart` | `promoteAllMeanings`/`planAllMeanings` + statics; the feature's engine | Single resolution authority `_meaningTargets` shared by plan and write |
| `app/lib/src/domain/promotion/triage_action.dart` | `PromoteAction`, `unitCount` (= before+created), new `introducedCount` | Pace lines must divide `introducedCount`, never the total |
| `app/lib/src/features/vocabulary/study_all_meanings_sheet.dart` | Two-step confirm sheet; `StudyAllMeaningsResult` (promoted/readFailed/writeFailed) | Modeled on `BulkPromoteSheet`, with deliberate divergences documented in-file |
| `app/lib/src/features/vocabulary/dictionary_screen.dart` | New multi-select on «Словарь» (long-press, range, select-all, selection bar) | Fire-time re-query intersects selection with current filter — the safety invariant |
| `app/lib/src/features/inbox/inbox_screen.dart` | Third bar button + app-bar «Выбрать всё» | «В словарь» keeps its one-sense semantics on purpose |
| `app/lib/src/data/vocabulary_repository.dart` | `collectionLemmaIds` + shared `_sortTerms` (one sort definition, group-key tiebreak) | Select-all order must equal the visible list's order |
| `app/lib/src/data/triage_repository.dart` | `lemmaIdsForUnits` (unit ids → distinct lemma ids, display order) | Skips phrases/conjugations via inner joins |
| `app/test/promote_all_meanings_test.dart` | Engine + repo tests (real bundle + in-memory DB) | 15 tests incl. isolate path, studied-unit branch, all-resumed fallback |
| `app/test/study_all_meanings_ui_test.dart` | 9 end-to-end widget tests over all three entry points | Uses `_FakeTtsEngine`; bounded `pumpFrames`, never `pumpAndSettle` |
| `docs/superpowers/plans/2026-08-24-study-all-meanings.md` | The executed plan with full spec section | Committed; boxes unchecked (matches prior plans' convention) |
| `docs/DECISIONS.md` | 2026-08-24 entry: second deliberate Inbox bypass | Records the resume-suspended owner decision |

### Key Patterns Discovered

- Never `DateTime.now()` — injected `Clock` only. Never write `deleted_at IS NULL` outside `app/lib/src/data/queries.dart` (compose `alive()`/`inInbox()`/`inDictionary()`; a Dart-side `unit.deletedAt == null` check on an outer-joined row is the accepted exception with precedent in `capture_repository.dart`).
- Comments state constraints/why ONLY — never narrate a change or reference plans/reviews (a review made an implementer delete such a comment).
- Never call a `…In(db, …)` static from inside a transaction (drift deadlocks with `computeWithDatabase`).
- Action bars are `Wrap`, not `Row` (2x text scale). Copy must never overclaim — `copy_truthfulness_test.dart` and reviewers both enforce it.
- Widget tests: real bundled dictionary + `AppDatabase.memory()` via `PalabraServices.wire`; deliberately never close the DB in teardown; `scrollUntilVisible` for lazy ListViews.
- Flutter is NOT on PATH: use `/opt/homebrew/Caskroom/flutter/3.47.0/flutter/bin/flutter`, run from `app/`.

## Work Completed

### Tasks Finished

- [x] Spec agreed via grill-me (11 decisions; suspended meanings RESUME — owner chose against recommendation)
- [x] Plan written, self-reviewed, committed (`6505636`)
- [x] Task 1 engine + fix rounds (`49710d1`, `6b8d9ad`) — incl. honest `firstDueAt`/`lastDueAt` from reserved slots only
- [x] Tasks 2–3 repo queries + fix rounds (`8a0fa3e`, `39a07ce`, `ab9be44`, `8cf5098`)
- [x] Task 4 l10n (`1a978e0`); Task 5 sheet + cross-cutting fixes (`314ede1`, `f38d104` — `introducedCount`, pop-safety)
- [x] Task 6 word card (`49aa9f2`, `a1e8ff0`); Task 7 dictionary multi-select (`d1c8018`, `d60e65d`); Task 8 inbox (`96998ab`, `b39964b`)
- [x] Task 9 cleanup ledger (`d41e874`); final review fixes (`6c112fe` — read/write failure split, keep-cancelled-selections, DECISIONS.md)
- [x] Full suite green (815/1/0), analyze clean; **fast-forward merged to main 2026-08-25**
- [x] iOS release build succeeded (54.8 MB)

### Files Modified

| File | Changes | Rationale |
|------|---------|-----------|
| 15 files, +4751/−89 vs pre-feature main (`git diff 42a9deb..6c112fe --stat`) | See Critical Files table | All on main now; working tree clean except this handoffs dir |

### Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Not-yet-studied meanings go straight to active | inbox-first; toggle | Selection + confirm sheet IS the triage decision (level-import precedent); logged in DECISIONS.md |
| Suspended meanings resumed by batch | leave parked (recommended); ask per batch | OWNER's explicit choice against recommendation; undo restores suspended exactly |
| Query change exits «Словарь» selection | hide search field; prune selection | Field lives in parent's app bar; visible exit beats a silently shrinking count |
| Blank search = whole collection in select-all | mirror repo `search()` → [] | Screen trims then BROWSES on blank — select-all must select what the user sees |
| `firstDueAt`/`lastDueAt` from reserved slots only | max over all written dueAts (plan's original code — a bug) | A revived mature card's 90-day date must not pollute the sheet's pacing claim |
| Pace line divides `introducedCount`, hidden when 0 | divide total unitCount | Resumed units come back due now and consume no slot |
| Dropped repo-wide format commit (36 pre-existing files) | keep it | Feature branches stay surgical; formatter drift belongs in a standalone commit on main |

## Pending Work

### Immediate Next Steps

1. **Install the build on the iPhone** (device `00008130-00124DAE3C0B803A`; phone must be UNLOCKED): from `app/`: `xcrun devicectl device install app --device 00008130-00124DAE3C0B803A build/ios/iphoneos/Runner.app`. The built `Runner.app` from this session should still be at `app/build/ios/iphoneos/`; rebuild first (`flutter build ios --release`) if in doubt. NEVER `flutter install` (wipes Drift data). Success resets the 7-day profile clock (~2026-09-01).
2. **Owner device QA** of the feature: word-card «Учить все значения» on a multi-meaning word; Словарь long-press → «Выбрать всё» under «Глаголы» → sheet arithmetic → in-sheet undo; Инбокс select-all + third button → sheet → snackbar undo; batch a previously-suspended word and eyeball the result-step copy.
3. **Ask the owner about pushing** — `origin/main` exists and local main is 18 commits ahead; never asked to push.

### Blockers/Open Questions

- [ ] Phone install blocked: `kAMDMobileImageMounterDeviceLocked` ×3 — needs the owner to physically unlock the iPhone.
- [ ] Two copy judgment calls deliberately left for the owner's device pass: (a) sheet result step shows total meanings above an introductions-only pace line (e.g. «7 значений…» over «5 единиц · по 10 в день…» — maybe add «из них 5 новых»); (b) Инбокс bar counts selected rows while the sheet counts words; also «отправлено в словарь» is slightly off for resumed suspended meanings.

### Deferred Items

- Drag-to-dismiss hole in BOTH bottom sheets (`BulkPromoteSheet` + `StudyAllMeaningsSheet`): a swipe-down mid-write completes the bulk write and returns null — no undo surface. Pre-existing pattern; fix both together (e.g. `enableDrag: false`).
- A succeeded pace-slider write survives a failed promotion in both sheets (setting committed, promote threw). Inherited; fix with the item above.
- `promoteAllMeanings` resolves targets up to 3× per gesture on the UI isolate (sheet plan → threshold count → in-transaction). Watch on-device with a huge select-all before optimizing (optional `plannedCount` param would drop one pass).
- Repo-wide formatter drift in 36 pre-existing files (SDK 3.47 tall-style) — one standalone `dart format` commit on main someday.
- CEFR-era open decisions still open (see previous handoff §2): browse-screen naming, level=NULL user words, mid-session queue refill, frequency_rank NULLs, badge-cap test.

## Context for Resuming Agent

### Important Context

- **Main (`6c112fe`) already contains the whole feature; there is nothing left to implement.** The remaining work is operational (phone install), QA (owner's eyes), and possibly push. Do not re-open the plan's tasks.
- The feature branch `feature/study-all-meanings` still exists, fully merged (fast-forward) — safe to delete, but that's the owner's call.
- **Never `flutter install` on this project** — it uninstalls first and wipes the on-device Drift DB (happened once, 2026-08-24). Upgrade-in-place via `devicectl` only.
- The plan document's reference code was WRONG in three reviewed-and-fixed places (scheduling dates, sheet pop-safety, select-all dead columns) — if you ever consult the plan, trust the shipped code over the plan's code blocks.
- Owner preferences (see auto-memory): always reply in English; grill-me = multiple-choice questions; heavy work via subagents/orchestration; never merge without owner instruction (merge WAS owner-instructed this time, before device QA — their call).

### Assumptions Made

- Fast-forward merge (no merge commit) matches house style — prior CEFR feature landed as linear commits on main.
- `origin/main` is stale by design (owner has never asked to push in recorded history).
- The one skipped test (`migration_test.dart` on-device DB copy) is a pre-existing conditional skip, not feature-related.

### Potential Gotchas

- `flutter`/`dart` not on PATH — full path `/opt/homebrew/Caskroom/flutter/3.47.0/flutter/bin/flutter`, and run from `app/`, not repo root.
- Full `flutter test` output truncates under this pty; use `--reporter json` or `tail` when counting.
- Free Apple account: Xcode occasionally logs the Apple ID out ("No Accounts" build error) — owner must re-sign-in in Xcode → Settings → Accounts.
- Widget tests here never `pumpAndSettle` (blinking caret never settles) — bounded `pumpFrames` only.
- Drift "multiple AppDatabase instances" warnings in test output are benign, pre-existing debug noise.

## Environment State

### Tools/Services Used

- Flutter 3.47.0 (Homebrew cask), Xcode 26 with iOS platform component, CocoaPods (required by flutter_tts), `xcrun devicectl`.
- Signing: free Apple Personal Team `UJ222S5Q7Q` (7-day provisioning; expires ~1 week after each install).

### Active Processes

- None. No servers, no watchers. Working tree clean on `main`.

### Environment Variables

- None relevant (app is offline-only; no secrets exist in this project).

## Related Resources

- Plan + full spec: `docs/superpowers/plans/2026-08-24-study-all-meanings.md`
- Decision record: `docs/DECISIONS.md` (2026-08-24 entry)
- Previous handoff: `.claude/handoffs/2026-08-19-173239-cefr-levels-shipped.md`
- Auto-memory: `study-all-meanings-feature-state`, `ios-weekly-reinstall-preserves-data`, `palabra-owner-preferences` (in the Claude project memory dir)

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
