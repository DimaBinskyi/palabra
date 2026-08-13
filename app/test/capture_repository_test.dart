import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/domain/enrichment/enrichment_provider.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// Covers copy-on-capture: reference rows must land in the user database so all
/// foreign keys stay local and the user's data stays self-contained.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository repo;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() {
    db = AppDatabase.memory();
    repo = CaptureRepository(db);
  });

  tearDown(() => db.close());

  Future<LemmaEnrichment> enrich(String word) async {
    final result = await provider.lookup(word, lang: 'es', glossLang: 'ru');
    return result!;
  }

  test('capturing copies the whole lemma but learns only the chosen sense',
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
  });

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

  test('capturing a verb auto-creates its presente units', () async {
    final hablar = await enrich('hablar');
    final result = await repo.captureSense(
      enrichment: hablar,
      sense: hablar.senses.first,
    );

    expect(result.conjugationUnitsCreated, 6);

    final conjugationUnits = await (db.select(
      db.learningUnits,
    )..where((u) => u.kind.equalsValue(UnitKind.conjugationForm))).get();
    expect(conjugationUnits, hasLength(6));
    // They queue for triage like everything else rather than silently joining
    // the deck.
    expect(
      conjugationUnits.every((u) => u.status == UnitStatus.inbox),
      isTrue,
    );
  });

  test('re-capturing the same sense adds an encounter, not a duplicate',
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

  test('the inbox lists captured words newest first', () async {
    final casa = await enrich('casa');
    await repo.captureSense(enrichment: casa, sense: casa.senses.first);
    await repo.captureManual(
      word: 'chiringuito',
      gloss: 'пляжный бар',
      language: 'es',
    );

    final inbox = await repo.inbox();
    expect(inbox.map((e) => e.word), ['chiringuito', 'casa']);
    expect(inbox.first.gloss, 'пляжный бар');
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
