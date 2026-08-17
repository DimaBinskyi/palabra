import 'dart:math' show Random;

import 'package:drift/drift.dart' show TableUpdate, Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/review_repository.dart';
import 'package:palabra/src/domain/enrichment/enrichment_provider.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/review/review_candidate.dart';
import 'package:palabra/src/domain/srs/answer_match.dart';
import 'package:palabra/src/domain/srs/grade_derivation.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

import 'conjugation_fixture.dart';

/// The single write path, held to the promise that makes it single.
///
/// `review_logs` is the only record from which FSRS parameters could ever be
/// re-optimised for this user, and with no server and no sync a torn write
/// corrupts it silently and permanently — so the atomicity assertions here are
/// not ceremony, they are the whole point of the class.
void main() {
  late AppDatabase db;
  late FixedClock clock;
  late ReviewRepository repo;
  late _Deck deck;

  setUp(() {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    repo = ReviewRepository(
      db,
      scheduler: PalabraScheduler(
        clock: clock,
        enableFuzzing: false,
        random: Random(11),
      ),
    );
    deck = _Deck(db);
  });

  tearDown(() => db.close());

  AnswerOutcome correct({int durationMs = 2000}) => AnswerOutcome.choice(
    exerciseType: ExerciseType.mcRecognition,
    isCorrect: true,
    durationMs: durationMs,
  );

  AnswerOutcome wrong({int durationMs = 4000}) => AnswerOutcome.choice(
    exerciseType: ExerciseType.mcRecognition,
    isCorrect: false,
    durationMs: durationMs,
  );

  group('recordAnswer', () {
    test(
      'a mis-tap writes NOTHING and leaves the unit byte-identical',
      () async {
        await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
        final before = await deck.read('u1');

        final result = await repo.recordAnswer(
          unitId: 'u1',
          outcome: correct(durationMs: misTapFloorMs - 1),
        );

        expect(result.write, ReviewWrite.misTap);
        expect(result.reason, GradeReason.misTap);
        expect(result.grade, isNull);
        // Not "graded Again": nobody reads four Russian glosses in a third of a
        // second, and a fat-finger is not evidence about memory.
        expect(await db.select(db.reviewLogs).get(), isEmpty);
        expect(await deck.read('u1'), before);
        expect(result.shouldRequeue, isTrue);
      },
    );

    test('a graded answer writes one log and one update, atomically', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));

      final batches = <Set<TableUpdate>>[];
      final sub = db.tableUpdates().listen(batches.add);
      final result = await repo.recordAnswer(unitId: 'u1', outcome: correct());
      await pumpEventQueue();
      await sub.cancel();

      expect(result.write, ReviewWrite.scheduled);
      expect(result.grade, ReviewGrade.good);

      final logs = await db.select(db.reviewLogs).get();
      expect(logs, hasLength(1));
      expect(logs.single.learningUnitId, 'u1');
      expect(logs.single.newStability, isNotNull);
      expect(logs.single.exerciseType, ExerciseType.mcRecognition);
      expect(logs.single.isCorrect, isTrue);
      expect(logs.single.reviewedAt, clock.nowMs());

      final unit = await deck.read('u1');
      expect(unit.fsrsState, isNot(FsrsState.fresh));
      expect(unit.reps, 1);
      expect(unit.lastReviewedAt, clock.nowMs());
      expect(unit.fsrsStability, greaterThan(0));

      // Both rows arrive in ONE update batch, which is drift's evidence that
      // they landed in one transaction. Neither can exist without the other.
      expect(batches, hasLength(1));
      expect(batches.single.map((update) => update.table), <String>{
        'learning_units',
        'review_logs',
      });
    });

    test('the raw duration is stored, capped, not the graded one', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));

      await repo.recordAnswer(
        unitId: 'u1',
        outcome: AnswerOutcome.typedAnswer(
          exerciseType: ExerciseType.typedProduction,
          match: AnswerMatch.exact,
          typedText: 'hago',
          expectedLength: 4,
          durationMs: 9 * 60 * 1000,
          timeToFirstKeystrokeMs: 3000,
        ),
      );

      final log = await db.select(db.reviewLogs).getSingle();
      // Clamped for grading, stored raw up to the ceiling: a card the user
      // walked away from is not nine minutes of recall effort, but the value
      // must stay comparable so the thresholds can be retuned.
      expect(log.durationMs, maxPersistedDurationMs);
    });

    test('a suspended unit is rejected, mid-session, with no write', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      final before = await deck.read('u1');

      // «Отложить» from the word card while the session holds the card.
      await (db.update(
        db.learningUnits,
      )..where((u) => u.id.equals('u1'))).write(
        const LearningUnitsCompanion(status: Value(UnitStatus.suspended)),
      );

      final result = await repo.recordAnswer(unitId: 'u1', outcome: correct());

      expect(result.write, ReviewWrite.rejected);
      expect(result.derived, isNull);
      expect(await db.select(db.reviewLogs).get(), isEmpty);
      expect(
        (await deck.read('u1')).copyWith(status: before.status),
        before,
        reason: 'scheduling a suspended unit is how a paused word resumes',
      );
    });

    test('a removed unit is rejected too', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await (db.update(db.learningUnits)..where((u) => u.id.equals('u1')))
          .write(LearningUnitsCompanion(deletedAt: Value(clock.nowMs())));

      final result = await repo.recordAnswer(unitId: 'u1', outcome: correct());
      expect(result.write, ReviewWrite.rejected);
      expect(await db.select(db.reviewLogs).get(), isEmpty);
    });

    test('an unknown unit id is rejected rather than throwing', () async {
      final result = await repo.recordAnswer(
        unitId: 'nobody',
        outcome: correct(),
      );
      expect(result.write, ReviewWrite.rejected);
    });

    test(
      'schedules: false logs the re-exposure and schedules nothing',
      () async {
        await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
        await repo.recordAnswer(unitId: 'u1', outcome: wrong());
        final afterFirst = await deck.read('u1');

        clock.advance(const Duration(seconds: 90));
        final result = await repo.recordAnswer(
          unitId: 'u1',
          outcome: correct(),
          schedules: false,
        );

        expect(result.write, ReviewWrite.logged);
        expect(result.schedule, isNull);

        final logs = await db.select(db.reviewLogs).get();
        expect(logs, hasLength(2));
        final reExposure = logs.firstWhere((log) => log.newStability == null);
        // FSRS ran zero times for this answer: no stability, no difficulty, no
        // interval. Calling it twice in one session corrupts elapsed_days and
        // inflates stability for a word the user just failed.
        expect(reExposure.prevStability, isNull);
        expect(reExposure.newDifficulty, isNull);
        expect(reExposure.scheduledDays, isNull);
        expect(reExposure.grade, ReviewGrade.good);

        // And the unit itself did not move at all.
        expect(await deck.read('u1'), afterFirst);
      },
    );

    test('reps counts scheduled reviews only — the stored invariant', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));

      for (var i = 0; i < 3; i++) {
        clock.advance(const Duration(days: 1));
        await repo.recordAnswer(unitId: 'u1', outcome: correct());
        await repo.recordAnswer(
          unitId: 'u1',
          outcome: correct(),
          schedules: false,
        );
        await repo.recordAnswer(
          unitId: 'u1',
          outcome: correct(durationMs: 100),
        );
      }

      final unit = await deck.read('u1');
      final logs = await db.select(db.reviewLogs).get();
      final scheduled = logs.where((log) => log.newStability != null);

      expect(unit.reps, scheduled.length);
      expect(unit.reps, 3);
      // Six logs, three reps: three re-exposures wrote evidence, and three
      // mis-taps wrote nothing at all.
      expect(logs, hasLength(6));
    });

    test('lapses count forgetting, never failing to learn', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));

      // Failing on the learning ladder means it was never learned.
      await repo.recordAnswer(unitId: 'u1', outcome: wrong());
      expect((await deck.read('u1')).lapses, 0);
      await repo.recordAnswer(unitId: 'u1', outcome: wrong());
      expect((await deck.read('u1')).lapses, 0);

      await deck.makeReviewState('u1');
      final result = await repo.recordAnswer(unitId: 'u1', outcome: wrong());

      expect(result.schedule!.isLapse, isTrue);
      expect((await deck.read('u1')).lapses, 1);
    });

    test('a review-state card is due again on a day boundary', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await deck.makeReviewState('u1');

      final result = await repo.recordAnswer(unitId: 'u1', outcome: correct());
      final dueAt = result.dueAt!.toLocal();

      // Snapped back to the 04:00 cutoff: a card answered at 09:00 must not
      // come back at 09:00, or an 08:00 session meets it a day late forever.
      expect(dueAt.hour, 4);
      expect(dueAt.minute, 0);
      expect(dueAt.second, 0);
    });
  });

  group('leeches', () {
    test(
      'a word is flagged once at six lapses and stays quiet until ten',
      () async {
        await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));

        final flaggedAt = <int>[];
        for (var lapses = 0; lapses < 12; lapses++) {
          await deck.makeReviewState('u1', lapses: lapses);
          final result = await repo.recordAnswer(
            unitId: 'u1',
            outcome: wrong(),
          );
          if (result.becameLeech) flaggedAt.add(lapses + 1);
          clock.advance(const Duration(days: 1));
        }

        // Six, not Anki's eight: our Again is DERIVED, so no self-rating
        // generosity inflates it, and our units are single senses.
        expect(flaggedAt, [6, 10]);
        expect((await deck.read('u1')).leechFlaggedAtLapses, 10);
      },
    );

    test('flagging never suspends the word', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await deck.makeReviewState('u1', lapses: 5);
      await repo.recordAnswer(unitId: 'u1', outcome: wrong());

      // The thesis is that these are words from the user's life: the answer to
      // «I keep forgetting this» is «here is where you met it», not «removed».
      expect((await deck.read('u1')).status, UnitStatus.active);
      expect((await deck.read('u1')).deletedAt, isNull);
    });

    test('the list carries where the word was met', () async {
      await deck.unit(
        id: 'u1',
        dueAt: DateTime(2026, 8, 14),
        word: 'aprovechar',
      );
      await db
          .into(db.sources)
          .insert(
            SourcesCompanion.insert(
              id: 'src-1',
              learningUnitId: 'u1',
              kind: SourceKind.conversation,
              capturedAt: clock.nowMs(),
              contextPhrase: const Value('hay que aprovechar el sol'),
              placeName: const Value('Malasaña'),
              createdAt: clock.nowMs(),
              updatedAt: clock.nowMs(),
            ),
          );

      await deck.makeReviewState('u1', lapses: 5);
      await repo.recordAnswer(unitId: 'u1', outcome: wrong());

      final leeches = await repo.leeches();
      expect(leeches, hasLength(1));
      expect(leeches.single.headword, 'aprovechar');
      expect(leeches.single.lapses, 6);
      expect(leeches.single.contextPhrase, 'hay que aprovechar el sol');
      expect(leeches.single.placeName, 'Malasaña');
    });

    test('acknowledging restarts the four-lapse refractory', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await deck.makeReviewState('u1', lapses: 8);
      await repo.recordAnswer(unitId: 'u1', outcome: wrong());
      expect((await deck.read('u1')).leechFlaggedAtLapses, 9);

      await deck.makeReviewState('u1', lapses: 11);
      await repo.acknowledgeLeech('u1');

      final result = await repo.recordAnswer(unitId: 'u1', outcome: wrong());
      // Would have fired at 13 (9 + 4); acknowledging at 11 pushed it to 15.
      expect(result.becameLeech, isFalse);
      expect((await deck.read('u1')).leechFlaggedAtLapses, 11);
    });

    test('an unflagged word is not on the list', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await deck.makeReviewState('u1', lapses: 5);
      expect(await repo.leeches(), isEmpty);
    });
  });

  group('statsForToday', () {
    test('counts scheduled reviews in this review day only', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await deck.unit(id: 'u2', dueAt: DateTime(2026, 8, 14));

      // 01:30 belongs to the previous day, which is how humans experience a
      // late night.
      clock.now = DateTime(2026, 8, 14, 1, 30);
      await repo.recordAnswer(unitId: 'u1', outcome: correct());

      clock.now = DateTime(2026, 8, 14, 9);
      await repo.recordAnswer(unitId: 'u2', outcome: correct());
      await repo.recordAnswer(unitId: 'u2', outcome: wrong());
      await repo.recordAnswer(
        unitId: 'u2',
        outcome: correct(),
        schedules: false,
      );

      final stats = await repo.statsForToday();
      expect(stats.reviewed, 2);
      expect(stats.correct, 1);
      expect(stats.again, 1);
      expect(stats.introduced, 1);
      expect(stats.accuracy, 0.5);
    });
  });

  group('the counts the UI is allowed to see', () {
    test('the badge is the session size, never the overdue count', () async {
      for (var i = 0; i < 120; i++) {
        await deck.unit(
          id: 'r${i.toString().padLeft(3, '0')}',
          dueAt: DateTime(2026, 8, 14).subtract(Duration(days: i + 1)),
          state: FsrsState.review,
          stability: 30,
        );
      }
      for (var i = 0; i < 25; i++) {
        await deck.unit(
          id: 'f${i.toString().padLeft(2, '0')}',
          dueAt: DateTime(2026, 8, 14),
          rank: i + 1,
        );
      }

      final overview = await repo.overview();
      // Three weeks away must produce a normal session, not «145 просрочено» —
      // the exact number that makes people delete the app.
      expect(overview.sessionSize, 50);
      expect(overview.reviewDue, 40);
      expect(overview.freshDue, 10);
      expect(await repo.watchDueCount().first, 50);
    });

    test('the overview reports what today already holds', () async {
      await deck.unit(id: 'u1', dueAt: DateTime(2026, 8, 14));
      await repo.recordAnswer(unitId: 'u1', outcome: correct());

      final overview = await repo.overview();
      expect(overview.introducedToday, 1);
      expect(overview.reviewedToday, 1);
      expect(overview.remainingNewToday, 9);
      expect(overview.activeUnits, 1);
    });

    test('an empty collection is an empty session, not an error', () async {
      final overview = await repo.overview();
      expect(overview.isEmpty, isTrue);
      expect(overview.sessionSize, 0);
    });
  });

  group('loadCandidates', () {
    late BundledDictionary dictionary;
    late LocalDictionaryProvider provider;
    late CaptureRepository capture;

    setUpAll(() {
      dictionary = BundledDictionary.fromFile(
        'assets/dictionary/dictionary.sqlite',
      );
      provider = LocalDictionaryProvider(dictionary);
    });

    tearDownAll(() => dictionary.dispose());

    setUp(() {
      capture = CaptureRepository(db, clock: clock);
    });

    /// Captures [word] out of the REAL bundle and promotes what it made, which
    /// is the only shape `loadCandidates` will ever see in production.
    Future<LemmaEnrichment> capturePromoted(
      String word, {
      int senseCount = 1,
    }) async {
      final enrichment = (await provider.lookup(
        word,
        lang: 'es',
        glossLang: 'ru',
      ))!;
      for (var i = 0; i < senseCount; i++) {
        await capture.captureSense(
          enrichment: enrichment,
          sense: enrichment.senses[i],
        );
      }
      await (db.update(
        db.learningUnits,
      )..where((u) => u.status.equalsValue(UnitStatus.inbox))).write(
        LearningUnitsCompanion(
          status: const Value(UnitStatus.active),
          dueAt: Value(clock.nowMs()),
        ),
      );
      return enrichment;
    }

    test('one unit carries everything an exercise could need', () async {
      await capturePromoted('hacer', senseCount: 2);
      final unitId = (await db.select(db.learningUnits).get()).first.id;
      await capture.addSource(
        learningUnitId: unitId,
        kind: SourceKind.lesson,
        contextPhrase: 'hay que hacer la cama',
      );

      final candidates = await repo.loadCandidates([unitId]);
      expect(candidates, hasLength(1));

      final candidate = candidates.single;
      expect(candidate.kind, UnitKind.sense);
      expect(candidate.lemma!.word, 'hacer');
      expect(candidate.targetSurface, 'hacer');
      expect(candidate.promptGloss, isNotEmpty);
      expect(candidate.sources.single.contextPhrase, 'hay que hacer la cama');
      // Two senses of one word in the deck is genuinely ambiguous es->ru: the
      // user is shown `hacer` and cannot know which meaning is wanted.
      expect(candidate.lemmaHasOtherSenseUnit, isTrue);
    });

    test('a conjugation unit carries the whole paradigm', () async {
      await capturePromoted('hablar');
      final lemma = await db.select(db.lemmas).getSingle();
      final created = await enrolPresente(
        db,
        capture,
        lemma.id,
        dueAt: clock.nowMs(),
      );
      expect(created, hasLength(6));

      final candidates = await repo.loadCandidates(created);
      expect(candidates, hasLength(6));

      final first = candidates.first;
      expect(first.kind, UnitKind.conjugationForm);
      expect(first.form!.form, isNotEmpty);
      expect(first.targetSurface, first.form!.form);
      // ALL 123 forms, not the six the unit's own tense has. The repository
      // hands over the paradigm and the consumers narrow it — the drill to the
      // asked tense, so `hablado` is never offered as a wrong `tú, presente`;
      // cloze to whatever the sentence actually contains.
      expect(first.siblingForms, hasLength(123));
      expect(
        first.siblingForms.map((f) => f.form),
        containsAll(['hablo', 'hablé', 'hablado']),
      );
      expect(first.promptGloss, isNull);
      expect(first.lemma!.word, 'hablar');
    });

    test('a verb sense unit still carries its paradigm', () async {
      await capturePromoted('hablar');
      final unitId = (await db.select(db.learningUnits).get()).single.id;

      final candidate = (await repo.loadCandidates([unitId])).single;
      // A verb's SENSE unit carries the paradigm too — cloze needs it to spot
      // any inflected form of the verb in a sentence.
      expect(candidate.siblingForms, hasLength(123));
      expect(candidate.lemmaHasOtherSenseUnit, isFalse);
    });

    test('the last exercise type comes back with the unit', () async {
      await capturePromoted('casa');
      final unitId = (await db.select(db.learningUnits).get()).single.id;

      await repo.recordAnswer(unitId: unitId, outcome: correct());
      clock.advance(const Duration(days: 1));
      await repo.recordAnswer(
        unitId: unitId,
        outcome: AnswerOutcome.choice(
          exerciseType: ExerciseType.cloze,
          isCorrect: true,
          durationMs: 4000,
        ),
      );

      final candidate = (await repo.loadCandidates([unitId])).single;
      expect(candidate.lastExerciseType, ExerciseType.cloze);
    });

    test('the user own sentence outranks a bundled one', () async {
      await capturePromoted('casa');
      final sense = (await db.select(db.senses).get()).first;
      final unitId = (await db.select(db.learningUnits).get()).single.id;
      await capture.addUserExample(
        senseId: sense.id,
        text: 'mi casa está en Lavapiés',
      );

      final candidate = (await repo.loadCandidates([unitId])).single;
      expect(candidate.examples.first.dataSource, DataSource.user);
      expect(candidate.examples.first.sentence, 'mi casa está en Lavapiés');
    });

    test('candidates come back in the order the queue asked for', () async {
      await capturePromoted('casa');
      await capturePromoted('perro');
      final ids = [
        for (final u in await db.select(db.learningUnits).get()) u.id,
      ]..sort();

      expect([
        for (final c in await repo.loadCandidates(ids.reversed.toList()))
          c.unitId,
      ], ids.reversed.toList());
    });

    test('a unit suspended under the queue simply drops out', () async {
      await capturePromoted('casa');
      final unitId = (await db.select(db.learningUnits).get()).single.id;
      await capture.suspend(unitId);

      expect(await repo.loadCandidates([unitId]), isEmpty);
    });

    test('an empty queue is not a query', () async {
      expect(await repo.loadCandidates(const []), isEmpty);
    });
  });
}

