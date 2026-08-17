# CEFR Word Levels — Subsystem 3: UI & Copy — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Spec:** `docs/superpowers/specs/2026-08-17-cefr-word-levels-design.md`
**Scope:** ONLY Flutter UI + ARB copy: the Levels screen, the first-run replacement, bundle-browser filters, Settings link, the `catalogLevel` source label, `copy_truthfulness_test.dart`. Requires subsystems 1+2 merged (bundle v3 shipped, `LevelImportService`/`enabledLevels`/`levelCounts` present).

**Goal:** The user can enable any set of CEFR levels — at first run or any time later — see per-level progress, filter the bundle browser by level and topic, and every new string stays truthful about where levels and frequencies come from.

**Architecture:** Project idioms only: `StatefulWidget` + `setState`, services via `AppScope.of(context)`, Drift `watch` streams, sub-screens pushed on the root navigator (`settings_screen.dart:668-672`), chips for on-screen choices (`_Choices`, `settings_screen.dart:686+`). All strings live in `app_ru.arb`; `copy_truthfulness_test.dart` is extended FIRST because it constrains the wording of everything after it. Honesty rules for the new copy: levels are **AI-assigned** («уровни оценены ИИ»), `freq_global` is **subtitle-corpus** frequency («по частоте в субтитрах»), and the old onboarding reassurance («ничего не начнёт спрашивать») is FALSE for level words — the new reassurance states the pacing instead.

**Tech Stack:** Flutter/Dart, `flutter_test` widget tests against the real shipped bundle (convention: `test/onboarding_screen_test.dart`), ARB → generated `AppLocalizations` (`flutter gen-l10n` runs inside `flutter test`).

---

- [ ] ## Task 1: Copy first — ARB strings and the truthfulness test

**Files:**
- Modify: `app/test/copy_truthfulness_test.dart`
- Modify: `app/lib/src/l10n/app_ru.arb`

**Steps:**

- [ ] **Step 1: Extend the truthfulness test.** In the `'the frequency claim'` group, replace the `no string claims frequency without saying whose` test body so a subtitle-corpus qualifier is also accepted, and add a new group for the level claim:

```dart
    test('no string claims frequency without saying whose', () {
      final claimsFrequency = RegExp(r'част[ыоёе]');
      // Two honest sources now exist: the textbook rank (legacy seed) and the
      // v3 subtitle corpus (levels feed, browser order). A string may claim
      // frequency only while naming one of them.
      final qualified = RegExp(r'учебник|субтитр');

      for (final entry in arb.entries) {
        if (!claimsFrequency.hasMatch(entry.value)) continue;
        if (exempt.containsKey(entry.key)) continue;
        expect(
          qualified.hasMatch(entry.value),
          isTrue,
          reason:
              '${entry.key}: «${entry.value}» — say whose frequency: '
              '«в учебник…» (textbook rank) or «в субтитр…» (freq_global).',
        );
      }
    });
```

```dart
  group('the level claim', () {
    test('every string naming CEFR levels credits the AI assignment', () {
      // The levels are our own AI judgement calibrated by frequency — not an
      // Instituto Cervantes product. A user who fails a DELE A2 word quiz
      // after «finishing A2» here must not have been promised otherwise.
      final mentionsLevels = RegExp(r'уровн|CEFR|[AБ]1–C2');
      final credited = RegExp(r'ИИ|оцен');

      for (final entry in arb.entries) {
        if (!mentionsLevels.hasMatch(entry.value)) continue;
        if (!entry.key.startsWith('levels') && entry.key != 'onboardingLevelsBody') {
          continue; // labels like «A1» alone carry no claim
        }
        if (const {'levelsTitle', 'levelsEnableHint'}.contains(entry.key)) continue;
        expect(
          credited.hasMatch(entry.value),
          isTrue,
          reason:
              '${entry.key}: «${entry.value}» presents CEFR levels without '
              'saying they are our AI-assigned estimate.',
        );
      }
    });

    test('the reassurance no longer promises that nothing gets scheduled', () {
      // Level words DO get scheduled (paced introductions). The old sentence
      // was true for the Inbox seed and is false for the level feed.
      expect(arb['onboardingReassurance'], contains('в день'));
      expect(arb['onboardingReassurance'], isNot(contains('Ничего не начнёт')));
    });
  });
```

