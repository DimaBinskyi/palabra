# Handoff: CEFR word levels — feature shipped to main and installed on the phone

## Session Metadata
- Created: 2026-08-19 17:32:39
- Project: /Users/admin/Documents/dev/palabra (repo root; this file sits under app/.claude/handoffs because the scaffold ran from app/)
- Branch: main (pushed to origin at 42a9deb; feature branch `cefr-levels` also pushed, fast-forwarded into main — safe to delete later)
- Session duration: ~2.5 days (2026-08-17 evening → 2026-08-19 evening), spanning several session restarts and two rate-limit interruptions

### Recent Commits (for context)
  - 42a9deb Refresh the conjugation totals for bundle v3
  - 217f416 Refresh the docs for the shipped catalog
  - a743572 Tell the truth about catalog vs textbook counts
  - 457721f Bundle browser: filter by CEFR level and topic
  - 108c906 First run: choose CEFR levels instead of textbook rank slices

## Handoff Chain

- **Continues from**: None (fresh start)
- **Supersedes**: None

> This is the first handoff for this task.

## Current State Summary

The CEFR word-levels feature is COMPLETE, merged to main (fast-forward to 42a9deb, 34 feature commits), pushed to origin, and a release build is installed on the owner's iPhone (iPhone Dmytro, com.koolzone.palabra 1.0.0). The bundle grew from 2 920 textbook lemmas to 9 000 catalog lemmas with AI-assigned CEFR levels (A1=522 A2=1937 B1=4081 B2=1932 C1=442 C2=86), topics, freq_global ranks and examples; the app gained a drift v3→v4 migration with level backfill, a LevelImportService that feeds enabled levels straight into the FSRS queue (Inbox bypass), a Levels screen, a level-multiselect first run, and browser level/topic filter chips. Gates at ship time: 791 flutter tests passed / 1 skipped / 0 failed, `flutter analyze` clean, `./build_all.sh` green end-to-end, `flutter build macos --debug` and `flutter build ios --release` compile. Nothing is in flight; the working tree is clean.

## Codebase Understanding

### Architecture Overview

Palabra is an offline-only Flutter app (no network at runtime, enforced by test/no_network_test.dart). Two SQLite handles, never ATTACHed: a read-only bundled dictionary asset (built by the dev-time Python pipeline in tools/dictionary-pipeline/, stdlib only) and a writable drift user DB (schemaVersion 4). Reference rows are COPIED from the bundle into the user DB on capture/import. FSRS-6 is vendored; pacing is IntroductionScheduler (due_at = queue position, dayOffset = queued/dailyLimit). No state-management package — a hand-wired PalabraServices behind an InheritedWidget AppScope. The feature's data flow: bundle lemma.level/freq_global → LevelImportService (cursor per level over freq_global, dedupe by lemma key, DismissedLemmas skip) → LearningUnit(status: active) with reserved slots → ReviewQueue fresh tier ordered by freqGlobal.

### Critical Files

| File | Purpose | Relevance |
|------|---------|-----------|
| docs/superpowers/specs/2026-08-17-cefr-word-levels-design.md | The owner-approved spec (8 owner decisions) | Source of truth for intent |
| docs/superpowers/plans/2026-08-17-cefr-levels-{1,2,3}-*.md | The three executed implementation plans | Trace any implementation question here first |
| docs/DECISIONS.md (2026-08-19 entry) | Positioning shift, licence calls, data war stories | Read before changing level/inventory logic |
| tools/dictionary-pipeline/build_all.sh | Pipeline orchestration: id gate, data gates, --no-ship | Rebuilding the bundle starts here |
| tools/dictionary-pipeline/inventory.py | New-lemma selection, LEAKED_FORMS denylist, fold trust hierarchy | The subtle one — read its docstring fully |
| app/lib/src/data/seed/level_import_service.dart | The feature's core service | Cursor semantics documented inline |
| app/lib/src/data/db/app_database.dart | v3→v4 migration + level backfill | NUL-byte key separator gotcha (below) |
| app/lib/src/data/dictionary/bundled_dictionary.dart | Bundle gates (supportedSchemaVersion=3, bundleVersion=4) + level readers | Bump BOTH when reshipping a reshaped bundle |
| app/test/copy_truthfulness_test.dart | Enforces honest copy (учебник/субтитр qualifiers, AI crediting) | Any new user-facing string must pass it |

### Key Patterns Discovered