/// The smallest set of rows a learning unit needs to exist.
class _Deck {
  _Deck(this.db);

  final AppDatabase db;
  var _seq = 0;

  Future<String> unit({
    required String id,
    required DateTime dueAt,
    String? word,
    int? rank,
    FsrsState state = FsrsState.fresh,
    double stability = 0,
  }) async {
    final lemmaId = 'lemma-${_seq++}';
    await db
        .into(db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: lemmaId,
            word: word ?? lemmaId,
            language: 'es',
            partOfSpeech: 'noun',
            frequencyRank: Value(rank),
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );

    final senseId = 'sense-${_seq++}';
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: senseId,
            lemmaId: lemmaId,
            gloss: 'значение $senseId',
            dataSource: DataSource.openData,
            createdAt: 0,
            updatedAt: 0,
          ),
        );

    final reviewed = state == FsrsState.fresh
        ? null
        : dueAt.subtract(const Duration(days: 3));

    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: UnitKind.sense,
            senseId: Value(senseId),
            status: UnitStatus.active,
            fsrsState: Value(state),
            fsrsStability: Value(stability),
            fsrsDifficulty: Value(state == FsrsState.fresh ? 0 : 5),
            fsrsStep: Value(state == FsrsState.review ? null : 0),
            reps: Value(reviewed == null ? 0 : 1),
            lastReviewedAt: Value(reviewed?.millisecondsSinceEpoch),
            dueAt: Value(dueAt.millisecondsSinceEpoch),
            createdAt: 0,
            updatedAt: 0,
          ),
        );
    return id;
  }

  /// Forces a unit into `review` state with [lapses] behind it.
  ///
  /// A fixture, not a path the app has: driving a card to its sixth lapse
  /// through FSRS would take dozens of simulated days and would test the
  /// algorithm rather than the leech rule.
  Future<void> makeReviewState(String id, {int lapses = 0}) async {
    final unit = await read(id);
    await (db.update(db.learningUnits)..where((u) => u.id.equals(id))).write(
      LearningUnitsCompanion(
        fsrsState: const Value(FsrsState.review),
        fsrsStep: const Value(null),
        fsrsStability: Value(unit.fsrsStability == 0 ? 12 : unit.fsrsStability),
        fsrsDifficulty: Value(
          unit.fsrsDifficulty == 0 ? 5 : unit.fsrsDifficulty,
        ),
        reps: Value(unit.reps == 0 ? 1 : unit.reps),
        lapses: Value(lapses),
        lastReviewedAt: Value(
          unit.lastReviewedAt ?? DateTime(2026, 8, 10).millisecondsSinceEpoch,
        ),
      ),
    );
  }

  Future<LearningUnit> read(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();
}
