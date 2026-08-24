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
import 'package:palabra/src/features/vocabulary/word_card_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// «Учить все значения» end to end: the word card button, the «Словарь»
/// multi-select, and the Инбокс selection bar — all through the same sheet
/// and the same one-transaction engine.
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
