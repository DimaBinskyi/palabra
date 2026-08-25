import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/level_import_service.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/promotion/introduction_scheduler.dart';
import 'package:palabra/src/domain/promotion/promotion_service.dart';
import 'package:palabra/src/domain/text/gloss_text.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:uuid/uuid.dart';

/// Enabling a level fills the Инбокс — the WHOLE level, nothing scheduled.
///
/// Driven against the real bundle: the level counts, the gloss-less rows and
/// the dedupe keys are facts about the shipped artifact.
void main() {
  late BundledDictionary dictionary;
  late AppDatabase db;
  late FixedClock clock;
  late SettingsRepository settings;
  late LevelImportService import;
  late LocalDictionaryProvider provider;
  late CaptureRepository capture;
  late PromotionService promotion;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime(2026, 8, 25, 9));
    settings = SettingsRepository(db, clock: clock);
    await settings.ensureRow();
    import = LevelImportService(db, dictionary, clock: clock);
    capture = CaptureRepository(db, clock: clock);
    promotion = PromotionService(db, clock: clock, settings: settings);
  });

  tearDown(() => db.close());

  Future<List<LearningUnit>> allUnits() => db.select(db.learningUnits).get();

  Future<List<LearningUnit>> catalogInboxUnits(String level) async {
    final u = db.learningUnits;
    final src = db.sources;
    final rows =
        await (db.select(u).join([
              innerJoin(src, src.learningUnitId.equalsExp(u.id)),
            ])..where(
              src.kind.equalsValue(SourceKind.catalogLevel) &
                  src.note.equals(level),
            ))
            .get();
    return [for (final row in rows) row.readTable(u)];
  }

  group('importLevel', () {
    test('puts the whole level in the Инбокс and schedules nothing', () async {
      final result = await import.importLevel('A1');

      expect(
        result.unitsCreated,
        greaterThan(400),
        reason: 'A1 carries ~522 lemmas, minus gloss-less and unusable',
      );
      final units = await allUnits();
      expect(units, hasLength(result.unitsCreated));
      for (final unit in units) {
        expect(unit.status, UnitStatus.inbox);
        expect(
          unit.dueAt,
          isNull,
          reason: 'null dueAt is what keeps the Инбокс out of every queue',
        );
        expect(unit.fsrsState, FsrsState.fresh);
        expect(unit.reps, 0);
      }
      expect(
        await IntroductionScheduler(db, clock: clock).queuedCount(),
        0,
        reason: 'nothing enters SRS without a decision — no exceptions left',
      );
      // Provenance: one catalogLevel source per unit, note = the level code.
      expect(await catalogInboxUnits('A1'), hasLength(result.unitsCreated));
    });

    test('never creates a unit on a gloss-less sense', () async {
      await import.importLevel('A1');
      final rows = await (db.select(db.learningUnits).join([
        innerJoin(db.senses, db.senses.id.equalsExp(db.learningUnits.senseId)),
      ])).get();
      for (final row in rows) {
        expect(GlossText.isEmpty(row.readTable(db.senses).gloss), isFalse);
      }
    });

    test('is idempotent: a second import adds nothing', () async {
      final first = await import.importLevel('A1');
      final second = await import.importLevel('A1');

      expect(second.unitsCreated, 0);
      expect(second.lemmasCopied, 0);
      expect(
        second.alreadyPresent,
        first.unitsCreated,
        reason: 'every usable word is now local and owned',
      );
      expect(await allUnits(), hasLength(first.unitsCreated));
    });

    test('skips words dismissed with «я это уже знаю»', () async {
      final vocabulary = VocabularyRepository(db, clock: clock);
      // Dismiss the most frequent A1 word before importing.
      final top = dictionary
          .levelLemmas(cursorByLevel: const {'A1': 0}, limit: 1)
          .first;
      await vocabulary.dismiss(
        language: top['language'] as String,
        text: top['text'] as String,
        partOfSpeech: top['part_of_speech'] as String? ?? 'unknown',
      );

      final result = await import.importLevel('A1');

      expect(result.dismissed, 1);
      final words = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals(top['text'] as String))).get();
      expect(words, isEmpty, reason: 'a dismissed word is not even copied');
    });

    test('a word the user already has counts as present, once', () async {
      final enrichment = (await provider.lookup(
        'casa',
        lang: 'es',
        glossLang: 'ru',
      ))!;
      await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses.first,
      );

      final result = await import.importLevel('A1');

      expect(result.alreadyPresent, greaterThanOrEqualTo(1));
      final casa = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals('casa'))).get();
      expect(casa, hasLength(1), reason: 'no duplicate lemma row');
    });

    test('reports determinate progress ending at the level total', () async {
      final ticks = <(int, int)>[];
      await import.importLevel(
        'A1',
        onProgress: (done, total) => ticks.add((done, total)),
      );
      expect(ticks, isNotEmpty);
      expect(
        ticks.last.$1,
        ticks.last.$2,
        reason: 'the last tick closes the bar',
      );
      expect(ticks.last.$2, dictionary.levelCounts['A1']);
      // The bar the screens draw must never stall or jump backwards.
      var previousDone = -1;
      for (final tick in ticks) {
        expect(
          tick.$1,
          greaterThanOrEqualTo(previousDone),
          reason: 'done must never decrease between ticks',
        );
        expect(
          tick.$1,
          lessThanOrEqualTo(tick.$2),
          reason: 'done must never exceed total on the same tick',
        );
        previousDone = tick.$1;
      }
    });

    test(
      'the largest level imports whole, minus its one unusable lemma',
      () async {
        final result = await import.importLevel('B1');
        expect(
          result.unitsCreated,
          dictionary.levelCounts['B1']! - 1,
          reason:
              'B1 carries the bundle\'s only lemma with no usable sense; '
              'the day this fails, either the bundle grew a second one or '
              'the import started dropping rows',
        );
        expect(await IntroductionScheduler(db, clock: clock).queuedCount(), 0);
      },
    );

    test('revives onto the first USABLE sense, not the first sense', () async {
      // The gloss-check in the revive path is dead code against every real
      // bundle lemma today — no lemma's first sense is gloss-less — so this
      // pins the rule with a lemma the revive path finds already local but
      // owning no unit row at all: the shape `removeLevel` leaves behind.
      final top = dictionary
          .levelLemmas(cursorByLevel: const {'A1': 0}, limit: 1)
          .first;
      const uuid = Uuid();
      final lemmaId = uuid.v4();
      final now = clock.nowMs();
      await db
          .into(db.lemmas)
          .insert(
            LemmasCompanion.insert(
              id: lemmaId,
              word: top['text'] as String,
              language: top['language'] as String,
              partOfSpeech: top['part_of_speech'] as String? ?? 'unknown',
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );
      final glosslessId = uuid.v4();
      final usableId = uuid.v4();
      final laterUsableId = uuid.v4();
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: glosslessId,
              lemmaId: lemmaId,
              gloss: '[[]]',
              orderIndex: const Value(0),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: usableId,
              lemmaId: lemmaId,
              gloss: 'дом',
              orderIndex: const Value(1),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );
      // A SECOND usable sense, later in order. With only one usable sense
      // (above) "usable" and "lowest orderIndex" cannot be told apart; this
      // one pins that the revive path takes the LOWEST usable orderIndex,
      // not merely the first usable one it happens to see.
      await db
          .into(db.senses)
          .insert(
            SensesCompanion.insert(
              id: laterUsableId,
              lemmaId: lemmaId,
              gloss: 'жилище',
              orderIndex: const Value(2),
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await import.importLevel('A1');

      final onUsable = await (db.select(
        db.learningUnits,
      )..where((u) => u.senseId.equals(usableId))).get();
      expect(onUsable, hasLength(1));
      final onGlossless = await (db.select(
        db.learningUnits,
      )..where((u) => u.senseId.equals(glosslessId))).get();
      expect(onGlossless, isEmpty);
      final onLaterUsable = await (db.select(
        db.learningUnits,
      )..where((u) => u.senseId.equals(laterUsableId))).get();
      expect(
        onLaterUsable,
        isEmpty,
        reason:
            'orderIndex 1 is usable and lower than orderIndex 2 — it '
            'wins even though both are usable',
      );
    });
  });

  group('removeLevel', () {
    test('takes back exactly the untriaged catalog words', () async {
      final imported = await import.importLevel('A1');

      final removed = await import.removeLevel('A1');

      expect(removed, imported.unitsCreated);
      expect(
        await allUnits(),
        isEmpty,
        reason: 'never-seen inbox rows are hard-deleted, not tombstoned',
      );
      final lemmas = await db.select(db.lemmas).get();
      expect(
        lemmas,
        isNotEmpty,
        reason:
            'reference rows stay — removal is about the decision, '
            'not the dictionary',
      );
    });

    test('never touches promoted, dismissed or hand-captured words', () async {
      final imported = await import.importLevel('A1');
      final units = await allUnits();
      // One promoted (a commitment), one dismissed (a refusal) — both are
      // triage decisions removeLevel must respect.
      await promotion.promote([units[0].id]);
      await promotion.dismiss([units[1].id]);
      // And one word of the user's own, sitting in the same Инбокс.
      final enrichment = (await provider.lookup(
        'llama',
        lang: 'es',
        glossLang: 'ru',
      ))!;
      final own = await capture.captureSense(
        enrichment: enrichment,
        sense: enrichment.senses.first,
      );

      final removed = await import.removeLevel('A1');

      expect(removed, imported.unitsCreated - 2);
      final promoted = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals(units[0].id))).getSingle();
      expect(promoted.status, UnitStatus.active);
      final dismissed = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals(units[1].id))).getSingle();
      expect(
        dismissed.deletedAt,
        isNotNull,
        reason: '«Убрано» is a decision; it survives the toggle',
      );
      final captured = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals(own.learningUnitId))).getSingle();
      expect(
        captured.status,
        UnitStatus.inbox,
        reason: 'no catalogLevel source — not this toggle\'s to remove',
      );
    });

    test(
      'a capture that dedupes onto a still-untriaged catalog unit is '
      'removed with it — the documented loss',
      () async {
        await import.importLevel('A1');

        // `casa` is an A1 word, already sitting untriaged in the Инбокс from
        // the import above. Capturing it again is the normal outcome of
        // meeting a word a second time before triaging it once.
        final enrichment = (await provider.lookup(
          'casa',
          lang: 'es',
          glossLang: 'ru',
        ))!;
        final own = await capture.captureSense(
          enrichment: enrichment,
          sense: enrichment.senses.first,
        );

        expect(
          own.wasAlreadyCaptured,
          isTrue,
          reason:
              'casa is an A1 word: capture must dedupe onto the import\'s '
              'unit, not fork a second one',
        );

        await import.removeLevel('A1');

        final survivor = await (db.select(
          db.learningUnits,
        )..where((u) => u.id.equals(own.learningUnitId))).getSingleOrNull();
        expect(
          survivor,
          isNull,
          reason:
              'the dedupe only added a Source — the unit itself stayed '
              '`inbox` and still carried the catalogLevel source removeLevel '
              'selects on, so it goes with the rest. Promoting the word, not '
              'meeting it again, is what would have protected it.',
        );
      },
    );

    test(
      're-enabling brings the removed words back, without re-copying',
      () async {
        final first = await import.importLevel('A1');
        await import.removeLevel('A1');
        final lemmasBefore = (await db.select(db.lemmas).get()).length;

        final second = await import.importLevel('A1');

        expect(
          second.unitsCreated,
          first.unitsCreated,
          reason: 'the revive path recreates the unit, not the lemma',
        );
        expect(second.lemmasCopied, 0);
        expect((await db.select(db.lemmas).get()).length, lemmasBefore);
        for (final unit in await allUnits()) {
          expect(unit.status, UnitStatus.inbox);
          expect(unit.dueAt, isNull);
        }
      },
    );

    test('a dismissed unit stays убрано across remove and re-import', () async {
      await import.importLevel('A1');
      final units = await allUnits();
      await promotion.dismiss([units.first.id]);
      await import.removeLevel('A1');

      await import.importLevel('A1');

      final still = await (db.select(
        db.learningUnits,
      )..where((u) => u.id.equals(units.first.id))).getSingle();
      expect(still.deletedAt, isNotNull);
      // And no SECOND unit appeared on that word's senses.
      final s = db.senses;
      final u = db.learningUnits;
      final sense = await (db.select(
        s,
      )..where((row) => row.id.equals(still.senseId!))).getSingle();
      final siblings = await (db.select(u).join([
        innerJoin(s, s.id.equalsExp(u.senseId)),
      ])..where(s.lemmaId.equals(sense.lemmaId))).get();
      expect(siblings, hasLength(1));
    });
  });
}
