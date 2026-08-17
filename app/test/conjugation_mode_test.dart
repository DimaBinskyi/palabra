import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/review_queue.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/conjugation/conjugation_paradigm.dart';
import 'package:palabra/src/domain/srs/palabra_scheduler.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// The standalone conjugation mode: what it draws, what it refuses to draw, and
/// the one thing it is allowed to write.
///
/// The properties here are the ones that make the mode safe to exist at all. A
/// verb owns 123 forms; if any of these slips, the mode either floods the deck
/// with cards nobody asked for or quietly starves the ordinary session's pace.
void main() {
  late AppDatabase db;
  late CaptureRepository capture;
  late SettingsRepository settings;
  late ReviewQueue queue;
  late FixedClock clock;

  /// 2026-08-17, 09:00 — mid-morning, well clear of the 04:00 day cutoff.
  final start = DateTime.utc(2026, 8, 17, 9);

  setUp(() async {
    clock = FixedClock(start);
    db = AppDatabase.memory();
    capture = CaptureRepository(db, clock: clock);
    settings = SettingsRepository(db, clock: clock);
    await settings.ensureRow();
    queue = ReviewQueue(
      db,
      scheduler: PalabraScheduler(clock: clock, dayCutoffHour: 4),
    );
  });

  tearDown(() => db.close());

  var seq = 0;

  /// A verb with its full paradigm as reference rows, and no cards.
  ///
  /// [promoted] is the switch the mode's first rule turns on: only verbs whose
  /// MEANING is in the deck may be drilled.
  Future<String> verb(
    String infinitive, {
    bool promoted = true,
    int? rank,
    List<({String tense, String mood, int person, String number, bool irregular})>?
    forms,
  }) async {
    final lemmaId = 'lemma-${seq++}';
    await db.into(db.lemmas).insert(
      LemmasCompanion.insert(
        id: lemmaId,
        word: infinitive,
        wordFolded: Value(infinitive),
        language: 'es',
        partOfSpeech: 'verb',
        frequencyRank: Value(rank),
        dataSource: DataSource.openData,
        createdAt: 0,
        updatedAt: 0,
      ),
    );

    final senseId = 'sense-${seq++}';
    await db.into(db.senses).insert(
      SensesCompanion.insert(
        id: senseId,
        lemmaId: lemmaId,
        gloss: 'значение $infinitive',
        glossFolded: const Value('значение'),
        dataSource: DataSource.openData,
        createdAt: 0,
        updatedAt: 0,
      ),
    );
    await db.into(db.learningUnits).insert(
      LearningUnitsCompanion.insert(
        id: 'unit-${seq++}',
        kind: UnitKind.sense,
        senseId: Value(senseId),
        status: promoted ? UnitStatus.active : UnitStatus.inbox,
        // Due now, so the ordinary queue has something to serve — which is what
        // «a conjugation unit never reaches the ordinary queue» contrasts against.
        dueAt: Value(promoted ? start.millisecondsSinceEpoch : null),
        createdAt: 0,
        updatedAt: 0,
      ),
    );

    // Six presente forms plus one of each awkward shape, unless overridden: a
    // preterite (a second tense), an imperative (third person means `usted`) and
    // an impersonal form (person 0, which must never be asked).
    final rows =
        forms ??
        [
          for (var person = 1; person <= 3; person++)
            (
              tense: 'presente',
              mood: 'indicative',
              person: person,
              number: 'sg',
              irregular: person != 3,
            ),
          for (var person = 1; person <= 3; person++)
            (
              tense: 'presente',
              mood: 'indicative',
              person: person,
              number: 'pl',
              irregular: false,
            ),
          (
            tense: 'preterito_indefinido',
            mood: 'indicative',
            person: 1,
            number: 'sg',
            irregular: true,
          ),
          (
            tense: 'afirmativo',
            mood: 'imperative',
            person: 3,
            number: 'sg',
            irregular: false,
          ),
          (
            tense: 'gerundio',
            mood: 'impersonal',
            person: 0,
            number: '',
            irregular: false,
          ),
        ];

    for (final row in rows) {
      await db.into(db.conjugationForms).insert(
        ConjugationFormsCompanion.insert(
          id: 'form-${seq++}',
          lemmaId: lemmaId,
          form: '$infinitive-${row.tense}-${row.person}${row.number}',
          tense: row.tense,
          mood: row.mood,
          person: row.person,
          number: row.number,
          isIrregular: Value(row.irregular),
          createdAt: 0,
          updatedAt: 0,
        ),
      );
    }
    return lemmaId;
  }

  Future<List<ConjugationForm>> formsOf(List<ConjugationSlot> slots) async {
    final ids = [for (final slot in slots) slot.formId];
    return (db.select(db.conjugationForms)..where((f) => f.id.isIn(ids))).get();
  }

  const presenteOnly = ConjugationDrillFilter(
    tenses: {ConjugationTense.presenteIndicativo},
  );

  group('what the mode draws', () {
    test('only the tenses the user ticked', () async {
      await verb('hablar');

      final slots = await queue.conjugationSlots(presenteOnly);
      final forms = await formsOf(slots);

      expect(forms, hasLength(6));
      expect(
        forms.every((f) => f.mood == 'indicative' && f.tense == 'presente'),
        isTrue,
        reason: 'the preterite and the imperative were not selected',
      );
    });

    test('the two moods sharing a tense name do not leak into each other',
        () async {
      await verb(
        'hablar',
        forms: [
          (
            tense: 'presente',
            mood: 'indicative',
            person: 1,
            number: 'sg',
            irregular: false,
          ),
          (
            tense: 'presente',
            mood: 'subjunctive',
            person: 1,
            number: 'sg',
            irregular: false,
          ),
        ],
      );

      final slots = await queue.conjugationSlots(presenteOnly);
      final forms = await formsOf(slots);

      // `presente` names a tense in both moods. A predicate built as
      // `mood IN (...) AND tense IN (...)` would have returned both.
      expect(forms, hasLength(1));
      expect(forms.single.mood, 'indicative');
    });

    test('never an impersonal form', () async {
      await verb('hablar');

      final slots = await queue.conjugationSlots(
        ConjugationDrillFilter(tenses: ConjugationTense.values.toSet()),
      );
      final forms = await formsOf(slots);

      expect(forms, isNotEmpty);
      expect(
        forms.every((f) => f.person > 0),
        isTrue,
        reason: '«hablar — ?, gerundio» is not a question',
      );
    });

    test('only verbs whose meaning is already in the deck', () async {
      await verb('hablar');
      await verb('abandonar', promoted: false);

      final slots = await queue.conjugationSlots(presenteOnly);
      final forms = await formsOf(slots);

      expect(forms, isNotEmpty);
      expect(
        forms.map((f) => f.form).every((f) => f.startsWith('hablar')),
        isTrue,
        reason: 'a verb still in the Инбокс is a decision the user has not made',
      );
    });

    test('irregularOnly drops the regular forms of an irregular verb', () async {
      await verb('tener');

      final all = await queue.conjugationSlots(presenteOnly);
      final irregular = await queue.conjugationSlots(
        presenteOnly.copyWith(irregularOnly: true),
      );

      expect(await formsOf(all), hasLength(6));
      // The fixture marks 1sg and 2sg irregular — `tengo`, `tienes` — and leaves
      // `tenemos` alone, which is the split a per-form flag makes possible.
      final forms = await formsOf(irregular);
      expect(forms, hasLength(2));
      expect(forms.every((f) => f.isIrregular), isTrue);
    });

    test('an empty selection draws nothing rather than everything', () async {
      await verb('hablar');
      expect(
        await queue.conjugationSlots(const ConjugationDrillFilter(tenses: {})),
        isEmpty,
      );
    });

    test('a suspended form stays out of the drill', () async {
      final lemmaId = await verb('hablar');
      final form = await (db.select(
        db.conjugationForms,
      )..where((f) => f.tense.equals('presente'))).get();
      final unitId = await capture.ensureUnitForForm(form.first.id);
      await (db.update(db.learningUnits)..where((u) => u.id.equals(unitId)))
          .write(const LearningUnitsCompanion(
        status: Value(UnitStatus.suspended),
      ));

      final slots = await queue.conjugationSlots(presenteOnly);

      expect(slots, hasLength(5), reason: 'the suspended form is not offered');
      expect(
        slots.map((s) => s.formId),
        isNot(contains(form.first.id)),
      );
      expect(slots.every((s) => s.lemmaId == lemmaId), isTrue);
    });
  });

  group('ordering', () {
    test('never-drilled forms come in teaching order', () async {
      await verb('zzz', rank: 900);
      await verb('aaa', rank: 1);

      final slots = await queue.conjugationSlots(presenteOnly);
      final forms = await formsOf(slots);
      final byId = {for (final form in forms) form.id: form};

      // The most frequent verb first. Which verb a learner meets first is a
      // product decision, and rank is the only signal the app has.
      expect(byId[slots.first.formId]!.form, startsWith('aaa'));
    });

    test('due cards come before never-drilled forms', () async {
      final lemmaId = await verb('hablar');
      final form = await (db.select(
        db.conjugationForms,
      )..where((f) => f.tense.equals('presente'))).get();
      // Practised once and now overdue.
      final unitId = await capture.ensureUnitForForm(
        form.first.id,
        dueAt: start.millisecondsSinceEpoch - 5 * kMsPerDay,
      );
      await (db.update(db.learningUnits)..where((u) => u.id.equals(unitId)))
          .write(
        LearningUnitsCompanion(
          fsrsState: const Value(FsrsState.review),
          reps: const Value(1),
          fsrsStability: const Value(2),
          fsrsDifficulty: const Value(5),
          lastReviewedAt: Value(start.millisecondsSinceEpoch - 6 * kMsPerDay),
        ),
      );

      final slots = await queue.conjugationSlots(presenteOnly);

      expect(slots.first.formId, form.first.id);
      expect(slots.first.isFresh, isFalse);
      expect(slots.skip(1).every((s) => s.isFresh), isTrue);
      expect(slots.every((s) => s.lemmaId == lemmaId), isTrue);
    });

    test('forms of one verb are spaced apart when others are available',
        () async {
      for (var i = 0; i < 6; i++) {
        await verb('v$i', rank: i);
      }

      final slots = await queue.conjugationSlots(presenteOnly, limit: 12);

      // The rule the ordinary queue applies, for a sharper reason: six forms of
      // one verb back to back are answerable by pattern, and «выборочно, а не
      // весь глагол сразу» is what the mode was asked for.
      for (var i = 1; i < slots.length; i++) {
        expect(
          slots[i].lemmaId,
          isNot(slots[i - 1].lemmaId),
          reason: 'two forms of one verb landed next to each other at $i',
        );
      }
    });

    test('the session is capped', () async {
      for (var i = 0; i < 10; i++) {
        await verb('v$i', rank: i);
      }
      expect(
        await queue.conjugationSlots(presenteOnly),
        hasLength(ReviewQueue.conjugationSessionSize),
      );
    });
  });

  group('lazy unit creation', () {
    test('drawing a slot does not create anything on its own', () async {
      await verb('hablar');

      await queue.conjugationSlots(presenteOnly);

      // Reading the queue is a read. The units appear when the SESSION is
      // assembled, one per form it is about to ask.
      expect(
        await (db.select(
          db.learningUnits,
        )..where(isConjugationUnit)).get(),
        isEmpty,
      );
    });

    test('practising one form enrols one form', () async {
      final lemmaId = await verb('hablar');
      final slots = await queue.conjugationSlots(presenteOnly);

      await capture.ensureUnitForForm(slots.first.formId);

      final units = await (db.select(
        db.learningUnits,
      )..where(isConjugationUnit)).get();
      // ONE, out of the eleven forms this verb owns in the fixture and the 123 it
      // would own from the real bundle.
      expect(units, hasLength(1));
      expect(units.single.conjugationFormId, slots.first.formId);
      expect(units.single.status, UnitStatus.active);

      final forms = await (db.select(
        db.conjugationForms,
      )..where((f) => f.lemmaId.equals(lemmaId))).get();
      expect(forms.length, greaterThan(units.length));
    });

    test('a second draw returns the unit rather than making another', () async {
      await verb('hablar');
      final slots = await queue.conjugationSlots(presenteOnly);

      final first = await capture.ensureUnitForForm(slots.first.formId);
      final again = await capture.ensureUnitForForm(slots.first.formId);

      expect(again, first);
      expect(
        await (db.select(db.learningUnits)..where(isConjugationUnit)).get(),
        hasLength(1),
      );
    });
  });

  group('the mode does not spend the ordinary session pace', () {
    test('a conjugation answer is not an introduction', () async {
      final lemmaId = await verb('hablar');
      final form = await (db.select(
        db.conjugationForms,
      )..where((f) => f.lemmaId.equals(lemmaId))).get();
      final unitId = await capture.ensureUnitForForm(form.first.id);

      // A scheduled review — `new_stability` non-null is what makes it one.
      await db.into(db.reviewLogs).insert(
        ReviewLogsCompanion.insert(
          id: 'log-1',
          learningUnitId: unitId,
          reviewedAt: start.millisecondsSinceEpoch,
          grade: ReviewGrade.good,
          isCorrect: true,
          exerciseType: ExerciseType.conjugationDrill,
          newStability: const Value(1.5),
          createdAt: 0,
          updatedAt: 0,
        ),
      );

      // THE property. Counting this would mean a ten-minute drill on the
      // subjunctive silently cancelled tomorrow's new words.
      expect(await queue.introducedToday(), 0);
      expect(await queue.freshBudgetToday(dailyNewUnitLimit: 10), 10);
    });

    test('a meaning answer still is one', () async {
      await verb('hablar');
      final senseUnit = await (db.select(
        db.learningUnits,
      )..where(isMeaningUnit)).get();

      await db.into(db.reviewLogs).insert(
        ReviewLogsCompanion.insert(
          id: 'log-2',
          learningUnitId: senseUnit.single.id,
          reviewedAt: start.millisecondsSinceEpoch,
          grade: ReviewGrade.good,
          isCorrect: true,
          exerciseType: ExerciseType.mcRecognition,
          newStability: const Value(1.5),
          createdAt: 0,
          updatedAt: 0,
        ),
      );

      expect(await queue.introducedToday(), 1);
    });

    test('a conjugation unit never reaches the ordinary queue', () async {
      final lemmaId = await verb('hablar');
      final form = await (db.select(
        db.conjugationForms,
      )..where((f) => f.lemmaId.equals(lemmaId))).get();
      // Enrolled and due right now.
      await capture.ensureUnitForForm(
        form.first.id,
        dueAt: start.millisecondsSinceEpoch,
      );

      final entries = await queue.build();

      expect(entries, isNotEmpty, reason: 'the sense unit is still served');
      final served = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.isIn([for (final e in entries) e.unitId]))).get();
      expect(
        served.every((u) => u.conjugationFormId == null),
        isTrue,
        reason: 'a due conjugation unit leaked into the ordinary session',
      );
    });
  });

  group('the stored selection', () {
    test('round-trips through settings', () async {
      const filter = ConjugationDrillFilter(
        tenses: {
          ConjugationTense.preteritoIndefinido,
          ConjugationTense.presenteSubjuntivo,
        },
        irregularOnly: true,
      );

      await settings.setConjugationFilter(filter);

      expect(
        SettingsRepository.conjugationFilterOf(await settings.read()),
        filter,
      );
    });

    test('an untouched setting reads as the core tenses', () async {
      final stored = SettingsRepository.conjugationFilterOf(
        await settings.read(),
      );

      // Empty means «never chosen» and resolves at READ time, so a later release
      // changing which tenses count as core reaches everyone who never opened
      // the picker.
      expect(stored.tenses, ConjugationDrillFilter.defaults().tenses);
      expect(stored.tenses, contains(ConjugationTense.presenteIndicativo));
      expect(stored.irregularOnly, isFalse);
    });

    test('a name this build does not know is dropped, not fatal', () async {
      await (db.update(db.appSettings)
            ..where((s) => s.id.equals(SettingsRepository.rowId)))
          .write(
        const AppSettingsCompanion(
          conjugationTenses: Value('presenteIndicativo,tenseFromTheFuture'),
        ),
      );

      final stored = SettingsRepository.conjugationFilterOf(
        await settings.read(),
      );
      expect(stored.tenses, {ConjugationTense.presenteIndicativo});
    });
  });
}