- The lemma-id gate: bundle lemma ids are positional and FROZEN for the committed prefix; rebuilds may only append (build_all.sh diffs the committed (id,text) prefix). Changing ranking = user-data migration.
- Measured-constant tests: many tests pin numbers measured from the real shipped bundle; a rebuilt bundle legitimately moves them (update constant + its comment), but rule assertions must never be weakened to make numbers fit.
- ai_fill.tsv vs ai_fill_v3.tsv: the former feeds the FROZEN ranking pool — never append new words there.
- AppDatabase._lemmaKey/_slotKey join with an invisible NUL byte (\x00), which makes grep treat the file as binary (use grep -a). Never reimplement that key.
- flutter test does NOT regenerate l10n from ARB edits in this environment — run `flutter gen-l10n` explicitly and commit the generated files (repo convention).
- Widget tests: lazy ListViews need tall viewports or scrollUntilVisible; AppScope must sit ABOVE MaterialApp when a test pushes via the root navigator.

## Work Completed

### Tasks Finished

- [x] Plan 1 (pipeline, 8 tasks): topics.tsv + MIT FrequencyWords licence record; inventory.py (~6k new lemmas, form-leak guards); AI batch harness (gen_batches/PROMPTS/merge_ai); five AI TSVs generated by a 147-agent workflow (gen → row-verify → third-vote), owner-spot-checked; build_sqlite v3 append-only; ai_examples.py; build_all gates + --no-ship; docs.
- [x] Plan 2 (app data layer, 13 tasks): atomic bundle-v3 ship + gate bump; level/topic readers; drift v3/v4 snapshots + migration + backfill; enabled-levels Settings API; SourceKind.catalogLevel; shared bundle copier; capture copies level/freqGlobal; LevelImportService; freqGlobal re-keys (ReviewQueue + IntroductionScheduler); PalabraServices wiring + boot top-up.
- [x] Plan 3 (UI, 7 tasks): level-era copy + truthfulness rules; learnedPerLevel; Levels screen; Settings entry (seed demoted to legacy); level-multiselect onboarding; browser chips; final gate.
- [x] Final whole-branch review + seam fixes (wrong meta-key copy on two screens, dead wordCardSourceCatalog wired, docs refreshed).
- [x] Merged to main (fast-forward), pushed main + cefr-levels to origin, installed release build on iPhone.

### Files Modified

71 files changed, +38 207 / −671 across the feature (see `git log 26b42eb..42a9deb`). Highlights: app/assets/dictionary/dictionary.sqlite (8.4→29.9 MB), 5 new AI TSVs (~29k rows), level_import_service.dart, levels_screen.dart, onboarding rewrite, migration + snapshots.

### Decisions Made

| Decision | Options Considered | Rationale |
|----------|-------------------|-----------|
| Levels are self-produced (AI + frequency calibration) | PCIC/KELLY published lists | Single-licence CC BY-SA bundle must not absorb third-party list restrictions; FrequencyWords itself turned out MIT (fine) |
| Remove 7 leaked non-lemmas instead of widening the verb gate | Allowlist them | They were junk forms (comporta, salio, …); appended ids weren't frozen yet, so removal was still free |
| Level words bypass Inbox | Inbox triage as before | Enabling a level IS the decision (owner call from the design grill) |
| Unmatched user words keep level=NULL | AI auto-assign per original spec wording | Honest NULL shipped; auto-assign clause consciously dropped — owner has not objected yet but see Open Questions |
| bundleBrowseSubtitle describes the catalog (9000, AI levels, subtitles) | Bind to seed_lemmas=2920 | The browser genuinely browses the whole catalog now; the textbook claim would stay false for 6080 rows |

## Pending Work

### Immediate Next Steps

1. Owner runs the manual phone QA: first-run level multiselect → enable A1 → words appear in review; Settings → Уровни shows «изучаются X из Y»; browser chips filter; a catalog word's card shows «из каталога, уровень …».
2. Collect the owner's verdict on the five open product questions (below) and implement whichever they pick.
3. Optionally delete the now-merged `cefr-levels` branch on origin.

### Blockers/Open Questions

- [ ] «Словарь учебника» naming: the browse screen title + bundleBrowseAllSeen still frame the (now whole-catalog) browser as textbook-only. Rename?
- [ ] Spec decision #4's "auto-assign level to unmatched user words" was NOT implemented (shipped: honest NULL). Confirm or schedule.
- [ ] Queue refill runs only at boot + level toggle; an app alive >3 days without relaunch stalls new introductions until restart. Add an on-resume/on-review-open hook?
- [ ] Browser default order + conjugation-drill order still keyed on textbook frequency_rank (NULL for the 6080 catalog lemmas — incidental order there). Re-key to freq_global?
- [ ] NavigationBar badge «99+» cap lost its only test with the onboarding rewrite — add a dedicated test?

