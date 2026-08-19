import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/seed/seed_importer.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/level/cefr_level.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// Drives the seed import against the REAL shipped bundle and an in-memory
/// user database.
///
/// The pure `SeedImporter.import(db, ...)` is what these tests call, which is
/// the entire reason it exists: `SeedImportRunner` goes through
/// `computeWithDatabase`, and drift cannot serialise an in-memory database, so
/// the only way to test the isolate wrapper would be an on-device integration
/// test. The wrapper is deliberately thin enough that the logic worth testing is
/// all on this side of the split.
///
/// Every count here is measured against the shipped artifact rather than
/// estimated. A rebuilt bundle that changes them is supposed to fail this file —
/// that is how the numbers in the onboarding copy stay true.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late FixedClock clock;
  late SeedImporter importer;

  /// Ranks 1–500 hold 500 lemmas. In bundle v2, 4 of them (pareja, estilo,
  /// tenis, soltero) shipped with no usable gloss at all and were never
  /// importable; `ai_fill_v3.tsv` filled all four, so v3 imports the whole
  /// slice.
  const kFirstSliceLemmas = 500;
  const kFirstSliceSenses = 1182;
  // Up from 196: `ai_examples.py` backfills a generated example onto every
  // sense that shipped without one, not just the four newly-usable lemmas'.
  const kFirstSliceExamples = 568;
  // 116, up from 115: the full-paradigm generator conjugates two infinitives the
  // presente-only one skipped, and one of them ranks inside the first 500.
  const kFirstSliceVerbs = 116;
  // NOT `kFirstSliceVerbs * 123`. The paradigm size is per verb, not uniform —
  // a weather verb carries 8 slots (third person singular plus the non-finite
  // forms) where a regular verb carries 123 — so the total is a fact about the
  // bundle rather than a multiplication.
  const kFirstSliceForms = 14168;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    importer = SeedImporter(dictionary, clock: clock);
  });

  tearDown(() => db.close());

  Future<SeedImportResult> import(
    int fromRankExclusive,
    int toRankInclusive, {
    SeedImportProgress? onProgress,
  }) => importer.import(
    db,
    fromRankExclusive: fromRankExclusive,
    toRankInclusive: toRankInclusive,
    onProgress: onProgress,
  );

  Future<AppSetting> settings() => SettingsRepository(db, clock: clock).read();

  group('the first 500 ranks', () {
    test('land in the Inbox as one unit per word', () async {
      final result = await import(0, 500);

      expect(result.lemmasImported, kFirstSliceLemmas);
      expect(result.unitsCreated, kFirstSliceLemmas);
      expect(result.alreadyPresent, 0);
      expect(await db.select(db.lemmas).get(), hasLength(kFirstSliceLemmas));

      final units = await db.select(db.learningUnits).get();
      expect(units, hasLength(kFirstSliceLemmas));
      for (final unit in units) {
        expect(unit.kind, UnitKind.sense);
        // An import is not a decision. Nothing enters the review rotation until
        // the user promotes it, and a null `dueAt` is what enforces that.
        expect(unit.status, UnitStatus.inbox);
        expect(unit.dueAt, isNull);
        expect(unit.fsrsState, FsrsState.fresh);
        expect(unit.reps, 0);
      }

      // One Source each, carrying the provenance the «Из учебника» filter reads
      // — and the provenance that keeps the frequency claim honest.
      final sources = await db.select(db.sources).get();
      expect(sources, hasLength(kFirstSliceLemmas));
      expect(sources.map((s) => s.kind).toSet(), equals({SourceKind.lesson}));
      expect(
        sources.map((s) => s.note).toSet(),
        equals({'Nuevo español en marcha A1–A2'}),
      );
    });

    test('copy every sense but learn only the first usable one', () async {
      await import(0, 500);
      expect(await db.select(db.senses).get(), hasLength(kFirstSliceSenses));

      final ir = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals('ir'))).getSingle();
      final senses = await (db.select(
        db.senses,
      )..where((s) => s.lemmaId.equals(ir.id))).get();

      // идти / ехать / собираться — three separate meanings the `;`-joined TSV
      // would have collapsed into one gloss.
      expect(senses, hasLength(3));
      expect(
        senses.map((s) => s.gloss),
        containsAll(<String>['идти', 'ехать', 'собираться']),
      );

      final units = await (db.select(
        db.learningUnits,
      )..where((u) => u.senseId.isIn(senses.map((s) => s.id)))).get();
      expect(units, hasLength(1));

      // The unit sits on the first USABLE sense, which is not the same rule as
      // "sense 0": a bundle where sense 0 is a bare register label would put an
      // unanswerable card in the Inbox under the simpler rule.
      final learned = senses.firstWhere((s) => s.id == units.single.senseId);
      expect(learned.gloss, 'идти');
      expect(learned.orderIndex, 0);
    });

    test('copy verb forms as reference rows and no units at all', () async {
      final result = await import(0, 500);

      final forms = await db.select(db.conjugationForms).get();
      expect(forms, hasLength(kFirstSliceForms));
      expect(result.conjugationFormsCopied, kFirstSliceForms);
      expect(forms.map((f) => f.lemmaId).toSet(), hasLength(kFirstSliceVerbs));

      // The whole point of never making units for these: 14168 extra Inbox rows
      // would each demand a decision no human should be asked to make.
      final conjugationUnits = await (db.select(
        db.learningUnits,
      )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get();
      expect(conjugationUnits, isEmpty);
    });

    test('bring their example sentences, so cloze is possible', () async {
      final result = await import(0, 500);

      final examples = await db.select(db.exampleSentences).get();
      expect(examples, hasLength(kFirstSliceExamples));
      expect(result.examplesCopied, kFirstSliceExamples);
      // Without these, cloze would be impossible for every seeded word: the
      // v1→v2 backfill only runs on an upgrade, and a fresh install is created
      // at v2 and never upgrades.
      expect(examples.where((e) => e.blankStart != null), hasLength(504));

      final casa = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals('casa'))).getSingle();
      final sense = await (db.select(
        db.senses,
      )..where((s) => s.lemmaId.equals(casa.id))).getSingle();
      final example = await (db.select(
        db.exampleSentences,
      )..where((e) => e.senseId.equals(sense.id))).getSingle();

      // Offsets copied verbatim — they were computed at build time against this
      // exact string, and the surface form is what a cloze grades against.
      expect(
        example.sentence.substring(example.blankStart!, example.blankEnd!),
        'casas',
      );
      expect(example.blankStart, 11);
      expect(example.translation, isNotNull);
      // The citation CC BY-SA obliges us to carry.
      expect(example.attribution, contains('Стругацк'));
    });

    test('share one identical createdAt across every table', () async {
      final result = await import(0, 500);
      final stamps = <int>{
        for (final row in await db.select(db.lemmas).get()) row.createdAt,
        for (final row in await db.select(db.senses).get()) row.createdAt,
        for (final row in await db.select(db.exampleSentences).get())
          row.createdAt,
        for (final row in await db.select(db.conjugationForms).get())
          row.createdAt,
        for (final row in await db.select(db.learningUnits).get())
          row.createdAt,
        for (final row in await db.select(db.sources).get()) row.createdAt,
      };

      // One timestamp for the whole batch is what makes the Inbox's default
      // ordering stable; per-row `DateTime.now()` would scramble 500 words into
      // whatever order the inserts happened to land in.
      expect(stamps, hasLength(1));
      expect(stamps.single, clock.nowMs());
      expect(result.importedAtMs, clock.nowMs());
    });

    test('leave out the words nothing can ask about', () async {
      // Ranks 1-500 no longer hold a single such word — `ai_fill_v3.tsv`
      // filled the four that used to (pareja, estilo, tenis, soltero) — so
      // this reaches past them to rank 1665, `drama`, the one lemma left in
      // the whole bundle whose only sense is the Wiktionary artifact `[[]]`
      // rather than a literal empty string (the gate the pipeline runs only
      // catches the latter). In the Inbox it would be a decision the user
      // cannot make; in review it would be graded Again forever for a
      // question the app never asked.
      await import(0, 1665);

      expect(
        await (db.select(
          db.lemmas,
        )..where((l) => l.word.equals('drama'))).getSingleOrNull(),
        isNull,
        reason: 'drama has no usable gloss and must not be imported',
      );
    });

    test(
      'record the high-water rank and retire the onboarding screen',
      () async {
        expect((await settings()).seedImportedRank, 0);

        final result = await import(0, 500);

        final after = await settings();
        expect(after.seedImportedRank, 500);
        expect(after.onboardingSeen, isTrue);
        expect(result.highWaterRank, 500);
      },
    );

    test('copy the CEFR level and global frequency onto every lemma', () async {
      await import(0, 500);

      final lemmas = await db.select(db.lemmas).get();
      for (final lemma in lemmas) {
        expect(
          cefrLevels,
          contains(lemma.level),
          reason: '${lemma.word} arrived without its level',
        );
        expect(
          lemma.freqGlobal,
          isNotNull,
          reason: '${lemma.word} arrived without its global rank',
        );
      }
    });

    test('report determinate progress that ends at the total', () async {
      final ticks = <List<int>>[];
      await import(
        0,
        500,
        onProgress: (done, total) => ticks.add([done, total]),
      );

      // ~20 ticks: enough to animate a bar, few enough that the port hop per
      // tick is invisible.
      expect(ticks.length, greaterThanOrEqualTo(15));
      expect(ticks.length, lessThanOrEqualTo(25));
      expect(ticks.first, [0, kFirstSliceLemmas]);
      expect(ticks.last, [kFirstSliceLemmas, kFirstSliceLemmas]);
      expect(
        ticks.map((t) => t[1]).toSet(),
        equals({kFirstSliceLemmas}),
        reason: 'the total must not move under a running progress bar',
      );
      for (var i = 1; i < ticks.length; i++) {
        expect(ticks[i][0], greaterThanOrEqualTo(ticks[i - 1][0]));
      }
    });
  });

  group('re-running and topping up', () {
    test(
      'the same range twice imports nothing and duplicates nothing',
      () async {
        await import(0, 500);
        final again = await import(0, 500);

        // Free idempotency: the preloaded dedupe key set answers "do I already
        // have this word" without a SELECT per lemma.
        expect(again.lemmasImported, 0);
        expect(again.unitsCreated, 0);
        expect(again.alreadyPresent, kFirstSliceLemmas);

        expect(await db.select(db.lemmas).get(), hasLength(kFirstSliceLemmas));
        expect(await db.select(db.senses).get(), hasLength(kFirstSliceSenses));
        expect(
          await db.select(db.learningUnits).get(),
          hasLength(kFirstSliceLemmas),
        );
        expect(await db.select(db.sources).get(), hasLength(kFirstSliceLemmas));
        expect(
          await db.select(db.exampleSentences).get(),
          hasLength(kFirstSliceExamples),
        );
      },
    );

    test('a top-up adds the next slice and never lowers the mark', () async {
      await import(0, 500);
      final topUp = await import(500, 1000);

      // Ranks 501-1000 held 11 no-usable-gloss lemmas in bundle v2; v3's
      // gap fill leaves none, so the whole slice imports.
      expect(topUp.lemmasImported, 500);
      expect(topUp.alreadyPresent, 0);
      expect(
        await db.select(db.lemmas).get(),
        hasLength(kFirstSliceLemmas + 500),
      );
      expect((await settings()).seedImportedRank, 1000);

      // Settings offers «добавить ещё 500» from the mark, so re-running an
      // older slice must not walk it backwards and re-offer words already held.
      final backwards = await import(0, 500);
      expect(backwards.lemmasImported, 0);
      expect(backwards.highWaterRank, 1000);
      expect((await settings()).seedImportedRank, 1000);
    });

    test('a word caught by hand before the import is not duplicated', () async {
      final capture = CaptureRepository(db, clock: clock);
      final casa = await provider.lookup('casa', lang: 'es', glossLang: 'ru');
      final caught = await capture.captureSense(
        enrichment: casa!,
        sense: casa.senses.first,
      );
      final caughtAt = clock.nowMs();

      clock.advance(const Duration(days: 3));
      final result = await import(0, 500);

      // The dedupe key is `(language, text, part_of_speech)` — the same key the
      // UNIQUE constraint uses, so a miss here is not a duplicate row but an
      // aborted import.
      expect(result.alreadyPresent, 1);
      expect(result.lemmasImported, kFirstSliceLemmas - 1);
      expect(await db.select(db.lemmas).get(), hasLength(kFirstSliceLemmas));

      final lemma = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals('casa'))).getSingle();
      // The user's own row is left exactly as it was, timestamp included.
      expect(lemma.id, caught.lemmaId);
      expect(lemma.createdAt, caughtAt);

      final senses = await (db.select(
        db.senses,
      )..where((s) => s.lemmaId.equals(lemma.id))).get();
      final units = await (db.select(
        db.learningUnits,
      )..where((u) => u.senseId.isIn(senses.map((s) => s.id)))).get();
      // One unit keeps one FSRS history; a second would fork it in two, and
      // neither copy would be right.
      expect(units, hasLength(1));
      expect(units.single.id, caught.learningUnitId);
    });
  });

  group('atomicity', () {
    test('a failure part-way through leaves nothing behind', () async {
      await expectLater(
        import(
          0,
          500,
          onProgress: (done, total) {
            if (done > 0) throw StateError('interrupted');
          },
        ),
        throwsA(isA<StateError>()),
      );

      // One transaction is the whole resumability story: a crash mid-import
      // leaves no half-imported state for the dedupe path to clean up, so the
      // next attempt is simply the first attempt again.
      expect(await db.select(db.lemmas).get(), isEmpty);
      expect(await db.select(db.senses).get(), isEmpty);
      expect(await db.select(db.learningUnits).get(), isEmpty);
      expect(await db.select(db.sources).get(), isEmpty);

      final after = await settings();
      expect(after.seedImportedRank, 0);
      expect(after.onboardingSeen, isFalse);
    });
  });

  group('the whole bundle', () {
    test('imports 2919 of the 2920 lemmas', () async {
      final result = await import(0, 2920);

      // Only 1 lemma (`drama`, whose only sense is the Wiktionary artifact
      // `[[]]`) ships with no usable gloss now — down from 122 in bundle v2,
      // since `ai_fill_v3.tsv` filled the 121 that were literally empty.
      // `seedImportedRank` is a rank high-water mark rather than a count, so
      // the one-lemma gap it leaves is fine.
      expect(result.lemmasImported, 2919);
      expect(result.unitsCreated, 2919);
      expect(result.sensesCopied, 5271);
      expect(result.examplesCopied, 3071);
      // Every form of every verb in the frozen textbook prefix — 477 verbs
      // across 25 tenses — and still not one conjugation unit. `drama` is a
      // noun, so excluding it does not touch this count.
      expect(result.conjugationFormsCopied, 58471);
      expect(
        await (db.select(
          db.learningUnits,
        )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get(),
        isEmpty,
      );
      expect((await settings()).seedImportedRank, 2920);
    });
  });
}
