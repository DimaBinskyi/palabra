import 'dart:math' show Random;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/review_queue.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// The order of a session is a product decision, so it is tested as one.
///
/// Two halves. The pure functions are exercised on hand-built [QueueEntry]
/// lists — no database, no clock — because each of them encodes an argument
/// ("the genuinely at-risk words first", "six forms of one verb are not six
/// questions") that has to be checkable on its own. The SQL half then proves
/// the two due predicates and the closed-loop introduction budget against a
/// real database.
void main() {
  group('orderTiers', () {
    test('overdue learning precedes everything else', () {
      final ordered = orderTiers([
        _entry('fresh', state: FsrsState.fresh, freqGlobal: 1),
        _entry('review', state: FsrsState.review, stabilityProxy: 0.9),
        _entry('learning', state: FsrsState.learning, dueAt: 5000),
        _entry('relearning', state: FsrsState.relearning, dueAt: 1000),
      ]);

      expect(
        [for (final entry in ordered) entry.unitId],
        // Within the ladder tier, oldest due first — minutes mean minutes.
        ['relearning', 'learning', 'review', 'fresh'],
      );
    });

    test('review units emerge in ascending retrievability', () {
      final ordered = orderTiers([
        _entry('safe', state: FsrsState.review, stabilityProxy: 0.95),
        _entry('shaky', state: FsrsState.review, stabilityProxy: 0.42),
        _entry('gone', state: FsrsState.review, stabilityProxy: 0.10),
      ]);

      // Not by dueAt: once due_at is snapped to the day boundary dozens of
      // cards share it, so it stops discriminating and a session cut short
      // would drop the words most at risk.
      expect(
        [for (final entry in ordered) entry.unitId],
        ['gone', 'shaky', 'safe'],
      );
    });

    test('fresh units are ordered by global frequency, unranked LAST', () {
      final ordered = orderTiers([
        _entry('mine', state: FsrsState.fresh),
        _entry('rare', state: FsrsState.fresh, freqGlobal: 900),
        _entry('common', state: FsrsState.fresh, freqGlobal: 3),
      ]);

      expect(
        [for (final entry in ordered) entry.unitId],
        ['common', 'rare', 'mine'],
      );
    });

    test('ties break on id, so the order is total and reproducible', () {
      final ordered = orderTiers([
        _entry('b', state: FsrsState.review, stabilityProxy: 0.5, dueAt: 10),
        _entry('a', state: FsrsState.review, stabilityProxy: 0.5, dueAt: 10),
      ]);
      expect([for (final entry in ordered) entry.unitId], ['a', 'b']);
    });
  });

  group('applyReviewLimit', () {
    test('a limit of 40 admits exactly 40 review-state units', () {
      final entries = [
        for (var i = 0; i < 100; i++)
          _entry(
            'r${i.toString().padLeft(3, '0')}',
            state: FsrsState.review,
            dueAt: 1000 + i,
            stabilityProxy: i / 100,
          ),
      ];

      final capped = applyReviewLimit(entries, 40);
      expect(capped, hasLength(40));
    });

    test('the OLDEST-due survive, in the order they arrived', () {
      final entries = [
        // Deliberately ordered by risk, which is the reverse of due order.
        _entry('newest', state: FsrsState.review, dueAt: 300),
        _entry('oldest', state: FsrsState.review, dueAt: 100),
        _entry('middle', state: FsrsState.review, dueAt: 200),
      ];

      final capped = applyReviewLimit(entries, 2);
      // Which two survive is decided oldest-first; the order they are asked in
      // is still the risk order the caller handed in.
      expect([for (final e in capped) e.unitId], ['oldest', 'middle']);
    });

    test('learning and fresh units are never capped', () {
      final entries = [
        _entry('l1', state: FsrsState.learning, dueAt: 1),
        _entry('l2', state: FsrsState.relearning, dueAt: 2),
        _entry('r1', state: FsrsState.review, dueAt: 3),
        _entry('f1', state: FsrsState.fresh),
        _entry('f2', state: FsrsState.fresh),
      ];

      final capped = applyReviewLimit(entries, 0);
      expect([for (final e in capped) e.unitId], ['l1', 'l2', 'f1', 'f2']);
    });
  });

  group('applyFreshLimit', () {
    test('admits at most the budget, keeping the incoming order', () {
      final entries = [
        _entry('r1', state: FsrsState.review),
        for (var i = 0; i < 5; i++) _entry('f$i', state: FsrsState.fresh),
      ];

      final capped = applyFreshLimit(entries, 2);
      expect([for (final e in capped) e.unitId], ['r1', 'f0', 'f1']);
    });

    test('an exhausted budget admits none at all', () {
      final entries = [
        _entry('r1', state: FsrsState.review),
        _entry('f1', state: FsrsState.fresh),
      ];
      expect(applyFreshLimit(entries, 0), hasLength(1));
      expect(applyFreshLimit(entries, -3), hasLength(1));
    });
  });

  group('interleaveFresh', () {
    test('one fresh unit lands after every four known ones', () {
      final entries = [
        for (var i = 0; i < 12; i++) _entry('r$i', state: FsrsState.review),
        for (var i = 0; i < 3; i++) _entry('f$i', state: FsrsState.fresh),
      ];

      final mixed = interleaveFresh(entries, everyN: 4);
      final freshAt = [
        for (var i = 0; i < mixed.length; i++)
          if (mixed[i].isFresh) i,
      ];
      expect(freshAt, [4, 9, 14]);
    });

    test('more fresh than reviews simply follow at the end', () {
      final entries = [
        _entry('r0', state: FsrsState.review),
        for (var i = 0; i < 3; i++) _entry('f$i', state: FsrsState.fresh),
      ];

      final mixed = interleaveFresh(entries, everyN: 4);
      expect([for (final e in mixed) e.unitId], ['r0', 'f0', 'f1', 'f2']);
    });

    test('a first session of nothing but fresh units keeps them all', () {
      final entries = [
        for (var i = 0; i < 5; i++) _entry('f$i', state: FsrsState.fresh),
      ];
      expect(interleaveFresh(entries), hasLength(5));
    });
  });

  group('spaceSiblings', () {
    test('six forms of one verb never land within three of each other', () {
      // Six forms need five gaps of three, so eighteen other cards is the
      // point below which the guarantee stops being reachable at all.
      final entries = [
        for (var i = 0; i < 6; i++)
          _entry('form$i', state: FsrsState.fresh, siblingKey: 'hablar'),
        for (var i = 0; i < 18; i++)
          _entry('other$i', state: FsrsState.review, siblingKey: 'noun$i'),
      ];

      final spaced = spaceSiblings(entries, minGap: 3);

      expect(spaced, hasLength(24));
      expect(_minSiblingGap(spaced, 'hablar'), greaterThan(3));
    });

    test('the sense unit is spaced from its own conjugations', () {
      // After the cascade a verb owns SEVEN units on one lemma, and the sense
      // unit is the one that gives the conjugations away.
      final entries = [
        _entry('sense', state: FsrsState.review, siblingKey: 'hacer'),
        for (var i = 0; i < 6; i++)
          _entry('form$i', state: FsrsState.fresh, siblingKey: 'hacer'),
        for (var i = 0; i < 20; i++)
          _entry('other$i', state: FsrsState.review, siblingKey: 'other$i'),
      ];

      expect(_minSiblingGap(spaceSiblings(entries), 'hacer'), greaterThan(3));
    });

    test('siblings DO become adjacent once nothing else remains', () {
      // The weaker guarantee, stated on purpose: burying five of six forms to
      // tomorrow would strand them daily.
      final entries = [
        for (var i = 0; i < 4; i++)
          _entry('form$i', state: FsrsState.fresh, siblingKey: 'hablar'),
      ];

      final spaced = spaceSiblings(entries, minGap: 3);
      expect(spaced, hasLength(4));
      expect(_minSiblingGap(spaced, 'hablar'), 1);
    });

    test('units with no lemma are never treated as siblings', () {
      final entries = [
        for (var i = 0; i < 4; i++)
          _entry('headless$i', state: FsrsState.fresh),
      ];
      expect(
        [for (final e in spaceSiblings(entries)) e.unitId],
        ['headless0', 'headless1', 'headless2', 'headless3'],
      );
    });
  });

  group('the two due predicates', () {
    late AppDatabase db;
    late FixedClock clock;
    late ReviewQueue queue;
    late _Deck deck;

    setUp(() {
      db = AppDatabase.memory();
      clock = FixedClock(DateTime(2026, 8, 14, 9));
      queue = ReviewQueue(
        db,
        scheduler: PalabraScheduler(
          clock: clock,
          enableFuzzing: false,
          random: Random(7),
        ),
      );
      deck = _Deck(db);
    });

    tearDown(() => db.close());

    test(
      'learning units are due by exact instant, plus 20m look-ahead',
      () async {
        await deck.unit(
          id: 'soon',
          state: FsrsState.learning,
          dueAt: DateTime(2026, 8, 14, 9, 19),
        );
        await deck.unit(
          id: 'later',
          state: FsrsState.learning,
          dueAt: DateTime(2026, 8, 14, 9, 21),
        );

        final due = await queue.dueEntries();
        expect([for (final e in due) e.unitId], ['soon']);
      },
    );

    test('review units are due by DAY, not by instant', () async {
      // Scheduled from a 09:00 review two days ago; an 08:00 session must not
      // see it a day late, forever.
      await deck.unit(
        id: 'today',
        state: FsrsState.review,
        dueAt: DateTime(2026, 8, 14, 23, 30),
      );
      await deck.unit(
        id: 'tomorrow',
        state: FsrsState.review,
        dueAt: DateTime(2026, 8, 15, 4),
      );

      final due = await queue.dueEntries();
      expect([for (final e in due) e.unitId], ['today']);
    });

    test('03:59 belongs to yesterday and 04:01 to today', () async {
      await deck.unit(
        id: 'at-cutoff',
        state: FsrsState.review,
        dueAt: DateTime(2026, 8, 14, 4),
      );

      clock.now = DateTime(2026, 8, 14, 3, 59);
      expect(await queue.dueEntries(), isEmpty);

      clock.now = DateTime(2026, 8, 14, 4, 1);
      expect(await queue.dueEntries(), hasLength(1));
    });

    test('inbox, suspended and removed units are never due', () async {
      final at = DateTime(2026, 8, 14, 6);
      await deck.unit(id: 'inbox', dueAt: at, status: UnitStatus.inbox);
      await deck.unit(id: 'paused', dueAt: at, status: UnitStatus.suspended);
      final removed = await deck.unit(id: 'gone', dueAt: at);
      await (db.update(db.learningUnits)..where((u) => u.id.equals(removed)))
          .write(LearningUnitsCompanion(deletedAt: Value(clock.nowMs())));
      await deck.unit(id: 'live', dueAt: at);

      final due = await queue.dueEntries();
      expect([for (final e in due) e.unitId], ['live']);
    });

    test('a unit whose sense was removed is an orphan, not a card', () async {
      final unitId = await deck.unit(
        id: 'orphan',
        dueAt: DateTime(2026, 8, 14),
      );
      final unit = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals(unitId))).getSingle();

      await (db.update(db.senses)..where((s) => s.id.equals(unit.senseId!)))
          .write(SensesCompanion(deletedAt: Value(clock.nowMs())));

      expect(await queue.dueEntries(), isEmpty);
    });
  });

  group('build', () {
    late AppDatabase db;
    late FixedClock clock;
    late ReviewQueue queue;
    late _Deck deck;

    setUp(() {
      db = AppDatabase.memory();
      clock = FixedClock(DateTime(2026, 8, 14, 9));
      queue = ReviewQueue(
        db,
        scheduler: PalabraScheduler(
          clock: clock,
          enableFuzzing: false,
          random: Random(7),
        ),
      );
      deck = _Deck(db);
    });

    tearDown(() => db.close());

    test('a full session is capped at 40 reviews plus 10 introductions', () async {
      for (var i = 0; i < 100; i++) {
        await deck.unit(
          id: 'r${i.toString().padLeft(3, '0')}',
          state: FsrsState.review,
          dueAt: DateTime(2026, 8, 14).subtract(Duration(days: i)),
          stability: 20 + i.toDouble(),
        );
      }
      for (var i = 0; i < 30; i++) {
        await deck.unit(
          id: 'f${i.toString().padLeft(3, '0')}',
          dueAt: DateTime(2026, 8, 14),
          rank: i + 1,
        );
      }

      final session = await queue.build();

      expect(session.where((e) => e.isReview), hasLength(40));
      expect(session.where((e) => e.isFresh), hasLength(10));
      // The whole promise: three weeks away still produces one normal session.
      expect(session, hasLength(50));
    });

    test('overdue learning still opens the session', () async {
      for (var i = 0; i < 8; i++) {
        await deck.unit(
          id: 'r$i',
          state: FsrsState.review,
          dueAt: DateTime(2026, 8, 13),
          stability: 10,
        );
      }
      await deck.unit(
        id: 'ladder',
        state: FsrsState.relearning,
        dueAt: DateTime(2026, 8, 14, 8, 55),
        stability: 0.5,
      );

      final session = await queue.build();
      expect(session.first.unitId, 'ladder');
    });

    test('introductions already made today shrink the budget', () async {
      for (var i = 0; i < 20; i++) {
        await deck.unit(
          id: 'f${i.toString().padLeft(2, '0')}',
          dueAt: DateTime(2026, 8, 14),
          rank: i + 1,
        );
      }
      // Four units met for the first time at 07:00 — inside this review day.
      for (var i = 0; i < 4; i++) {
        await deck.unit(
          id: 'seen$i',
          state: FsrsState.review,
          dueAt: DateTime(2026, 8, 20),
          stability: 5,
        );
        await deck.log(
          unitId: 'seen$i',
          at: DateTime(2026, 8, 14, 7),
          newStability: 3.1,
        );
      }

      expect(await queue.introducedToday(), 4);
      expect(await queue.freshBudgetToday(dailyNewUnitLimit: 10), 6);

      final session = await queue.build(dailyNewUnitLimit: 10);
      // Without this the day after a skipped one hands out twenty new words.
      expect(session.where((e) => e.isFresh), hasLength(6));
    });

    test('a re-exposure log is not an introduction', () async {
      await deck.unit(
        id: 'again',
        state: FsrsState.relearning,
        dueAt: DateTime(2026, 8, 20),
        stability: 1,
      );
      // Introduced yesterday, failed and re-shown today.
      await deck.log(
        unitId: 'again',
        at: DateTime(2026, 8, 13, 9),
        newStability: 2.0,
      );
      await deck.log(unitId: 'again', at: DateTime(2026, 8, 14, 9));

      expect(await queue.introducedToday(), 0);
    });

    test('yesterday introductions do not spend today budget', () async {
      await deck.unit(
        id: 'old',
        state: FsrsState.review,
        dueAt: DateTime(2026, 8, 20),
        stability: 5,
      );
      await deck.log(
        unitId: 'old',
        at: DateTime(2026, 8, 13, 20),
        newStability: 2.0,
      );

      expect(await queue.introducedToday(), 0);
      expect(await queue.freshBudgetToday(dailyNewUnitLimit: 10), 10);
    });

    test(
      'six presente forms of one verb are spaced across the session',
      () async {
        final hablar = await deck.lemma(word: 'hablar', rank: 12);
        for (var i = 0; i < 6; i++) {
          await deck.formUnit(
            id: 'form$i',
            lemmaId: hablar,
            person: (i % 3) + 1,
            number: i < 3 ? 'sg' : 'pl',
            state: FsrsState.review,
            dueAt: DateTime(2026, 8, 14),
            stability: 4,
          );
        }
        for (var i = 0; i < 20; i++) {
          await deck.unit(
            id: 'w${i.toString().padLeft(2, '0')}',
            state: FsrsState.review,
            dueAt: DateTime(2026, 8, 14),
            stability: 6 + i.toDouble(),
          );
        }

        final session = await queue.build();
        expect(_minSiblingGap(session, hablar), greaterThan(3));
      },
    );

    test('the session size is the queue, by construction', () async {
      for (var i = 0; i < 12; i++) {
        await deck.unit(
          id: 'r$i',
          state: FsrsState.review,
          dueAt: DateTime(2026, 8, 14),
          stability: 3,
        );
      }
      expect(await queue.sessionSize(), (await queue.build()).length);
    });
  });
}

