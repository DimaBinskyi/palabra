import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/enrichment/enrichment_provider.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/text/text_fold.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// Covers copy-on-capture: reference rows must land in the user database so all
/// foreign keys stay local and the user's data stays self-contained.
///
/// The conjugation assertions here are inverted from what they used to say, and
/// deliberately so: units for the six presente forms are created at PROMOTION
/// now, not at capture. The reference rows are still copied, because the word
/// card needs the grid the moment the word exists.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository repo;
  late FixedClock clock;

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
    repo = CaptureRepository(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<LemmaEnrichment> enrich(String word) async {
    final result = await provider.lookup(word, lang: 'es', glossLang: 'ru');
    return result!;
  }

  test(
    'capturing copies the whole lemma but learns only the chosen sense',
    () async {
      final hacer = await enrich('hacer');
      final result = await repo.captureSense(
        enrichment: hacer,
        sense: hacer.senses[2],
      );

      expect(result.wasAlreadyCaptured, isFalse);

      // All six senses are copied — the others belong on the reference card.
      final senses = await db.select(db.senses).get();
      expect(senses, hasLength(6));

      // But only the picked one is learnable.
      final units = await (db.select(
        db.learningUnits,
      )..where((u) => u.kind.equalsValue(UnitKind.sense))).get();
      expect(units, hasLength(1));

      final learned = senses.firstWhere((s) => s.id == units.single.senseId);
      expect(learned.gloss, hacer.senses[2].gloss);
      expect(result.senseId, learned.id);
      expect(result.lemmaId, learned.lemmaId);
    },
  );

  test('a captured word waits in the inbox and is never scheduled', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);

    final unit = await db.select(db.learningUnits).getSingle();
    expect(unit.status, UnitStatus.inbox);
    // Null dueAt is what keeps triage out of the review rotation.
    expect(unit.dueAt, isNull);
    expect(unit.fsrsState, FsrsState.fresh);
  });

  test('provenance survives the copy out of the bundle', () async {
    final ordenador = await enrich('ordenador');
    await repo.captureSense(
      enrichment: ordenador,
      sense: ordenador.senses.first,
    );

    final lemma = await db.select(db.lemmas).getSingle();
    // Needed for CC BY-SA attribution: user edits must stay distinguishable
    // from Wiktionary-derived and dev-time-generated content.
    expect(lemma.dataSource, DataSource.aiFilled);
  });

  test('grammatical gender is carried across', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);

    final lemma = await db.select(db.lemmas).getSingle();
    // One of the densest error classes for a Russian speaker; the column
    // existed and was permanently null before bundle v2.
    expect(lemma.gender, 'f');
  });

  test('a captured word carries its CEFR level and global rank', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);

    final lemma = await (db.select(
      db.lemmas,
    )..where((l) => l.word.equals('casa'))).getSingle();
    expect(lemma.level, isNotNull);
    expect(lemma.freqGlobal, isNotNull);
  });

  test(
    'capturing a verb creates NO conjugation units but copies the forms',
    () async {
      final hablar = await enrich('hablar');
      await repo.captureSense(enrichment: hablar, sense: hablar.senses.first);

      // The reference paradigm is there immediately — the word card needs it.
      // 123 rows for a regular verb, across all 25 tenses.
      final forms = await db.select(db.conjugationForms).get();
      expect(forms, hasLength(123));

      // Nothing schedulable. Reference rows are cheap; cards are not, and 485
      // seed verbs x 123 forms would be ~59000 decisions nobody asked for.
      final conjugationUnits = await (db.select(
        db.learningUnits,
      )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get();
      expect(conjugationUnits, isEmpty);

      final units = await db.select(db.learningUnits).get();
      expect(units, hasLength(1));
      expect(units.single.kind, UnitKind.sense);
    },
  );

  test('ensureUnitForForm makes exactly one unit, lazily', () async {
    final hablar = await enrich('hablar');
    final captured = await repo.captureSense(
      enrichment: hablar,
      sense: hablar.senses.first,
    );

    // One form out of the verb's 123 — `yo hablo`.
    final hablo = await (db.select(
      db.conjugationForms,
    )..where((f) => f.form.equals('hablo'))).getSingle();
    expect(hablo.lemmaId, captured.lemmaId);

    final dueAt = clock.nowMs() + 86400000;
    final unitId = await repo.ensureUnitForForm(hablo.id, dueAt: dueAt);

    final units = await (db.select(
      db.learningUnits,
    )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get();
    // ONE, not 123. This is the whole point of lazy creation: practising `hablo`
    // must not enrol the other 122 forms of the verb.
    expect(units, hasLength(1));
    expect(units.single.id, unitId);
    expect(units.single.conjugationFormId, hablo.id);
    // Directly active, never inbox: practising the form IS the decision.
    expect(units.single.status, UnitStatus.active);
    expect(units.single.dueAt, dueAt);

    // Idempotent — asking for the same form again returns the same unit.
    expect(await repo.ensureUnitForForm(hablo.id), unitId);
    expect(await db.select(db.learningUnits).get(), hasLength(2));
  });

  test('folded columns are written on every insert path', () async {
    final esta = await enrich('está');
    await repo.captureSense(enrichment: esta, sense: esta.senses.first);
    await repo.captureManual(
      word: 'Chiringuito',
      gloss: 'Пляжный Счёт',
      language: 'es',
    );

    for (final lemma in await db.select(db.lemmas).get()) {
      // A row inserted without this vanishes from search, silently and
      // forever: SQLite's `lower()` is ASCII-only and cannot derive it.
      expect(lemma.wordFolded, foldEs(lemma.word), reason: lemma.word);
      expect(lemma.wordFolded, isNotEmpty);
    }
    for (final sense in await db.select(db.senses).get()) {
      expect(sense.glossFolded, foldRu(sense.gloss), reason: sense.gloss);
    }

    final manual = await (db.select(
      db.lemmas,
    )..where((l) => l.word.equals('Chiringuito'))).getSingle();
    expect(manual.wordFolded, 'chiringuito');
  });

  test('example sentences are copied with their blank offsets', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);

    final example = await db.select(db.exampleSentences).getSingle();
    expect(example.blankStart, 11);
    expect(example.blankEnd, 16);
    // The surface form, which is what a cloze grades against.
    expect(example.sentence.substring(11, 16), 'casas');
    expect(example.translation, isNotNull);
    // The citation CC BY-SA obliges us to carry, verbatim.
    expect(example.attribution, contains('Стругацк'));
    expect(example.dataSource, DataSource.openData);
  });

  test(
    'examples of every sense are copied, not only the learned one',
    () async {
      final hablar = await enrich('hablar');
      // Sense 5 has no examples of its own; senses 0 and 1 do.
      await repo.captureSense(enrichment: hablar, sense: hablar.senses[5]);

      final examples = await db.select(db.exampleSentences).get();
      expect(examples, hasLength(3));

      final senses = {
        for (final sense in await db.select(db.senses).get()) sense.id: sense,
      };
      expect(examples.map((e) => senses[e.senseId]!.orderIndex).toSet(), {
        0,
        1,
      });
    },
  );

  test('a user example is appended after the bundled ones', () async {
    final casa = await enrich('casa');
    final captured = await repo.captureSense(
      enrichment: casa,
      sense: casa.senses.first,
    );

    final first = await repo.addUserExample(
      senseId: captured.senseId,
      text: 'Mi casa está en Valencia.',
      blankStart: 3,
      blankEnd: 7,
    );
    final second = await repo.addUserExample(
      senseId: captured.senseId,
      text: 'La casa de mi madre.',
    );

    final examples = await db.select(db.exampleSentences).get()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    expect(examples.map((e) => e.id).skip(1), [first, second]);
    expect(examples.last.dataSource, DataSource.user);
    expect(examples[1].sentence.substring(3, 7), 'casa');
  });

  test(
    're-capturing the same sense adds an encounter, not a duplicate',
    () async {
      final casa = await enrich('casa');
      final first = await repo.captureSense(
        enrichment: casa,
        sense: casa.senses.first,
      );
      await repo.addSource(
        learningUnitId: first.learningUnitId,
        kind: SourceKind.manual,
      );

      final second = await repo.captureSense(
        enrichment: casa,
        sense: casa.senses.first,
      );
      await repo.addSource(
        learningUnitId: second.learningUnitId,
        kind: SourceKind.conversation,
      );

      expect(second.wasAlreadyCaptured, isTrue);
      expect(second.learningUnitId, first.learningUnitId);

      // One unit keeps one FSRS history; the second meeting is a second Source.
      expect(await db.select(db.learningUnits).get(), hasLength(1));
      expect(await db.select(db.lemmas).get(), hasLength(1));
      expect(await db.select(db.sources).get(), hasLength(2));
      // And the examples are not duplicated along with it.
      expect(await db.select(db.exampleSentences).get(), hasLength(1));
    },
  );

  test('re-capturing a removed word revives its unit', () async {
    final casa = await enrich('casa');
    final first = await repo.captureSense(
      enrichment: casa,
      sense: casa.senses.first,
    );
    await repo.softDelete(first.learningUnitId);

    // The partial unique index on `sense_id` does NOT exempt soft-deleted rows,
    // so a second unit here would be a constraint violation rather than a
    // duplicate — and the user re-catching a word they put away plainly wants
    // it back.
    final again = await repo.captureSense(
      enrichment: casa,
      sense: casa.senses.first,
    );
    expect(again.learningUnitId, first.learningUnitId);
    expect(again.wasAlreadyCaptured, isTrue);

    final unit = await db.select(db.learningUnits).getSingle();
    expect(unit.deletedAt, isNull);
  });

  test('a dictionary miss can still be captured by hand', () async {
    final result = await repo.captureManual(
      word: 'chiringuito',
      gloss: 'пляжный бар',
      language: 'es',
    );

    expect(result.wasAlreadyCaptured, isFalse);

    final lemma = await db.select(db.lemmas).getSingle();
    expect(lemma.word, 'chiringuito');
    expect(lemma.dataSource, DataSource.user);

    final sense = await db.select(db.senses).getSingle();
    expect(sense.gloss, 'пляжный бар');
    expect(sense.dataSource, DataSource.user);
  });

  test(
    'gender is backfilled onto a lemma captured before the bundle had it',
    () async {
      final mesa = await enrich('mesa');
      await repo.captureSense(enrichment: mesa, sense: mesa.senses.first);
      // Simulate a row copied by a build that predates bundle v2.
      await db
          .update(db.lemmas)
          .write(const LemmasCompanion(gender: Value(null)));
      expect((await db.select(db.lemmas).getSingle()).gender, isNull);

      await repo.captureSense(enrichment: mesa, sense: mesa.senses[1]);
      expect((await db.select(db.lemmas).getSingle()).gender, 'f');
    },
  );

  test('re-capturing fills level onto a lemma that predates v4', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);
    // Simulate a pre-v4 row the migration could not match (or a restored
    // backup): the columns exist but are empty.
    await db.customStatement(
      "UPDATE lemmas SET level = NULL, freq_global = NULL WHERE text = 'casa'",
    );

    await repo.captureSense(enrichment: casa, sense: casa.senses.first);

    final lemma = await (db.select(
      db.lemmas,
    )..where((l) => l.word.equals('casa'))).getSingle();
    expect(lemma.level, isNotNull);
    expect(lemma.freqGlobal, isNotNull);
  });

  test(
    'findUnitForLemma resolves a live unit and ignores a removed one',
    () async {
      final casa = await enrich('casa');
      final captured = await repo.captureSense(
        enrichment: casa,
        sense: casa.senses.first,
      );

      expect(
        await repo.findUnitForLemma(word: 'casa', language: 'es'),
        captured.learningUnitId,
      );
      expect(
        await repo.findUnitForLemma(
          word: 'casa',
          language: 'es',
          partOfSpeech: 'verb',
        ),
        isNull,
      );
      expect(
        await repo.findUnitForLemma(
          word: 'casa',
          language: 'es',
          senseIndex: 9,
        ),
        isNull,
      );

      await repo.softDelete(captured.learningUnitId);
      expect(await repo.findUnitForLemma(word: 'casa', language: 'es'), isNull);
    },
  );

  test(
    'suspend keeps history; remove keeps status so restore is exact',
    () async {
      final casa = await enrich('casa');
      final captured = await repo.captureSense(
        enrichment: casa,
        sense: casa.senses.first,
      );
      final id = captured.learningUnitId;

      await db
          .update(db.learningUnits)
          .write(
            const LearningUnitsCompanion(
              status: Value(UnitStatus.active),
              reps: Value(4),
              lapses: Value(2),
              dueAt: Value(999),
            ),
          );

      await repo.suspend(id);
      var unit = await db.select(db.learningUnits).getSingle();
      expect(unit.status, UnitStatus.suspended);
      expect(unit.dueAt, isNull);
      expect(unit.reps, 4);
      expect(unit.lapses, 2);

      await repo.softDelete(id);
      unit = await db.select(db.learningUnits).getSingle();
      expect(unit.deletedAt, clock.nowMs());
      // Status untouched: that is what makes restore land the word back in the
      // zone it came from, with no second column to keep in step.
      expect(unit.status, UnitStatus.suspended);

      await repo.restore(id);
      unit = await db.select(db.learningUnits).getSingle();
      expect(unit.deletedAt, isNull);
      expect(unit.status, UnitStatus.suspended);
    },
  );

  test('a source carries its provenance note', () async {
    final captured = await repo.captureManual(
      word: 'chiringuito',
      gloss: 'пляжный бар',
      language: 'es',
    );
    await repo.addSource(
      learningUnitId: captured.learningUnitId,
      kind: SourceKind.manual,
      note: 'Nuevo español en marcha A1–A2',
      contextPhrase: 'Vamos al chiringuito.',
    );

    final source = await db.select(db.sources).getSingle();
    expect(source.note, 'Nuevo español en marcha A1–A2');
    expect(source.contextPhrase, 'Vamos al chiringuito.');
    expect(source.capturedAt, clock.nowMs());
  });

  test('foreign keys are enforced', () async {
    // The PRAGMA is off by default in SQLite, so this asserts the migration
    // strategy actually turned it on.
    expect(
      () => db
          .into(db.sources)
          .insert(
            SourcesCompanion.insert(
              id: 'x',
              learningUnitId: 'does-not-exist',
              kind: SourceKind.manual,
              capturedAt: 0,
              createdAt: 0,
              updatedAt: 0,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });
}