### Deferred Items

- Legacy seed top-up UI: demoted to a «legacy» Settings group, not removed (owner's later call).
- Placement/screening test at first run («уже знаю» flow): explicitly declined by the owner during the design grill.
- drama (lem_01665) remains the one bundle lemma with an unusable gloss (`[[]]`) — ai_sense_fill filled the 121 literal-empty ones only; harmless (tests pin it), fillable in a future data pass.

## Context for Resuming Agent

### Important Context

⚠️ THE PHONE INSTALL WIPED LOCAL DATA: `flutter install` uninstalled the old app before installing, which on iOS deletes the app container (the user's only DB copy). The owner was warned in-session. If they report lost progress, the only recovery is their manual backup export (if one exists) via the app's import. For all FUTURE phone updates use `flutter run --release -d <device>` (in-place update — preserves the container and lets the drift v3→v4 migration do its job) — NEVER `flutter install` over a data-bearing install.

Also: the drift migration was therefore never exercised on a real data-bearing device; it is covered by migration_test.dart (v1→v4 chain, schema equality, FSRS byte-for-byte survival, bundle backfill), but the first real-world v3→v4 upgrade will happen on whatever device still carries a v3 DB.

### Assumptions Made

- The AI-assigned level distribution (B1-heavy vs the spec's guideline) is acceptable — the owner spot-checked and approved it before commit (recorded in DECISIONS.md).
- The subtitle corpus (OpenSubtitles/FrequencyWords, MIT) is a sound frequency authority for a learner catalog.
- Appended lemma ids (lem_02921+) are NOW frozen too: the v3 bundle shipped, so from here on the id gate protects all 9 000.

### Potential Gotchas

- grep on app_database.dart silently returns nothing without `-a`/`LC_ALL=C` (NUL bytes in the key separators).
- Rebuilding the bundle now requires ALL pipeline inputs in $PALABRA_BUILD (~/Downloads/Palabra_build): es_50k.txt, ru_wikt_es.jsonl, lemmatization-es.txt, plus the intermediates inventory.py regenerates. `./build_all.sh --no-ship` for experiments; plain `build_all.sh` overwrites the shipped asset.
- meta['lemmas'] = whole catalog (9000); meta['seed_lemmas'] = textbook prefix (2920). UI copy about «учебник» must read seed_lemmas.
- The 8 frozen non-conjugable verb-pos lemmas (ama, comido, debe, fueron, hablado, hablando, serán, vivido) are allowlisted in build_all.sh's verb gate — pre-existing v2 facts, do not "fix" their POS (it's the user-DB dedupe identity).
- A PreToolUse hook in this environment blocks NAMED Agent spawns outside the orchestration skill — spawn plain subagents (no `name` param).

### Environment State

### Tools/Services Used

- Flutter/Dart via Homebrew (`export PATH="/opt/homebrew/bin:$PATH"` needed in subagent shells), sqlite3 CLI, Python 3 stdlib (pipeline), Xcode signing team UJ222S5Q7Q (works for the connected iPhone).

### Active Processes

- None. No servers, no watchers, nothing in flight.

### Environment Variables

- PALABRA_BUILD (optional; defaults to ~/Downloads/Palabra_build) — pipeline scratch dir.
- PALABRA_PDFS (optional) — textbook scans dir, only needed for OCR re-runs.

## Related Resources

- Spec: docs/superpowers/specs/2026-08-17-cefr-word-levels-design.md
- Plans: docs/superpowers/plans/2026-08-17-cefr-levels-{1-pipeline,2-app-data-layer,3-ui}.md
- Decision log: docs/DECISIONS.md (2026-08-19 entry) · Data model: docs/DATA_MODEL.md
- Licences: docs/legal/FREQUENCYWORDS.md (MIT), docs/legal/BUNDLE_LICENSE.md (CC BY-SA 4.0)
- Pipeline how-to: tools/dictionary-pipeline/README.md · AI prompts: tools/dictionary-pipeline/PROMPTS.md
- Project memory (cross-session): ~/.claude/projects/-Users-admin-Documents-dev-palabra/memory/ (cefr-levels-feature-state.md mirrors this handoff's open items)

---

**Security Reminder**: Before finalizing, run `validate_handoff.py` to check for accidental secret exposure.