/// Smallest number of positions between two units sharing [siblingKey].
///
/// `1` means adjacent. The guarantee is that this exceeds `minGap` for as long
/// as any non-sibling card is left to interleave with.
int _minSiblingGap(List<QueueEntry> entries, String siblingKey) {
  final positions = [
    for (var i = 0; i < entries.length; i++)
      if (entries[i].siblingKey == siblingKey) i,
  ];
  var smallest = entries.length;
  for (var i = 1; i < positions.length; i++) {
    final gap = positions[i] - positions[i - 1];
    if (gap < smallest) smallest = gap;
  }
  return smallest;
}

/// A [QueueEntry] with only the field under test filled in.
///
/// [stabilityProxy] IS the retrievability — these functions are pure, so the
/// test states the value directly instead of reconstructing an FSRS card that
/// happens to decay to it.
QueueEntry _entry(
  String id, {
  required FsrsState state,
  int dueAt = 0,
  int? freqGlobal,
  String? siblingKey,
  double stabilityProxy = 0,
}) => QueueEntry(
  unitId: id,
  state: state,
  dueAt: dueAt,
  freqGlobal: freqGlobal,
  siblingKey: siblingKey,
  retrievability: stabilityProxy,
);

/// Inserts the rows a queue needs, and nothing else.
///
/// Hand-built rather than captured from the bundle: the queue cares about FSRS
/// state, `due_at` and the lemma behind a unit, none of which the bundle has an
/// opinion about, and a fixture that says exactly what it means is the one that
/// still reads as a specification in a year.
class _Deck {
  _Deck(this.db);

