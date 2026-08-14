import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/queries.dart'
    show lemmaKeyOf, startOfReviewDayMs;
import 'package:palabra/src/data/seed/seed_importer.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/shell/home_shell.dart';
import 'package:palabra/src/features/vocabulary/widgets/sense_row.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// Three defects an adversarial read of the shipped MVP found, each of which is
/// the product saying something it promised never to say.
///
/// They have nothing in common technically — a word card, a nav badge and the
/// seed importer — and everything in common as copy: each one volunteers a
/// number, or a word, that the user did not ask for and cannot act on. The brief
/// forbids exactly that, so they are tested together, next to the reasoning.
///
/// Everything runs against the REAL shipped bundle and an in-memory user
/// database, because two of the three are about what a specific real count does
/// on screen.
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
    scratch = await Directory.systemTemp.createTemp('palabra-restraint');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
      // The isolate wrapper cannot serialise an in-memory database, which is
      // the whole reason `SeedImporter.import` is a separate, pure half.
      importSeed:
          ({
            required int fromRankExclusive,
            required int toRankInclusive,
            SeedImportProgress? onProgress,
          }) => SeedImporter(dictionary, clock: clock).import(
            db,
            fromRankExclusive: fromRankExclusive,
            toRankInclusive: toRankInclusive,
            onProgress: onProgress,
          ),
    );
  });

  tearDown(() {
    // The database is deliberately NOT closed: `db.close()` waits on futures
    // whose continuations were scheduled inside `testWidgets`'s fake async zone,
    // nothing drains that zone once the body returns, and the run would hang
    // with no failure printed. Every database here is in-memory.
    scratch.deleteSync(recursive: true);
  });

  Future<CaptureResult> capture(String word) async {
    final enrichment = await services.enrichment.lookup(
      word,
      lang: dictionary.lang,
      glossLang: dictionary.glossLang,
    );
    expect(enrichment, isNotNull, reason: '$word must be in the shipped bundle');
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

  /// Pumps a bounded number of frames instead of settling: the shell autofocuses
  /// the capture field, and a blinking caret schedules a frame forever, so
  /// `pumpAndSettle` never returns.
  Future<void> settle(WidgetTester tester, {int frames = 8}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // ONE millisecond, not zero: drift defers its stream-store cleanup onto a
    // zero-duration timer when the last subscription is cancelled, and `pump()`
    // with no duration does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  // -------------------------------------------------------------------------
  // The word card never volunteers a failure count
  // -------------------------------------------------------------------------

  group('the schedule line on a word card', () {
    /// Captures `casa`, promotes it, and forces the FSRS state a real review
    /// would have left behind.
    ///
    /// A noun on purpose: promoting a verb cascades six presente units and this
    /// group is about one line of text, not about the cascade.
    Future<SenseCard> reviewed({required int lapses, int? dueInDays}) async {
      final captured = await capture('casa');
      await services.promotion.promote([captured.learningUnitId]);
      await (db.update(db.learningUnits)
            ..where((u) => u.id.equals(captured.learningUnitId)))
          .write(
            LearningUnitsCompanion(
              fsrsState: const Value(FsrsState.review),
              fsrsStability: const Value(6),
              fsrsDifficulty: const Value(5),
              reps: const Value(3),
              lapses: Value(lapses),
              // Measured from the START of the review day, which is what the
              // row measures against — a due date pinned to 09:00 would sit
              // 6.2 days out and read «через 7 дней», which is right and makes
              // for a confusing assertion.
              dueAt: Value(
                dueInDays == null
                    ? null
                    : startOfReviewDayMs(clock.nowUtc()) +
                          dueInDays * Duration.millisecondsPerDay,
              ),
            ),
          );

      final card = await services.vocabulary.wordCard(captured.lemmaId);
      return card!.senses.firstWhere((s) => s.unit != null);
    }

    Future<void> pumpRow(WidgetTester tester, SenseCard sense) => pump(
      tester,
      Scaffold(
        body: SenseRow(
          sense: sense,
          dayStartMs: startOfReviewDayMs(clock.nowUtc()),
          onPromote: () {},
          onSuspend: () {},
          onResume: () {},
          onEdit: () {},
          onRevert: () {},
        ),
      ),
    );

    testWidgets('says nothing at all about lapses when there are none', (
      tester,
    ) async {
      // The defect: `_scheduleLine` built `lapsesCount(unit.lapses)`
      // unconditionally, so a word answered correctly three sessions running
      // read «следующее повторение через 6 дней · держится ~6 дней · 0 срывов».
      // A relapse counter on a word with no relapses is a score with a zero in
      // it, and this product has no scores.
      final sense = await reviewed(lapses: 0, dueInDays: 6);
      await pumpRow(tester, sense);

      expect(
        find.text(
          l10n.wordCardScheduleLineNoLapses(
            l10n.daysCount(6),
            l10n.daysCount(6),
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('срыв'),
        findsNothing,
        reason:
            'a word that has never been forgotten must not be told how many '
            'times it has not been forgotten',
      );
      await shutdown(tester);
    });

    testWidgets('and states them plainly when there are', (tester) async {
      // Kept, not dropped: on a word that really has lapsed, the count is not a
      // score but the explanation for why an old word is still on a short
      // interval — and it is the number the leech suggestion is derived from.
      final sense = await reviewed(lapses: 2, dueInDays: 6);
      await pumpRow(tester, sense);

      expect(
        find.text(
          l10n.wordCardScheduleLine(
            l10n.daysCount(6),
            l10n.daysCount(6),
            l10n.lapsesCount(2),
          ),
        ),
        findsOneWidget,
      );
      await shutdown(tester);
    });

    testWidgets('the same rule holds for a card that is due now', (
      tester,
    ) async {
      // The second branch of the same method. A card with no `dueAt` is waiting
      // to come back, which is the most common state a user browsing their own
      // dictionary will land on.
      final sense = await reviewed(lapses: 0);
      await pumpRow(tester, sense);

      expect(
        find.text(l10n.wordCardScheduleDueNowNoLapses(l10n.daysCount(6))),
        findsOneWidget,
      );
      expect(find.textContaining('срыв'), findsNothing);
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // The Инбокс badge is bounded
  // -------------------------------------------------------------------------

  group('the Инбокс badge', () {
    /// A count rendered on the `NavigationBar` itself, not anywhere else.
    Finder navBadge(String label) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(label),
    );

    testWidgets('reports a small inbox exactly', (tester) async {
      // The cap must not start lying early: three words is three words.
      await capture('casa');
      await capture('perro');
      await capture('libro');

      await pump(tester, const HomeShell());
      await settle(tester);

      expect(navBadge('3'), findsOneWidget);
      await shutdown(tester);
    });

    testWidgets('and caps a seeded one at 99+', (tester) async {
      // Ranks 1–150 of the shipped bundle, which is the smallest slice that
      // proves the point and a fraction of what «Все 2920» really imports: that
      // choice puts 2799 rows behind this badge on the first morning, and the
      // uncapped badge then read «999+» — Material's own default — forever.
      final imported = await services.importSeed(
        fromRankExclusive: 0,
        toRankInclusive: 150,
      );
      expect(
        imported.lemmasImported,
        greaterThan(_NavBadgeCap.value),
        reason: 'the fixture has to overflow the cap or it proves nothing',
      );

      await pump(tester, const HomeShell());
      await settle(tester);

      expect(navBadge('${_NavBadgeCap.value}+'), findsOneWidget);
      expect(
        navBadge('${imported.lemmasImported}'),
        findsNothing,
        reason:
            'the raw total is a backlog counter — the same guilt mechanic as '
            'the overdue count this app refuses to compute',
      );
      expect(
        navBadge('999+'),
        findsNothing,
        reason: "Material's default cap is three digits, which is not a cap",
      );
      await shutdown(tester);
    });
  });

  // -------------------------------------------------------------------------
  // «Я это уже знаю» survives a later import
  // -------------------------------------------------------------------------

  group('the seed import', () {
    /// A word inside ranks 1–50, so a small slice is enough to reach it.
    const known = 'casa';

    Future<void> dismiss(String word) async {
      final enrichment = await services.enrichment.lookup(
        word,
        lang: dictionary.lang,
        glossLang: dictionary.glossLang,
      );
      expect(enrichment, isNotNull);
      await services.vocabulary.dismiss(
        language: enrichment!.language,
        text: enrichment.text,
        partOfSpeech: enrichment.partOfSpeech,
      );
    }

    test('never re-adds a word put away with «я это уже знаю»', () async {
      // The defect: the bundle browser hides dismissed words through
      // `excludedLemmaKeys()`, but the importer only looked at `lemmas` — so
      // «добавить ещё 500» from Settings handed every dismissed word straight
      // back, as a decision the user had already taken and taken against.
      await dismiss(known);
      final result = await services.importSeed(
        fromRankExclusive: 0,
        toRankInclusive: 50,
      );

      expect(result.dismissed, 1);
      expect(
        await (db.select(db.lemmas)..where((l) => l.word.equals(known))).get(),
        isEmpty,
        reason: '«$known» was put away and must not come back on an import',
      );
      // Counted apart from `alreadyPresent`, which means "you have this
      // already" — a dismissed word is precisely the one the user does NOT
      // have.
      expect(result.alreadyPresent, 0);
    });

    test('and imports it again once the dismissal is undone', () async {
      // Settings can put a dismissed word back, and that has to be enough: an
      // exclusion that outlives the row backing it is a word the user can never
      // recover through the UI.
      await dismiss(known);
      final enrichment = await services.enrichment.lookup(
        known,
        lang: dictionary.lang,
        glossLang: dictionary.glossLang,
      );
      await services.vocabulary.undismiss(
        language: enrichment!.language,
        text: enrichment.text,
        partOfSpeech: enrichment.partOfSpeech,
      );

      final result = await services.importSeed(
        fromRankExclusive: 0,
        toRankInclusive: 50,
      );

      expect(result.dismissed, 0);
      expect(
        await (db.select(db.lemmas)..where((l) => l.word.equals(known))).get(),
        hasLength(1),
      );
    });

    test('skips exactly what the bundle browser hides', () async {
      // The two must agree, and they are two different queries in two different
      // layers — the browser filters in memory against
      // `VocabularyRepository.excludedLemmaKeys()`, the importer reads
      // `DismissedLemmas` directly because it runs inside drift's isolate with
      // nothing but an `AppDatabase`. This is the assertion that keeps them one
      // rule: dismiss one word, capture another, and the import must skip both
      // — for its two different reasons.
      await dismiss(known);
      // `día` is rank 11, so it really is inside the slice imported below —
      // capturing a word the import never reaches would assert nothing.
      final caught = await capture('día');

      final excluded = await services.vocabulary.excludedLemmaKeys();
      final caughtLemma = await (db.select(
        db.lemmas,
      )..where((l) => l.id.equals(caught.lemmaId))).getSingle();
      final caughtKey = lemmaKeyOf(
        language: caughtLemma.language,
        text: caughtLemma.word,
        partOfSpeech: caughtLemma.partOfSpeech,
      );

      expect(excluded, contains(caughtKey));
      expect(excluded, hasLength(2));

      final result = await services.importSeed(
        fromRankExclusive: 0,
        toRankInclusive: 50,
      );
      expect(result.dismissed, 1);
      expect(result.alreadyPresent, 1);
      expect(
        await (db.select(db.lemmas)..where((l) => l.word.equals(known))).get(),
        isEmpty,
      );
    });
  });
}

/// The cap the nav badge draws with, restated here rather than imported.
///
/// `_NavBadge` is private to `home_shell.dart` and stays that way — it is a
/// rendering detail of one file. Restating the number in the test that asserts
/// it is the point: a change to the cap has to be made in two places by someone
/// who has read both.
abstract final class _NavBadgeCap {
  static const value = 99;
}