- [ ] **Step 2: Run** `cd app && flutter test test/copy_truthfulness_test.dart` — expected: **FAIL** (`onboardingReassurance` still carries the old sentence; the new keys do not exist yet, which surfaces as the group reading `arb['levelsProvenance']!` on null once Step 3's keys are asserted — write the two new-key expectations only after Step 3 if the null makes the failure unreadable).

- [ ] **Step 3: Add the new ARB block** (before the `onboarding*` keys; every key gets an `@` description per file convention):

```json
  "levelsTitle": "Уровни",
  "levelsProvenance": "Уровни A1–C2 оценены ИИ по частоте слов в субтитрах фильмов и сериалов. Это ориентир, а не сертификат.",
  "levelsEnableHint": "Включите уровень — его слова начнут появляться в повторении порциями.",
  "levelsCard": "{level}: {total} слов",
  "levelsLearned": "изучаются {learned} из {total}",
  "levelsPacing": "Не больше {limit} новых слов в день — лимит можно изменить ниже.",
  "settingsLevelsRow": "Уровни словаря (A1–C2)",
  "settingsSeedLegacy": "Старый импорт по учебнику (A1–A2)",
  "onboardingLevelsBody": "Можно начать с уровней: слова A1–C2, уровни оценены ИИ по частоте в субтитрах. Отметьте один или несколько.",
  "onboardingLevelsStart": "Включить выбранные уровни",
  "bundleFilterLevel": "Уровень",
  "bundleFilterTopic": "Тема",
  "bundleFilterAll": "все",
  "wordCardSourceCatalog": "из каталога, уровень {level}"
```

And change:

```json
  "onboardingReassurance": "Слова из уровней приходят порциями — не больше 10 новых в день (лимит меняется в настройках). Слова, пойманные из жизни, по-прежнему ждут вашего решения в инбоксе.",
```

Also update the `wordCardSourceKind` select (`app_ru.arb:541`): add `catalogLevel{из каталога уровней}` before `other{встреча}`.

- [ ] **Step 4: Run** `cd app && flutter test test/copy_truthfulness_test.dart` — expected: **PASS**. Also run the full `flutter test` — expected: **PASS** (nothing consumes the new keys yet; gen-l10n regenerates).

- [ ] **Step 5: Commit**

```bash
git add app/lib/src/l10n/app_ru.arb app/test/copy_truthfulness_test.dart
git commit -m "Level-era copy: new strings, truthfulness rules for levels and freq_global"
```

---

- [ ] ## Task 2: Learned-per-level counts in VocabularyRepository

**Files:**
- Modify: `app/lib/src/data/vocabulary_repository.dart`
- Test: `app/test/vocabulary_repository_test.dart`

**Steps:**

- [ ] **Step 1: Write the failing test** (in the existing file's fixture style):

```dart
  test('learnedPerLevel counts distinct in-progress lemmas by level', () async {
    // Two A1 lemmas: one being learned (reps > 0), one still queued (fresh),
    // plus one unlevelled capture that must not appear anywhere.
    await _insertLemmaWithUnit(db, word: 'casa', level: 'A1', reps: 3);
    await _insertLemmaWithUnit(db, word: 'perro', level: 'A1', reps: 0);
    await _insertLemmaWithUnit(db, word: 'zzz', level: null, reps: 5);

    final learned = await repository.learnedPerLevel();
    expect(learned['A1'], 1);
    expect(learned.containsKey(null), isFalse);
  });
```

with the helper (bottom of file), using the same companion style as the file's other fixtures:

```dart
Future<void> _insertLemmaWithUnit(
  AppDatabase db, {
  required String word,
  required String? level,
  required int reps,
}) async {
  await db.into(db.lemmas).insert(
    LemmasCompanion.insert(
      id: 'lemma-$word', word: word, language: 'es', partOfSpeech: 'noun',
      level: Value(level), dataSource: DataSource.openData,
      createdAt: 1, updatedAt: 1,
    ),
  );
  await db.into(db.senses).insert(
    SensesCompanion.insert(
      id: 'sense-$word', lemmaId: 'lemma-$word', gloss: 'г',
      dataSource: DataSource.openData, createdAt: 1, updatedAt: 1,
    ),
  );
  await db.into(db.learningUnits).insert(
    LearningUnitsCompanion.insert(
      id: 'unit-$word', kind: UnitKind.sense, senseId: Value('sense-$word'),
      status: UnitStatus.active, reps: Value(reps), createdAt: 1, updatedAt: 1,
    ),
  );
}
```

- [ ] **Step 2: Run** `cd app && flutter test test/vocabulary_repository_test.dart` — expected: **FAIL** (compile: `learnedPerLevel` undefined).

- [ ] **Step 3: Implement** in `vocabulary_repository.dart`:

```dart
  /// Level code -> how many of its lemmas are actually IN LEARNING: an active
  /// unit that has been asked at least once. Queued-but-never-shown units do
  /// not count — «изучаются X» must not exceed what the user has ever seen.
  Future<Map<String, int>> learnedPerLevel() async {
    final rows = await _db.customSelect(
      'SELECT l.level AS level, COUNT(DISTINCT l.id) AS n '
      'FROM lemmas l '
      'JOIN senses s ON s.lemma_id = l.id '
      'JOIN learning_units u ON u.sense_id = s.id '
      "WHERE l.level IS NOT NULL AND u.status = 'active' AND u.reps > 0 "
      'AND u.deleted_at IS NULL '
      'GROUP BY l.level',
    ).get();
    return {
      for (final row in rows) row.read<String>('level'): row.read<int>('n'),
    };
  }
```

- [ ] **Step 4: Run** the test — expected: **PASS**. **Step 5: Commit**

```bash
git add app/lib/src/data/vocabulary_repository.dart app/test/vocabulary_repository_test.dart
git commit -m "Count in-learning lemmas per CEFR level"
```

---

- [ ] ## Task 3: The Levels screen

**Files:**
- Create: `app/lib/src/features/levels/levels_screen.dart`
- Test: `app/test/levels_screen_test.dart`

**Steps:**

- [ ] **Step 1: Write the failing widget test** (fixture copied from `onboarding_screen_test.dart`: real bundle, `AppDatabase.memory()`, `PalabraServices.wire`, Russian l10n, pump `LevelsScreen` inside the same `MaterialApp` shell that test uses):

```dart
    testWidgets('shows six level cards with bundle totals', (tester) async {
      await pumpLevels(tester);
      for (final level in cefrLevels) {
        expect(find.textContaining('$level: '), findsOneWidget);
      }
      // Totals come from meta, not from copy.
      final a1 = services.dictionary.levelCounts['A1']!;
      expect(find.textContaining('A1: $a1'), findsOneWidget);
    });

    testWidgets('toggling a level persists it and starts the feed', (tester) async {
      await pumpLevels(tester);
      await tester.tap(find.byKey(const ValueKey('level-A1')));
      await tester.pumpAndSettle();

      final settings = await services.settings.read();
      expect(SettingsRepository.enabledLevelsOf(settings), {'A1'});
      // The toggle triggered a top-up: fresh units now exist.
      final units = await db.select(db.learningUnits).get();
      expect(units, isNotEmpty);
    });

    testWidgets('the provenance line is on screen', (tester) async {
      await pumpLevels(tester);
      expect(find.text(l10n.levelsProvenance), findsOneWidget);
    });
```

- [ ] **Step 2: Run** `cd app && flutter test test/levels_screen_test.dart` — expected: **FAIL** (no `levels_screen.dart`).

- [ ] **Step 3: Implement `levels_screen.dart`:**

```dart
import 'package:flutter/material.dart';

import '../../app.dart';
import '../../data/settings_repository.dart';
import '../../diagnostics/error_log.dart';
import '../../domain/level/cefr_level.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../theme/palabra_spacing.dart';
import '../../theme/palabra_typography.dart';
import '../../ui/palabra_scaffold.dart';

/// «Уровни» — the catalog channel's control panel.
///
/// Six checkboxes and two honest sentences. Enabling a level is THE decision
/// that lets catalog words into the introduction queue (the spec's deliberate
/// Inbox bypass), so the hint says what will happen and the provenance line
/// says what a level is — an AI estimate, not a certificate. Progress here is
/// «изучаются X из Y»; the dictionary screen keeps its documented
/// no-mastery-bars rule, so these numbers live on THIS screen only.
class LevelsScreen extends StatefulWidget {
  const LevelsScreen({super.key});

  @override
  State<LevelsScreen> createState() => _LevelsScreenState();
}

class _LevelsScreenState extends State<LevelsScreen> {
  Set<String> _enabled = const {};
  Map<String, int> _learned = const {};
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    _load();
  }

  Future<void> _load() async {
    final services = AppScope.of(context);
    final settings = await services.settings.read();
    final learned = await services.vocabulary.learnedPerLevel();
    if (!mounted) return;
    setState(() {
      _enabled = SettingsRepository.enabledLevelsOf(settings);
      _learned = learned;
    });
  }

  Future<void> _toggle(String level, bool enable) async {
    final services = AppScope.of(context);
    final next = {..._enabled};
    enable ? next.add(level) : next.remove(level);
    setState(() => _enabled = next);
    await services.settings.setEnabledLevels(next);
    if (enable) {
      // Words start flowing now, not on the next launch. Fire-and-forget for
      // the same reason boot's call is: the screen must not block on it.
      try {
        await services.levelImport.topUpIfNeeded();
      } catch (error, stack) {
        ErrorLog.installed?.record(error, stack, context: 'level toggle');
      }
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = AppScope.of(context);
    final totals = services.dictionary.levelCounts;
    final limit = services.initialSettings.dailyNewUnitLimit;

    return PalabraScreen(
      title: l10n.levelsTitle,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: PalabraSpacing.lg),
        children: [
          Text(l10n.levelsEnableHint, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.sm),
          Text(l10n.levelsPacing(limit), style: PalabraTypography.label),
          const SizedBox(height: PalabraSpacing.lg),
          for (final level in cefrLevels)
            CheckboxListTile(
              key: ValueKey('level-$level'),
              value: _enabled.contains(level),
              onChanged: (v) => _toggle(level, v ?? false),
              title: Text(l10n.levelsCard(level, totals[level] ?? 0)),
              subtitle: Text(
                l10n.levelsLearned(_learned[level] ?? 0, totals[level] ?? 0),
                style: PalabraTypography.label,
              ),
            ),
          const SizedBox(height: PalabraSpacing.xl),
          Text(l10n.levelsProvenance, style: PalabraTypography.gloss),
        ],
      ),
    );
  }
}
```

- [ ] **Step 4: Run the test** — expected: **PASS**. Run `flutter analyze` — clean.

- [ ] **Step 5: Commit**

```bash
git add app/lib/src/features/levels app/test/levels_screen_test.dart
git commit -m "Add the Levels screen"
```

---

- [ ] ## Task 4: Settings — the Levels entry point, the seed demoted to legacy

**Files:**
- Modify: `app/lib/src/features/settings/settings_screen.dart`
- Test: extend `app/test/settings_screen_test.dart` if present, else the navigation test that covers Settings rows

**Steps:**

- [ ] **Step 1:** In the settings build, add a group + row ABOVE the current textbook-seed group, using the file's own idioms (`_group`, `_push`):

```dart
        _group(l10n.levelsTitle),
        ListTile(
          key: const ValueKey('settings-levels'),
          title: Text(l10n.settingsLevelsRow),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const LevelsScreen()),
        ),
```

Retitle the existing seed group label to `l10n.settingsSeedLegacy` (the row itself, its progress line and `seedStep` top-up behaviour stay — legacy but harmless, per the spec).

- [ ] **Step 2: Failing test first** (a widget test asserting the row exists and pushes `LevelsScreen`), run, implement, run — **PASS**. `flutter analyze` clean.

- [ ] **Step 3: Commit**

```bash
git add app/lib/src/features/settings/settings_screen.dart app/test
git commit -m "Settings: link to Levels, demote the textbook seed to legacy"
```

---

- [ ] ## Task 5: First run — level multiselect replaces the 500/all choice

**Files:**
- Modify: `app/lib/src/features/onboarding/onboarding_screen.dart`
- Modify: `app/test/onboarding_screen_test.dart`

**Steps:**

- [ ] **Step 1: Rewrite the failing test.** The screen's contract becomes: «Начну со своих слов» still FIRST and visually a peer; six `CheckboxListTile`s (keys `onboarding-level-A1`.. ); one `OutlinedButton` `l10n.onboardingLevelsStart`, disabled while nothing is checked; checking A1 + tapping it sets `enabledLevels == {'A1'}`, creates fresh units, and flips `onboardingSeen`; choosing own words flips `onboardingSeen` and imports nothing; the reassurance line shows. Update the existing hierarchy assertions (same-widget/same-width) to cover the new button set; delete the 500/2920 import tests.

- [ ] **Step 2: Run** — expected: **FAIL** (old UI). 

- [ ] **Step 3: Implement.** In `onboarding_screen.dart`: drop `firstSliceRank` and `_import`; state gains `final _picked = <String>{};`; the three seed buttons are replaced by (own-words button unchanged and first):

```dart
          const SizedBox(height: PalabraSpacing.lg),
          Text(l10n.onboardingLevelsBody, style: PalabraTypography.gloss),
          const SizedBox(height: PalabraSpacing.sm),
          for (final level in cefrLevels)
            CheckboxListTile(
              key: ValueKey('onboarding-level-$level'),
              value: _picked.contains(level),
              onChanged: _busy
                  ? null
                  : (v) => setState(
                      () => v! ? _picked.add(level) : _picked.remove(level)),
              title: Text(l10n.levelsCard(
                level,
                _levelCounts(context)[level] ?? 0,
              )),
            ),
          const SizedBox(height: PalabraSpacing.sm),
          OutlinedButton(
            onPressed: _busy || _picked.isEmpty ? null : _startWithLevels,
            child: Text(l10n.onboardingLevelsStart),
          ),
```

with:

```dart
  /// Enables the picked levels and lets the paced feed take over.
  ///
  /// No progress bar: the top-up creates ~a month of introductions (tens of
  /// units), not the old 500-lemma copy. `onboardingSeen` flips after the
  /// settings write, so a crash mid-top-up costs words, never the gate.
  Future<void> _startWithLevels() async {
    if (_busy) return;
    setState(() => _busy = true);
    final services = AppScope.of(context);
    try {
      await services.settings.setEnabledLevels(_picked);
      await services.levelImport.topUpIfNeeded();
      await services.settings.setOnboardingSeen(value: true);
    } catch (error, stack) {
      ErrorLog.installed?.record(error, stack, context: 'onboarding levels');
      if (!mounted) return;
      PalabraMessenger.show(context, AppLocalizations.of(context).errorTitle);
      setState(() => _busy = false);
    }
  }

  Map<String, int> _levelCounts(BuildContext context) =>
      AppScope.of(context).dictionary.levelCounts;
```

Rewrite the class doc comment: the three-peers argument now defends «own words first, levels as one peer choice», the copy-discipline paragraph now points at the subtitle/AI qualifiers, and the reassurance paragraph describes pacing instead of the Inbox. Delete `_bundleWordCount` if now unused (`onboardingBody` may still use it — keep whichever the ARB still references).

- [ ] **Step 4: Run** `flutter test test/onboarding_screen_test.dart test/copy_truthfulness_test.dart` — **PASS**; `flutter analyze` clean; full `flutter test` — **PASS** (the navigation/first-run-gate tests exercise this screen).

- [ ] **Step 5: Commit**

```bash
git add app/lib/src/features/onboarding/onboarding_screen.dart app/test/onboarding_screen_test.dart
git commit -m "First run: choose CEFR levels instead of textbook rank slices"
```

---

- [ ] ## Task 6: Bundle browser — level and topic filters

**Files:**
- Modify: `app/lib/src/features/vocabulary/bundle_browse_screen.dart`
- Test: `app/test/bundle_browse_screen_test.dart` (create if absent, fixture per `onboarding_screen_test.dart`)

**Steps:**

- [ ] **Step 1: Failing test:** pumping the browser and tapping the `A1` chip leaves only A1 rows (assert via the rendered rows' lemma texts all belonging to A1 in the bundle); tapping a topic chip filters likewise; `l10n.bundleFilterAll` resets.

- [ ] **Step 2: Implement.** State gains `String? _level; int? _topicId;`. Above the list (inside the existing scroll structure, after the search field), a horizontally scrollable chips row in the `_Choices` spirit:

```dart
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: PalabraSpacing.gutter),
            child: Row(children: [
              ChoiceChip(
                label: Text(l10n.bundleFilterAll),
                selected: _level == null,
                onSelected: (_) => _refilter(level: null),
              ),
              for (final level in cefrLevels) ...[
                const SizedBox(width: PalabraSpacing.xs),
                ChoiceChip(
                  key: ValueKey('browse-level-$level'),
                  label: Text(level),
                  selected: _level == level,
                  onSelected: (_) => _refilter(level: level),
                ),
              ],
            ]),
          ),
```

plus an identical row for topics built from `dictionary.topics()` (`label_ru` as the chip label, id as the value), and:

```dart
  /// Filters restart paging from a clean slate — cursor state and loaded rows
  /// belong to the previous filter, and mixing pages from two filters shows
  /// duplicates. Same reset discipline as a new search query.
  void _refilter({String? level, int? topicId, bool topicChanged = false}) {
    setState(() {
      if (topicChanged) {
        _topicId = topicId;
      } else {
        _level = level;
      }
      _rows = [];
      _generation++;
    });
    _loadMore();
  }
```

and the `dictionary.browse(...)` call site gains `level: _level, topicId: _topicId` (match the actual parameter threading at `bundle_browse_screen.dart:305`; search mode ignores filters — searching is already an override today).

- [ ] **Step 3: Run** the widget test + `flutter analyze` — **PASS**/clean. Full `flutter test` — **PASS**.

- [ ] **Step 4: Commit**

```bash
git add app/lib/src/features/vocabulary/bundle_browse_screen.dart app/test/bundle_browse_screen_test.dart
git commit -m "Bundle browser: filter by CEFR level and topic"
```

---

- [ ] ## Task 7: Final gate

**Steps:**

- [ ] **Step 1:** `cd app && flutter analyze` — no issues; `flutter test` — full suite PASS.
- [ ] **Step 2:** Manual pass on macOS (`flutter run -d macos`): first run shows the level multiselect; enable A1 → review session serves A1 words; Settings → Уровни shows progress; browser chips filter; word card of a level word shows «из каталога, уровень A1».
- [ ] **Step 3:** Commit any gate fixes:

```bash
git add -A && git commit -m "CEFR levels UI: final gate fixes"
```

---

## Out of scope

- Pipeline/data (subsystem 1), data layer (subsystem 2).
- Deleting the legacy seed top-up — demoted, not removed; removal is the owner's later call.
- A placement/screening test («уже знаю» flow) — explicitly declined by the owner in the design grill.

## Self-review notes (already applied)

- Task 1 runs FIRST because `copy_truthfulness_test.dart` constrains every string the later tasks introduce; the old reassurance sentence is the one pre-existing string that must change for honesty.
- `LevelsScreen` reads totals from `meta` (`levelCounts`) — no count is ever typed into copy, same rule as `_bundleWordCount`.
- The dictionary screen's no-mastery-bars rule (`dictionary_screen.dart:33`) is respected: progress numbers appear only on the Levels screen.
- `learnedPerLevel` lives in `VocabularyRepository` (Task 2) because no other subsystem provides it; it is UI-serving and small.