  final AppDatabase db;
  var _seq = 0;

  Future<String> lemma({String? word, int? rank}) async {
    final id = 'lemma-${_seq++}';
    await db
        .into(db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: id,
            word: word ?? id,
            language: 'es',
            partOfSpeech: 'noun',
            freqGlobal: Value(rank),
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    return id;
  }

  Future<String> unit({
    required String id,
    required DateTime dueAt,
    FsrsState state = FsrsState.fresh,
    UnitStatus status = UnitStatus.active,
    String? lemmaId,
    int? rank,
    double stability = 0,
    double difficulty = 5,
    int? lapses,
    DateTime? lastReviewedAt,
  }) async {
    final lemma = lemmaId ?? await this.lemma(rank: rank);
    final senseId = 'sense-${_seq++}';
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: senseId,
            lemmaId: lemma,
            gloss: 'значение $senseId',
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );

    return _insertUnit(
      id: id,
      kind: UnitKind.sense,
      senseId: senseId,
      state: state,
      status: status,
      dueAt: dueAt,
      stability: stability,
      difficulty: difficulty,
      lapses: lapses ?? 0,
      lastReviewedAt: lastReviewedAt,
    );
  }

  Future<String> formUnit({
    required String id,
    required String lemmaId,
    required int person,
    required String number,
    required DateTime dueAt,
    FsrsState state = FsrsState.fresh,
    double stability = 0,
    DateTime? lastReviewedAt,
  }) async {
    final formId = 'form-${_seq++}';
    await db
        .into(db.conjugationForms)
        .insert(
          ConjugationFormsCompanion.insert(
            id: formId,
            lemmaId: lemmaId,
            form: 'habl$person$number',
            tense: 'presente',
            mood: 'indicative',
            person: person,
            number: number,
            createdAt: 0,
            updatedAt: 0,
          ),
        );

    return _insertUnit(
      id: id,
      kind: UnitKind.conjugationForm,
      conjugationFormId: formId,
      state: state,
      status: UnitStatus.active,
      dueAt: dueAt,
      stability: stability,
      difficulty: 5,
      lapses: 0,
      lastReviewedAt: lastReviewedAt,
    );
  }

