import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/speech/tts_service.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/inbox/inbox_screen.dart';
import 'package:palabra/src/features/vocabulary/dictionary_screen.dart';
import 'package:palabra/src/features/vocabulary/study_all_meanings_sheet.dart';
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// «Учить все значения» end to end: the word card (instant, snackbar undo),
/// the «Словарь» multi-select and the Инбокс selection bar (both through the
/// confirm sheet) — all on the same one-transaction engine.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final l10n = AppLocalizationsRu();

  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late Directory scratch;
  late PalabraServices services;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    scratch = await Directory.systemTemp.createTemp('palabra-study-all');

    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // `androidProbe: true` picks the `isLanguageInstalled` branch — same
      // seam vocabulary_screens_test uses.
      tts: TtsService(engine: _FakeTtsEngine(), androidProbe: true),
    );
  });

  tearDown(() {
    // The database is deliberately not closed — see shutdown().
    scratch.deleteSync(recursive: true);
  });

  Future<CaptureResult> capture(String word) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the bundle');
    return services.capture.captureSense(
      enrichment: enrichment!,
      sense: enrichment.senses.first,
    );
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: AppScope(services: services, child: child),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Bounded frames instead of settling — see vocabulary_screens_test.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// All live sense units of [lemmaId], via the senses' ids.
  Future<List<LearningUnit>> senseUnitsOf(String lemmaId) async {
    final senses =
        await (db.select(db.senses)
              ..where((s) => s.lemmaId.equals(lemmaId))
              ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
            .get();
    final ids = [for (final s in senses) s.id];
    return (db.select(
      db.learningUnits,
    )..where((u) => u.senseId.isIn(ids))).get();
  }

  group('word card', () {
    testWidgets('«Учить все значения» activates every usable sense', (
      tester,
    ) async {
      final hablar = await capture('hablar');

      await pump(tester, WordCardScreen(lemmaId: hablar.lemmaId));
      await pumpFrames(tester);

      // The button sits below several sense rows in a lazy ListView (same
      // shape as wordCardSectionConjugation in word_card_golden_test.dart):
      // plain `ensureVisible` cannot find an element that has not been
      // inflated yet, so scroll it into view first.
      await tester.scrollUntilVisible(
        find.text(l10n.studyAllTitle),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(l10n.studyAllTitle));
      await pumpFrames(tester);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units.length, greaterThan(1));
      for (final unit in units) {
        expect(unit.status, UnitStatus.active);
      }
      // The button asks for ≥2 non-active usable senses; they are all active
      // now, so it must be gone.
      expect(find.text(l10n.studyAllTitle), findsNothing);

      await shutdown(tester);
    });

    testWidgets('hidden below the ≥2-sense threshold', (tester) async {
      // casa carries exactly one usable sense in the bundle (see
      // promote_all_meanings_test.dart's revive test) — the button must not
      // offer a batch of one.
      final casa = await capture('casa');

      await pump(tester, WordCardScreen(lemmaId: casa.lemmaId));
      await pumpFrames(tester);

      expect(find.text(l10n.studyAllTitle), findsNothing);

      await shutdown(tester);
    });
  });

  group('dictionary multi-select', () {
    testWidgets(
      'long-press selects, the sheet confirms, every meaning goes active',
      (tester) async {
        final hablar = await capture('hablar');
        await services.promotion.promote([hablar.learningUnitId]);

        await pump(tester, const DictionaryScreen());
        await pumpFrames(tester);

        await tester.longPress(find.text('hablar'));
        await pumpFrames(tester, frames: 3);

        // The selection bar appears with the word counted.
        expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

        await tester.tap(find.text(l10n.studyAllSelected(1)));
        await pumpFrames(tester);

        // The sheet is open and states the honest plan (N > 0 meanings).
        expect(find.byType(StudyAllMeaningsSheet), findsOneWidget);

        // Confirm INSIDE the sheet (the bar button has the same label, so the
        // finder is scoped to the sheet).
        await tester.tap(
          find.descendant(
            of: find.byType(StudyAllMeaningsSheet),
            matching: find.byType(FilledButton),
          ),
        );
        await pumpFrames(tester);

        // Result step reports, «Готово» closes.
        await tester.tap(find.text(l10n.actionDone));
        await pumpFrames(tester);

        final units = await senseUnitsOf(hablar.lemmaId);
        expect(units.length, greaterThan(1));
        for (final unit in units) {
          expect(unit.status, UnitStatus.active);
        }

        await shutdown(tester);
      },
    );

    testWidgets('«Выбрать всё» selects the whole filtered collection', (
      tester,
    ) async {
      final hablar = await capture('hablar');
      final mesa = await capture('mesa');
      await services.promotion.promote([
        hablar.learningUnitId,
        mesa.learningUnitId,
      ]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);

      await tester.longPress(find.text('mesa'));
      await pumpFrames(tester, frames: 3);
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.tap(find.text(l10n.actionSelectAll));
      await pumpFrames(tester, frames: 3);

      expect(find.text(l10n.studyAllSelected(2)), findsOneWidget);
      expect(find.text(l10n.dictionarySelectedCount(2)), findsOneWidget);

      await shutdown(tester);
    });

    testWidgets('typing a search exits selection mode', (tester) async {
      final hablar = await capture('hablar');
      await services.promotion.promote([hablar.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'mes');
      await pumpFrames(tester, frames: 4); // clears the 180ms debounce

      expect(
        find.text(l10n.studyAllSelected(1)),
        findsNothing,
        reason:
            'a new query is a new list — the selection over the old '
            'one exits rather than promising a stale count',
      );

      await shutdown(tester);
    });

    testWidgets('firing over a selection that left the list says so', (
      tester,
    ) async {
      final hablar = await capture('hablar');
      await services.promotion.promote([hablar.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);

      // Removed on "another tab" while selected here.
      await services.promotion.dismiss([hablar.learningUnitId]);
      await pumpFrames(tester, frames: 3);

      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester, frames: 3);

      expect(find.text(l10n.dictionarySelectionGone), findsOneWidget);
      expect(find.text(l10n.studyAllSelected(1)), findsNothing);

      await shutdown(tester);
    });

    testWidgets('the sheet says so when every meaning is already studied', (
      tester,
    ) async {
      final hablar = await capture('hablar');
      await services.promotion.promoteAllMeanings([hablar.lemmaId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);
      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester);

      expect(find.text(l10n.studyAllNothingNew), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(StudyAllMeaningsSheet),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
        reason: 'a confirm the user could tap for nothing',
      );
      expect(find.text(l10n.actionClose), findsOneWidget);

      await shutdown(tester);
    });

    testWidgets('the pace slider paces this very batch', (tester) async {
      final hablar = await capture('hablar');
      await services.promotion.promote([hablar.learningUnitId]);

      await pump(tester, const DictionaryScreen());
      await pumpFrames(tester);
      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);
      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester);

      // Full-width drag left pins the slider to its minimum (5/day).
      await tester.drag(find.byType(Slider), const Offset(-500, 0));
      await pumpFrames(tester, frames: 2);
      await tester.tap(
        find.descendant(
          of: find.byType(StudyAllMeaningsSheet),
          matching: find.byType(FilledButton),
        ),
      );
      await pumpFrames(tester);
      await tester.tap(find.text(l10n.actionDone));
      await pumpFrames(tester);

      final written = await services.settings.read();
      expect(
        written.dailyNewUnitLimit,
        5,
        reason: 'the slider must be written before the promotion',
      );
      final units = await senseUnitsOf(hablar.lemmaId);
      final introduced = units.where((u) => u.dueAt != null).length;
      final days = units.map((u) => u.dueAt).toSet().length;
      expect(
        days,
        (introduced + 4) ~/ 5,
        reason: 'slots must spread at the pace this sheet just wrote',
      );

      await shutdown(tester);
    });
  });

  group('inbox', () {
    testWidgets('third bar button studies selected words with all meanings', (
      tester,
    ) async {
      final hablar = await capture('hablar'); // sits in the Инбокс

      await pump(tester, const InboxScreen());
      await pumpFrames(tester);

      await tester.longPress(find.text('hablar'));
      await pumpFrames(tester, frames: 3);

      // Select-all appears in the app bar during selection.
      expect(find.text(l10n.actionSelectAll), findsOneWidget);
      // The third button, next to «В словарь (1)» and «Убрать (1)».
      expect(find.text(l10n.inboxPromoteSelected(1)), findsOneWidget);
      expect(find.text(l10n.studyAllSelected(1)), findsOneWidget);

      await tester.tap(find.text(l10n.studyAllSelected(1)));
      await pumpFrames(tester);

      expect(find.byType(StudyAllMeaningsSheet), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(StudyAllMeaningsSheet),
          matching: find.byType(FilledButton),
        ),
      );
      await pumpFrames(tester);
      await tester.tap(find.text(l10n.actionDone));
      await pumpFrames(tester);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units.length, greaterThan(1));
      for (final unit in units) {
        expect(unit.status, UnitStatus.active);
      }
      // The word left the Инбокс: its row is gone after the reload.
      expect(find.text('hablar'), findsNothing);

      // The whole batch is one gesture; «Отменить» must reverse one gesture.
      await tester.tap(find.text(l10n.actionUndo));
      await pumpFrames(tester);

      expect(
        find.text('hablar'),
        findsOneWidget,
        reason: 'undo puts the word back in the inbox',
      );
      final unitsAfterUndo = await senseUnitsOf(hablar.lemmaId);
      expect(
        unitsAfterUndo,
        hasLength(1),
        reason: 'created sibling units are hard-deleted on undo',
      );
      expect(unitsAfterUndo.single.status, UnitStatus.inbox);

      await shutdown(tester);
    });
  });
}

/// An engine with Spanish "installed" and nothing else: the word card must
/// resolve `isAvailable` without touching a platform channel.
class _FakeTtsEngine implements TtsEngine {
  @override
  Future<Object?> isLanguageAvailable(String language) async => true;

  @override
  Future<Object?> isLanguageInstalled(String language) async => true;

  @override
  Future<Object?> languages() async => <Object?>['es-ES'];

  @override
  Future<Object?> voices() async => <Object?>[];

  @override
  Future<void> setLanguage(String language) async {}

  @override
  Future<void> setVoice(Map<String, String> voice) async {}

  @override
  Future<void> setSpeechRate(double rate) async {}

  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}
}
