import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/app.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:palabra/src/features/inbox/inbox_row.dart';
import 'package:palabra/src/features/inbox/inbox_screen.dart';
import 'package:palabra/src/l10n/generated/app_localizations.dart';
import 'package:palabra/src/l10n/generated/app_localizations_ru.dart';
import 'package:palabra/src/theme/palabra_theme.dart';
import 'package:path/path.dart' as p;

/// The Инбокс, driven against a real service graph and an in-memory database.
///
/// Two claims here can only be made by a widget test, and both are load-bearing.
///
/// **The windowing.** A 600-row Инбокс that hydrates 600 rows and one that
/// hydrates 60 look identical on screen; the difference is 15–30ms of
/// deserialisation on the UI isolate per swipe, at a gesture rate of roughly one
/// every 700ms. Only the screen's own bookkeeping can show which one is running.
///
/// **The undo.** Optimistic removal plus a snapshot-restoring undo is two
/// systems that have to agree — the list the user sees and the rows the database
/// holds — and «Отменить» is the only path where they are written by different
/// code. The introduction slot freeing itself is part of that claim: nothing
/// decrements a counter, the reservation is derived from a live `COUNT`, and a
/// test is the only place that fact is ever checked.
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
    scratch = await Directory.systemTemp.createTemp('palabra-inbox');
    services = await PalabraServices.wire(
      db: db,
      dictionary: dictionary,
      // Never written to: nothing here exports. `ArchiveService` is part of the
      // graph and a path is what it replaces on a restore.
      databasePath: p.join(scratch.path, 'palabra.sqlite'),
      clock: clock,
    );
  });

  tearDown(() {
    // The database is deliberately not closed — see [shutdown].
    scratch.deleteSync(recursive: true);
  });

  /// Writes [count] inbox-status sense units, newest first.
  ///
  /// Direct inserts rather than [CaptureRepository]: 600 real captures through
  /// the enrichment path would take longer than the whole suite, and what is
  /// under test here is the screen, not the capture write path.
  ///
  /// `createdAt` descends with the index so the default sort (newest first,
  /// frequency as tie-break) puts `palabra0` at the top and `palabraN` at the
  /// bottom — a deterministic order the range-extension test can name positions
  /// in. Every [verbAt]-th lemma gets six presente forms, which is what makes
  /// the promotion cascade — and the row's «+6 форм» — real.
  Future<void> seedInbox(int count, {int verbAt = 0}) async {
    final now = clock.nowMs();
    final isVerb = <int, bool>{
      for (var i = 0; i < count; i++) i: verbAt > 0 && i % verbAt == 0,
    };

    await db.batch((batch) {
      for (var i = 0; i < count; i++) {
        batch.insert(
          db.lemmas,
          LemmasCompanion.insert(
            id: 'l$i',
            createdAt: now,
            updatedAt: now,
            word: 'palabra$i',
            language: 'es',
            partOfSpeech: isVerb[i]! ? 'verb' : 'noun',
            frequencyRank: Value(i + 1),
            dataSource: DataSource.openData,
          ),
        );
      }
    });

    await db.batch((batch) {
      for (var i = 0; i < count; i++) {
        batch.insert(
          db.senses,
          SensesCompanion.insert(
            id: 's$i',
            createdAt: now,
            updatedAt: now,
            lemmaId: 'l$i',
            gloss: 'значение $i',
            dataSource: DataSource.openData,
          ),
        );
        if (!isVerb[i]!) continue;
        for (var form = 0; form < 6; form++) {
          batch.insert(
            db.conjugationForms,
            ConjugationFormsCompanion.insert(
              id: 'f$i-$form',
              createdAt: now,
              updatedAt: now,
              lemmaId: 'l$i',
              form: 'palabra$i-$form',
              tense: 'presente',
              mood: 'indicative',
              person: form % 3 + 1,
              number: form < 3 ? 'sg' : 'pl',
            ),
          );
        }
      }
    });

    await db.batch((batch) {
      for (var i = 0; i < count; i++) {
        batch.insert(
          db.learningUnits,
          LearningUnitsCompanion.insert(
            id: 'u$i',
            createdAt: now - i,
            updatedAt: now,
            kind: UnitKind.sense,
            senseId: Value('s$i'),
            status: UnitStatus.inbox,
          ),
        );
      }
    });
  }

  Future<void> pumpInbox(WidgetTester tester, {double textScale = 1}) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: PalabraTheme.light,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: AppScope(services: services, child: const InboxScreen()),
        ),
      ),
    );
    // One frame to mount, then enough to drain the id load, the settings read
    // and the first window hydration.
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  /// Pumps a bounded number of frames instead of settling.
  Future<void> pumpFrames(WidgetTester tester, {int frames = 12}) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  InboxScreenState screenState(WidgetTester tester) =>
      tester.state<InboxScreenState>(find.byType(InboxScreen));

  /// Tears the tree down at the end of a test.
  ///
  /// The screen holds a live Drift subscription, and disposing the tree is what
  /// cancels it before the binding checks for pending timers. The database is
  /// deliberately NOT closed, here or in `tearDown`: `db.close()` waits on
  /// futures whose continuations were scheduled inside `testWidgets`'s fake
  /// async zone, so from `tearDown` it can never complete and the run hangs with
  /// no failure printed. Every database here is in-memory and dies with the
  /// process.
  Future<void> shutdown(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    // ONE MILLISECOND, not a zero-duration pump: Drift defers its stream-store
    // cleanup onto a zero-duration timer when the last subscription is
    // cancelled, and `pump()` with no duration does not fire it.
    await tester.pump(const Duration(milliseconds: 1));
  }

  /// Swipes a row far enough to pass `Dismissible`'s 40% threshold.
  Future<void> swipe(
    WidgetTester tester,
    String headword, {
    required bool right,
  }) async {
    await tester.drag(find.text(headword), Offset(right ? 600 : -600, 0));
    await pumpFrames(tester);
  }

  group('windowing', () {
    testWidgets('600 rows, one window of entries', (tester) async {
      await seedInbox(600);
      await pumpInbox(tester);

      // The whole ordered id list is held — that is what «осталось N», stable
      // positions and «Разобрать всё» are computed from...
      expect(find.text(l10n.inboxHeader(600)), findsOneWidget);
      // ...and exactly one window of it has been turned into objects. The other
      // 540 rows are 540 ids and nothing else.
      expect(screenState(tester).hydratedCount, 60);
      // Fewer still are widgets: `ListView.builder` only ever asks for the
      // viewport plus its cache extent, which is what the window is sized for.
      expect(tester.widgetList(find.byType(InboxRow)).length, lessThan(20));

      await shutdown(tester);
    });

    testWidgets(
      'scrolling past the window hydrates the next one, not the rest',
      (tester) async {
        await seedInbox(600);
        await pumpInbox(tester);

        // Jumped rather than dragged: one window is some 5000pt of rows, and a
        // synthetic drag that far is a dozen gestures whose landing points
        // depend on the row height. The filter chips are a horizontal
        // `Scrollable` in the same tree, hence the axis predicate.
        tester
            .state<ScrollableState>(
              find.byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              ),
            )
            .position
            .jumpTo(8000);
        await pumpFrames(tester);

        final hydrated = screenState(tester).hydratedCount;
        expect(hydrated, greaterThan(60));
        // Whatever the row height turns out to be, a screenful of scrolling must
        // never have deserialised the whole Инбокс.
        expect(hydrated, lessThan(300));

        await shutdown(tester);
      },
    );
  });

  group('one gesture', () {
    testWidgets(
      'swipe right promotes, and undo restores the row AND its slot',
      (tester) async {
        await seedInbox(600);
        await pumpInbox(tester);
        expect(find.text('palabra0'), findsOneWidget);

        await swipe(tester, 'palabra0', right: true);

        // Optimistic removal: the row is gone from the list...
        expect(find.text('palabra0'), findsNothing);
        // ...the header still names the batch, and «осталось» appears only now
        // that it says something the header does not.
        expect(find.text(l10n.inboxHeader(600)), findsOneWidget);
        expect(find.text(l10n.inboxRemaining(599)), findsOneWidget);
        // ...and the write really happened.
        final promoted = await (db.select(
          db.learningUnits,
        )..where((u) => u.id.equals('u0'))).getSingle();
        expect(promoted.status, UnitStatus.active);
        expect(await services.introductionScheduler.queuedCount(), 1);

        // The snackbar names the word rather than counting it.
        expect(find.text(l10n.inboxPromotedWord('palabra0')), findsOneWidget);
        await tester.tap(find.text(l10n.actionUndo));
        await pumpFrames(tester);

        final restored = await (db.select(
          db.learningUnits,
        )..where((u) => u.id.equals('u0'))).getSingle();
        expect(restored.status, UnitStatus.inbox);
        expect(restored.dueAt, isNull);
        // Nothing decremented anything: the reservation is derived from a live
        // COUNT of units still waiting, so restoring the unit frees its day.
        expect(await services.introductionScheduler.queuedCount(), 0);
        expect(find.text('palabra0'), findsOneWidget);
        expect(find.text(l10n.inboxRemaining(599)), findsNothing);

        await shutdown(tester);
      },
    );

    testWidgets('swipe left removes without touching status, and restore '
        'returns the word to the Инбокс', (tester) async {
      await seedInbox(20);
      await pumpInbox(tester);

      await swipe(tester, 'palabra0', right: false);
      expect(find.text('palabra0'), findsNothing);
      expect(find.text(l10n.inboxDismissedWord('palabra0')), findsOneWidget);

      final removed = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals('u0'))).getSingle();
      // «Убрать» is a soft delete, deliberately NOT «Отложить»: leaving `status`
      // alone is exactly what makes «Вернуть» exact with no extra column — a
      // removed inbox word comes back to the Инбокс, a removed active one comes
      // back to the Словарь.
      expect(removed.status, UnitStatus.inbox);
      expect(removed.deletedAt, isNotNull);

      await services.promotion.restore(['u0']);
      expect(await services.triage.inboxIds(), contains('u0'));

      await shutdown(tester);
    });

    testWidgets('a failed write re-fetches the list and says so', (
      tester,
    ) async {
      await seedInbox(20);
      await pumpInbox(tester);

      // A write that fails for a reason the app cannot foresee. Reads still
      // work, which is the case that matters: the screen has to be able to
      // recover the truth it just guessed wrong about.
      await db.customStatement(
        'CREATE TRIGGER refuse_updates BEFORE UPDATE ON learning_units '
        "BEGIN SELECT RAISE(ABORT, 'inbox test'); END",
      );

      await swipe(tester, 'palabra0', right: true);

      expect(find.text(l10n.inboxWriteFailed), findsOneWidget);
      // A silent desync would have left a phantom row that came back on the
      // next launch; instead the list is re-read and the word is still here.
      expect(find.text('palabra0'), findsOneWidget);
      expect(find.text(l10n.inboxHeader(20)), findsOneWidget);
      final untouched = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals('u0'))).getSingle();
      expect(untouched.status, UnitStatus.inbox);

      await shutdown(tester);
    });
  });

  group('multi-select', () {
    testWidgets('«выбрать до сюда» selects the span between two long presses', (
      tester,
    ) async {
      await seedInbox(20);
      await pumpInbox(tester);

      await tester.longPress(find.text('palabra0'));
      await pumpFrames(tester, frames: 3);
      // One long press is one selected row, and the title says so rather than
      // the list quietly changing meaning.
      expect(find.text(l10n.inboxSelectedCount(1)), findsOneWidget);
      expect(find.text(l10n.inboxPromoteSelected(1)), findsOneWidget);

      await tester.longPress(find.text('palabra4'));
      await pumpFrames(tester, frames: 3);

      // Offered, never performed silently: a long press that jumped from one
      // selected row to forty is indistinguishable from a misfire.
      expect(find.text(l10n.inboxSelectToHere), findsOneWidget);
      await tester.tap(find.text(l10n.inboxSelectToHere));
      await pumpFrames(tester, frames: 3);

      expect(find.text(l10n.inboxSelectedCount(5)), findsOneWidget);
      expect(find.text(l10n.inboxPromoteSelected(5)), findsOneWidget);
      expect(find.text(l10n.inboxDismissSelected(5)), findsOneWidget);

      // And the span is the intended one, not five arbitrary rows.
      await tester.tap(find.text(l10n.inboxPromoteSelected(5)));
      await pumpFrames(tester);

      final active = await (db.select(
        db.learningUnits,
      )..where((u) => u.status.equalsValue(UnitStatus.active))).get();
      expect([for (final unit in active) unit.id]..sort(), [
        'u0',
        'u1',
        'u2',
        'u3',
        'u4',
      ]);
      expect(find.text(l10n.inboxPromotedCount(5)), findsOneWidget);

      await shutdown(tester);
    });
  });

  group('«Разобрать всё»', () {
    testWidgets('the sheet quotes the date the promotion actually assigned', (
      tester,
    ) async {
      // Five of the twenty-five are verbs carrying six presente forms, so the
      // promotion creates 30 units nobody swiped for — correction A8's whole
      // point, and the reason the sheet may not compute its own arithmetic.
      await seedInbox(25, verbAt: 5);
      await pumpInbox(tester);

      await tester.tap(find.text(l10n.inboxTriageAll));
      await pumpFrames(tester, frames: 6);

      expect(find.text(l10n.wordsCount(25)), findsOneWidget);
      expect(find.text(l10n.inboxPromoteSelected(25)), findsOneWidget);

      await tester.tap(find.text(l10n.inboxPromoteSelected(25)));
      await pumpFrames(tester);

      final active = await (db.select(
        db.learningUnits,
      )..where((u) => u.status.equalsValue(UnitStatus.active))).get();
      // 25 senses and nothing else. It was 55 while the five verbs in this batch
      // each cascaded six presente forms.
      expect(active.length, 25);
      final lastDueAt = active
          .map((unit) => unit.dueAt!)
          .reduce((a, b) => a > b ? a : b);

      expect(
        find.text(l10n.bulkPromoteDone(l10n.wordsCount(25))),
        findsOneWidget,
      );
      // The date is `PromoteAction.lastDueAt`, and the count beside it is UNITS.
      // 25 now rather than 55: a promotion creates one unit per meaning and the
      // five verbs in this batch no longer cascade six presente forms each. The
      // line still says «единиц» because the pace divides units, not words.
      expect(
        find.text(
          l10n.bulkPromotePlan(
            l10n.unitsCount(25),
            10,
            DateTime.fromMillisecondsSinceEpoch(lastDueAt),
          ),
        ),
        findsOneWidget,
      );

      await shutdown(tester);
    });

    testWidgets('«Отменить» inside the sheet puts every row back', (
      tester,
    ) async {
      await seedInbox(25, verbAt: 5);
      await pumpInbox(tester);

      await tester.tap(find.text(l10n.inboxTriageAll));
      await pumpFrames(tester, frames: 6);
      await tester.tap(find.text(l10n.inboxPromoteSelected(25)));
      await pumpFrames(tester);

      await tester.tap(find.text(l10n.actionUndo));
      await pumpFrames(tester);

      // The 30 conjugation units are HARD deleted: seconds old, no review
      // history, never seen by anyone, so a tombstone for them would be a row
      // every future query steps over forever.
      expect(await db.select(db.learningUnits).get(), hasLength(25));
      expect(await services.introductionScheduler.queuedCount(), 0);
      expect(await services.triage.inboxIds(), hasLength(25));
      expect(find.text(l10n.inboxHeader(25)), findsOneWidget);

      await shutdown(tester);
    });
  });

  group('filters', () {
    testWidgets('«Глаголы» narrows the list and says so when it is empty', (
      tester,
    ) async {
      await seedInbox(10, verbAt: 5);
      await pumpInbox(tester);
      expect(find.text(l10n.inboxHeader(10)), findsOneWidget);

      await tester.tap(find.text(l10n.inboxFilterVerbs));
      await pumpFrames(tester, frames: 6);

      expect(find.text(l10n.inboxHeader(2)), findsOneWidget);
      // «+6 форм» used to close this line. It went with the cascade: promoting a
      // verb creates one card, so there is nothing left to warn about — and the
      // number would now read «+123 форм», a promise nothing is about to keep.
      expect(find.text('verb · #1'), findsWidgets);

      await tester.tap(find.text(l10n.inboxFilterMine));
      await pumpFrames(tester, frames: 6);

      // Seeded rows carry no `lesson` source, so «Мои» keeps them and the two
      // filters compose rather than replacing one another.
      expect(find.text(l10n.inboxHeader(2)), findsOneWidget);

      await shutdown(tester);
    });

    testWidgets('an empty Инбокс offers the bundle, an empty filter does not', (
      tester,
    ) async {
      await pumpInbox(tester);

      expect(find.text(l10n.inboxEmptyTitle), findsOneWidget);
      // 2920 in the shipped bundle's frozen textbook seed, none imported.
      // NOT `meta['lemmas']` (9000, the whole v3 catalog since the level/topic
      // chips shipped) — reusing that key here would make this assertion pass
      // even if the screen went back to offering the catalog's own count.
      final seedWords = int.parse(dictionary.meta['seed_lemmas']!);
      expect(seedWords, 2920);
      expect(find.text(l10n.inboxSeedRemaining(seedWords)), findsOneWidget);

      await tester.tap(find.text(l10n.inboxFilterVerbs));
      await pumpFrames(tester, frames: 6);

      // Telling somebody who tapped «Глаголы» that they have caught nothing at
      // all is simply false.
      expect(find.text(l10n.inboxFilterEmpty), findsOneWidget);
      expect(find.text(l10n.inboxEmptyTitle), findsNothing);

      await shutdown(tester);
    });
  });

  group('external writes', () {
    testWidgets('a word caught on another tab appears without a reload', (
      tester,
    ) async {
      await seedInbox(3);
      await pumpInbox(tester);
      expect(find.text(l10n.inboxHeader(3)), findsOneWidget);

      // The screen's list is not a stream — that is the whole windowing design —
      // so a count that GREW is the one signal that says re-read.
      await db.batch((batch) {
        batch.insert(
          db.lemmas,
          LemmasCompanion.insert(
            id: 'lx',
            createdAt: clock.nowMs() + 1000,
            updatedAt: clock.nowMs(),
            word: 'nuevo',
            language: 'es',
            partOfSpeech: 'adj',
            dataSource: DataSource.openData,
          ),
        );
      });
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: 'sx',
              createdAt: clock.nowMs() + 1000,
              updatedAt: clock.nowMs(),
              lemmaId: 'lx',
              gloss: 'новый',
              dataSource: DataSource.openData,
            ),
          );
      await db
          .into(db.learningUnits)
          .insert(
            LearningUnitsCompanion.insert(
              id: 'ux',
              createdAt: clock.nowMs() + 1000,
              updatedAt: clock.nowMs(),
              kind: UnitKind.sense,
              senseId: const Value('sx'),
              status: UnitStatus.inbox,
            ),
          );
      await pumpFrames(tester);

      expect(find.text(l10n.inboxHeader(4)), findsOneWidget);
      expect(find.text('nuevo'), findsOneWidget);

      await shutdown(tester);
    });
  });

  group('layout', () {
    testWidgets('nothing overflows and every tap target is reachable', (
      tester,
    ) async {
      await seedInbox(12, verbAt: 3);
      await pumpInbox(tester);

      // Goldens do not detect overflow; a thrown exception does.
      expect(tester.takeException(), isNull);

      final handle = tester.ensureSemantics();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();

      await shutdown(tester);
    });

    testWidgets('and nothing overflows at 2x text either', (tester) async {
      await seedInbox(12, verbAt: 3);
      await pumpInbox(tester, textScale: 2);

      // The chip bar is a fixed-height box in an `AppBar.bottom`, so it is the
      // one part of this screen that cannot simply grow — and the person who
      // set 2x type is exactly the person a barber's-pole overflow fails.
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.inboxFilterVerbs), findsOneWidget);

      await shutdown(tester);
    });
  });
}