  /// A review log. [newStability] null makes it an in-session re-exposure.
  Future<void> log({
    required String unitId,
    required DateTime at,
    double? newStability,
    ReviewGrade grade = ReviewGrade.good,
  }) => db
      .into(db.reviewLogs)
      .insert(
        ReviewLogsCompanion.insert(
          id: 'log-${_seq++}',
          learningUnitId: unitId,
          reviewedAt: at.millisecondsSinceEpoch,
          grade: grade,
          newStability: Value(newStability),
          exerciseType: ExerciseType.mcRecognition,
          isCorrect: true,
          createdAt: at.millisecondsSinceEpoch,
          updatedAt: at.millisecondsSinceEpoch,
        ),
      );

  Future<String> _insertUnit({
    required String id,
    required UnitKind kind,
    required FsrsState state,
    required UnitStatus status,
    required DateTime dueAt,
    required double stability,
    required double difficulty,
    required int lapses,
    String? senseId,
    String? conjugationFormId,
    DateTime? lastReviewedAt,
  }) async {
    // `FsrsMemory` asserts fresh <=> never reviewed <=> reps == 0, so a fixture
    // that sets a state without a history would fail inside the queue rather
    // than in the test that built it.
    final reviewed = state == FsrsState.fresh
        ? null
        : (lastReviewedAt ?? dueAt.subtract(const Duration(days: 3)));

    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: kind,
            senseId: Value(senseId),
            conjugationFormId: Value(conjugationFormId),
            status: status,
            fsrsState: Value(state),
            fsrsStability: Value(stability),
            fsrsDifficulty: Value(difficulty),
            fsrsStep: Value(state == FsrsState.review ? null : 0),
            reps: Value(reviewed == null ? 0 : 1),
            lapses: Value(lapses),
            lastReviewedAt: Value(reviewed?.millisecondsSinceEpoch),
            dueAt: Value(dueAt.millisecondsSinceEpoch),
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    return id;
  }
}
