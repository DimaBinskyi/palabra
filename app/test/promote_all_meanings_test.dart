import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/data/triage_repository.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/promotion/promotion_service.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:uuid/uuid.dart';

/// «Учить все значения»: one gesture that makes EVERY usable meaning of a word
/// active — creating, promoting, resuming and reviving as needed, undoable as
/// one action.
///
/// Driven against the REAL bundle, like promotion_service_test: the fact that
/// `hablar` carries several senses is a fact about the shipped artifact.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late FixedClock clock;
  late CaptureRepository capture;
  late SettingsRepository settings;
  late PromotionService promotion;

  /// Local start of the review day the fixed clock sits in — day offset 0.
  final dayStart = DateTime(2026, 8, 14, 4).millisecondsSinceEpoch;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 14, 9));
    capture = CaptureRepository(db, clock: clock);
    settings = SettingsRepository(db, clock: clock);
    await settings.ensureRow();
    promotion = PromotionService(db, clock: clock, settings: settings);
  });

  tearDown(() => db.close());

  Future<CaptureResult> captureWord(String word) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    return capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses.first,
    );
  }

  Future<LearningUnit> unit(String id) =>
      (db.select(db.learningUnits)..where((u) => u.id.equals(id))).getSingle();

  Future<List<LearningUnit>> unitsIn(List<String> ids) =>
      (db.select(db.learningUnits)..where((u) => u.id.isIn(ids))).get();

  Future<List<Sense>> sensesOf(String lemmaId) =>
      (db.select(db.senses)
            ..where((s) => s.lemmaId.equals(lemmaId))
            ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)]))
          .get();

  Future<List<LearningUnit>> senseUnitsOf(String lemmaId) async {
    final senses = await sensesOf(lemmaId);
    final ids = [for (final s in senses) s.id];
    return (db.select(
      db.learningUnits,
    )..where((u) => u.senseId.isIn(ids))).get();
  }

  group('promoteAllMeanings', () {
    test(
      'creates an active unit for every usable sense of an inbox word',
      () async {
        final hablar = await captureWord('hablar');

        final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

        final senses = await sensesOf(hablar.lemmaId);
        final usable = [
          for (final s in senses)
            if (!GlossText.isEmpty(s.gloss)) s,
        ];
        // The whole point of the feature needs a multi-sense word.
        expect(
          usable.length,
          greaterThan(1),
          reason: 'hablar must have several usable senses in the bundle',
        );

        final units = await senseUnitsOf(hablar.lemmaId);
        expect(units, hasLength(usable.length));
        for (final u in units) {
          expect(u.status, UnitStatus.active);
          expect(u.deletedAt, isNull);
          expect(u.dueAt, isNotNull);
          // FSRS is initialised from the FIRST GRADE, never fabricated here.
          expect(u.fsrsState, FsrsState.fresh);
          expect(u.reps, 0);
          expect(u.fsrsStability, 0);
        }

        // ONE action: the captured inbox unit as a snapshot, the rest created.
        expect(action.before, hasLength(1));
        expect(action.before.single.id, hablar.learningUnitId);
        expect(action.before.single.status, UnitStatus.inbox);
        expect(action.createdUnitIds, hasLength(usable.length - 1));
        expect(action.firstDueAt, dayStart);
        // Every one of them is unstudied: the created siblings and the
        // captured inbox unit all take an introduction slot.
        expect(action.introducedCount, usable.length);
        // Promotion is not a review.
        expect(await db.select(db.reviewLogs).get(), isEmpty);
      },
    );

    test(
      'slot order follows caller order of lemmas, then orderIndex',
      () async {
        await settings.setDailyNewUnitLimit(1);
        final casa = await captureWord('casa');
        final hablar = await captureWord('hablar');

        await promotion.promoteAllMeanings([hablar.lemmaId, casa.lemmaId]);

        final senseById = {
          for (final s in await sensesOf(hablar.lemmaId)) s.id: s,
        };
        final hablarUnits = await senseUnitsOf(hablar.lemmaId)
          ..sort(
            (a, b) => senseById[a.senseId]!.orderIndex.compareTo(
              senseById[b.senseId]!.orderIndex,
            ),
          );
        // hablar was named first, so its sense 0 takes day offset 0 and each
        // following sense the next day (limit 1/day makes the order readable).
        expect(hablarUnits.first.dueAt, dayStart);
        expect(hablarUnits[1].dueAt, dayStart + kMsPerDay);

        final lastHablar = hablarUnits
            .map((u) => u.dueAt!)
            .reduce((a, b) => a > b ? a : b);
        for (final u in await senseUnitsOf(casa.lemmaId)) {
          expect(
            u.dueAt! > lastHablar,
            isTrue,
            reason: 'casa was named second, so all its slots come after',
          );
        }
      },
    );

    test('resumes suspended units and leaves active ones untouched', () async {
      final hablar = await captureWord('hablar');
      await promotion.promote([hablar.learningUnitId]);
      await promotion.suspend([hablar.learningUnitId]);

      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

      expect((await unit(hablar.learningUnitId)).status, UnitStatus.active);
      final suspended = action.before.where(
        (s) => s.id == hablar.learningUnitId,
      );
      expect(
        suspended.single.status,
        UnitStatus.suspended,
        reason: 'undo needs to put it back to suspended, not inbox',
      );

      // Everything is active now: a second run is a guarded no-op.
      final again = await promotion.promoteAllMeanings([hablar.lemmaId]);
      expect(again.isEmpty, isTrue);
    });

    test(
      'revives a dismissed sense unit in place; undo re-dismisses it',
      () async {
        final casa = await captureWord('casa');
        await promotion.dismiss([casa.learningUnitId]);

        final action = await promotion.promoteAllMeanings([casa.lemmaId]);

        final revived = await unit(casa.learningUnitId);
        expect(revived.deletedAt, isNull);
        expect(revived.status, UnitStatus.active);

        await promotion.undo(action);

        final back = await unit(casa.learningUnitId);
        expect(back.deletedAt, isNotNull);
        expect(
          back.status,
          UnitStatus.inbox,
          reason: 'dismiss leaves status alone; undo must restore verbatim',
        );
        // Units the action created are hard-deleted, not tombstoned.
        final units = await senseUnitsOf(casa.lemmaId);
        expect(units.map((u) => u.id), [casa.learningUnitId]);
      },
    );

    test('skips senses with no usable gloss', () async {
      final casa = await captureWord('casa');
      final now = clock.nowMs();
      final glosslessId = const Uuid().v4();
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: glosslessId,
              lemmaId: casa.lemmaId,
              gloss: '',
              orderIndex: const Value(99),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await promotion.promoteAllMeanings([casa.lemmaId]);

      final units = await senseUnitsOf(casa.lemmaId);
      expect(units.map((u) => u.senseId), isNot(contains(glosslessId)));
    });

    test('planAllMeanings reports exactly what the write then does', () async {
      final hablar = await captureWord('hablar');

      final planned = await promotion.planAllMeanings([hablar.lemmaId]);
      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

      expect(planned, greaterThan(1));
      expect(action.before.length + action.createdUnitIds.length, planned);
      expect(
        await promotion.planAllMeanings([hablar.lemmaId]),
        0,
        reason: 'everything is active now — the plan must say so',
      );
    });

    test('an empty selection is a no-op, not a crash', () async {
      expect((await promotion.promoteAllMeanings([])).isEmpty, isTrue);
      expect(await promotion.planAllMeanings([]), 0);
    });

    test('undo is a full round trip', () async {
      final hablar = await captureWord('hablar');
      final unitsBefore = (await db.select(db.learningUnits).get()).length;
      final inboxBefore = await unit(hablar.learningUnitId);

      final action = await promotion.promoteAllMeanings([hablar.lemmaId]);
      await promotion.undo(action);

      expect((await db.select(db.learningUnits).get()).length, unitsBefore);
      final restored = await unit(hablar.learningUnitId);
      expect(restored.status, UnitStatus.inbox);
      expect(restored.dueAt, isNull);
      // Verbatim, not re-stamped — an undone action leaves no trace.
      expect(restored.updatedAt, inboxBefore.updatedAt);
    });

    test(
      'a studied revived unit keeps its own schedule, off the slot count',
      () async {
        // hablar, not casa: this needs a revived STUDIED unit sitting next to
        // freshly-created ones in the same batch, and casa has only one sense
        // in the bundle — there is nothing left to introduce alongside it.
        final hablar = await captureWord('hablar');
        await promotion.promote([hablar.learningUnitId]);
        // Simulates a card FSRS has actually graded: `reps > 0` takes it out
        // of `_needsSlot`, and a `dueAt` far in the future is what a mature
        // card legitimately has.
        final farOut = clock.nowMs() + 90 * kMsPerDay;
        await (db.update(
          db.learningUnits,
        )..where((u) => u.id.equals(hablar.learningUnitId))).write(
          LearningUnitsCompanion(
            reps: const Value(9),
            fsrsState: const Value(FsrsState.review),
            dueAt: Value(farOut),
          ),
        );
        await promotion.dismiss([hablar.learningUnitId]);
        final usable = [
          for (final s in await sensesOf(hablar.lemmaId))
            if (!GlossText.isEmpty(s.gloss)) s,
        ];

        final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

        final revived = await unit(hablar.learningUnitId);
        expect(revived.status, UnitStatus.active);
        expect(
          revived.dueAt,
          farOut,
          reason: 'a studied card keeps its own schedule, not a fresh slot',
        );
        // The range the confirm sheet quotes is the INTRODUCTION pace, never
        // the far-out date a revived studied card keeps — with the default
        // limit of 10/day every other sense is a fresh introduction landing
        // on day 0.
        expect(action.firstDueAt, dayStart);
        expect(action.lastDueAt, dayStart);
        expect(action.createdUnitIds, hasLength(usable.length - 1));
        // The revived studied unit consumed no slot — only the created
        // siblings did.
        expect(action.introducedCount, action.createdUnitIds.length);
      },
    );

    test(
      'an all-resumed batch reports no introductions and no fake dates',
      () async {
        final hablar = await captureWord('hablar');
        await promotion.promoteAllMeanings([hablar.lemmaId]);
        final units = await senseUnitsOf(hablar.lemmaId);
        // Make every meaning a studied card, then park them all.
        await (db.update(
          db.learningUnits,
        )..where((u) => u.id.isIn([for (final u in units) u.id]))).write(
          const LearningUnitsCompanion(
            reps: Value(3),
            fsrsState: Value(FsrsState.review),
          ),
        );
        await promotion.suspend([for (final u in units) u.id]);

        final action = await promotion.promoteAllMeanings([hablar.lemmaId]);

        // Nothing fresh: no slots reserved, and the dates fall back to "now"
        // rather than to any resumed card's own schedule.
        expect(action.introducedCount, 0);
        expect(action.createdUnitIds, isEmpty);
        expect(action.before, hasLength(units.length));
        expect(action.firstDueAt, clock.nowMs());
        expect(action.lastDueAt, clock.nowMs());
      },
    );
  });

  group('lemmaIdsForUnits', () {
    test('maps unit ids to distinct lemma ids in the given order', () async {
      final casa = await captureWord('casa');
      final hablar = await captureWord('hablar');
      final triage = TriageRepository(db);

      final ids = await triage.lemmaIdsForUnits([
        hablar.learningUnitId,
        casa.learningUnitId,
        hablar.learningUnitId, // duplicate must collapse
        'no-such-unit', // and garbage must be skipped
      ]);

      expect(ids, [hablar.lemmaId, casa.lemmaId]);
      expect(await triage.lemmaIdsForUnits([]), isEmpty);
    });

    test('collapses two units of the same lemma to one id', () async {
      final enrichment = (await provider.lookup(
        'hablar',
        lang: 'es',
        glossLang: 'ru',
      ))!;
      final first = await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses[0],
      );
      final second = await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses[1],
      );
      final triage = TriageRepository(db);

      expect(
        await triage.lemmaIdsForUnits([
          first.learningUnitId,
          second.learningUnitId,
        ]),
        [first.lemmaId],
      );
    });
  });

  group('collectionLemmaIds', () {
    test(
      'returns collection lemmas in display order; inbox words excluded',
      () async {
        final vocabulary = VocabularyRepository(db, clock: clock);
        final casa = await captureWord('casa'); // stays inbox — must NOT appear
        final hablar = await captureWord('hablar');
        await promotion.promote([hablar.learningUnitId]);
        final mesa = await captureWord('mesa');
        await promotion.promote([mesa.learningUnitId]);
        await promotion.suspend([
          mesa.learningUnitId,
        ]); // suspended IS collection

        final ids = await vocabulary.collectionLemmaIds();

        expect(ids.toSet(), {hablar.lemmaId, mesa.lemmaId});
        expect(ids, isNot(contains(casa.lemmaId)));
        // «Выбрать всё» must select what the list SHOWS, in the order it shows.
        // Alphabetical, not `recent`: the FixedClock stamps both captures with
        // one instant, so the recent sort ties and its order is not a fact this
        // test may rely on.
        final sorted = await vocabulary.collectionLemmaIds(
          sort: VocabularySort.alphabetical,
        );
        final entries = await vocabulary.browse(
          sort: VocabularySort.alphabetical,
        );
        expect(sorted, [for (final e in entries) e.lemmaId]);
      },
    );

    test('respects filter and search the way the visible list does', () async {
      final vocabulary = VocabularyRepository(db, clock: clock);
      final hablar = await captureWord('hablar'); // a verb
      await promotion.promote([hablar.learningUnitId]);
      final mesa = await captureWord('mesa'); // not a verb
      await promotion.promote([mesa.learningUnitId]);

      final verbs = await vocabulary.collectionLemmaIds(
        filter: VocabularyFilter.verbs,
      );
      expect(verbs, [hablar.lemmaId]);

      final byWord = await vocabulary.collectionLemmaIds(search: 'habl');
      expect(byWord, [hablar.lemmaId]);

      expect(
        await vocabulary.collectionLemmaIds(search: '%%%'),
        isEmpty,
        reason: 'the visible list shows nothing for a stripped-empty query',
      );
      expect(
        (await vocabulary.collectionLemmaIds(search: '   ')).toSet(),
        {hablar.lemmaId, mesa.lemmaId},
        reason:
            'the screen trims and browses on a blank query — the user '
            'is looking at the whole collection',
      );
      expect(
        await vocabulary.collectionLemmaIds(
          filter: VocabularyFilter.verbs,
          search: 'habl',
        ),
        [hablar.lemmaId],
      );
      expect(
        await vocabulary.collectionLemmaIds(
          filter: VocabularyFilter.verbs,
          search: 'mes',
        ),
        isEmpty,
        reason: 'mesa matches the search but is not a verb',
      );
    });
  });

  group('the isolate runner', () {
    test('undoes through the same service after running off-thread', () async {
      // Mirrors promotion_service_test's isolate group: `computeWithDatabase`
      // works against `AppDatabase.memory()` the same way here, and the only
      // thing the threshold changes is where the transaction runs.
      final viaIsolate = PromotionService(
        db,
        clock: clock,
        settings: settings,
        isolateThreshold: 1,
      );
      final hablar = await captureWord('hablar');
      final usable = [
        for (final s in await sensesOf(hablar.lemmaId))
          if (!GlossText.isEmpty(s.gloss)) s,
      ];

      final action = await viaIsolate.promoteAllMeanings([hablar.lemmaId]);

      final units = await senseUnitsOf(hablar.lemmaId);
      expect(units, hasLength(usable.length));
      for (final u in units) {
        expect(u.status, UnitStatus.active);
      }

      await viaIsolate.undo(action);

      expect(await unitsIn(action.createdUnitIds), isEmpty);
      expect((await unit(hablar.learningUnitId)).status, UnitStatus.inbox);
    });
  });
}
