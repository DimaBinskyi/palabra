import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/triage_repository.dart';
import 'package:palabra/src/domain/enrichment/enrichment_provider.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// The Инбокс is a queue of decisions, and its ORDER is the product.
///
/// The default sort is the one thing here that carries real weight: combined
/// with the level importer stamping a whole batch with one identical
/// `createdAt`, it puts hand-captured words above a level import and orders
/// the import by `freq_global` — the subtitle-corpus rank — inside its own
/// tie, with no extra column and no "is this mine" flag anybody has to
/// remember to set.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository capture;
  late TriageRepository triage;
  late FixedClock clock;

  /// The instant a whole catalog batch shares.
  final importedAt = DateTime.utc(2026, 8, 10, 12);

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  setUp(() {
    db = AppDatabase.memory();
    clock = FixedClock(importedAt);
    capture = CaptureRepository(db, clock: clock);
    triage = TriageRepository(db);
  });

  tearDown(() => db.close());

  Future<String> captureWord(String word, {bool fromCatalog = false}) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    final result = await capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses.first,
    );
    if (fromCatalog) {
      await capture.addSource(
        learningUnitId: result.learningUnitId,
        kind: SourceKind.catalogLevel,
        // The documented invariant: a level import's `note` is the level
        // code, never a citation string.
        note: 'A1',
      );
    }
    return result.learningUnitId;
  }

  /// A catalog batch (subtitle-corpus ranks 12, 15, 86) stamped with one
  /// shared timestamp, then a hand-captured word a minute later.
  Future<void> catalogFixture() async {
    await captureWord('ir', fromCatalog: true);
    await captureWord('tener', fromCatalog: true);
    await captureWord('casa', fromCatalog: true);
    clock.advance(const Duration(minutes: 1));
    await captureWord('ordenador');
  }

  Future<List<String>> headwordsIn(InboxFilter filter) async {
    final entries = await triage.hydrate(await triage.inboxIds(filter));
    return [for (final entry in entries) entry.headword];
  }

  test('hand-captured words sort above a catalog batch, which self-orders by '
      'rank', () async {
    await catalogFixture();

    expect(await headwordsIn(const InboxFilter()), [
      // Captured a minute later, so it wins on `createdAt`.
      'ordenador',
      // The batch shares one timestamp, so the frequency tie-break decides,
      // on `freq_global`: ranks 12, 15, 86.
      'tener',
      'ir',
      'casa',
    ]);
  });

  test('the other two sorts', () async {
    await catalogFixture();

    expect(await headwordsIn(const InboxFilter(sort: InboxSort.byFrequency)), [
      'tener',
      'ir',
      'casa',
      'ordenador',
    ]);
    expect(await headwordsIn(const InboxFilter(sort: InboxSort.oldestFirst)), [
      'tener',
      'ir',
      'casa',
      'ordenador',
    ]);
  });

  test('Мои and Из каталога are complements', () async {
    await catalogFixture();

    expect(await headwordsIn(const InboxFilter(source: InboxSource.catalog)), [
      'tener',
      'ir',
      'casa',
    ]);
    expect(await headwordsIn(const InboxFilter(source: InboxSource.mine)), [
      'ordenador',
    ]);
  });

  test(
    'a browser add — SourceKind.manual, no catalog source — counts as Мои',
    () async {
      // The bundle browser's «В инбокс» stamps exactly this shape: a manual
      // source and nothing else. It must not be mistaken for a catalog word
      // just because it came out of a bundle-backed screen.
      final id = await captureWord('casa');
      await capture.addSource(learningUnitId: id, kind: SourceKind.manual);

      expect(await headwordsIn(const InboxFilter(source: InboxSource.mine)), [
        'casa',
      ]);
      expect(
        await headwordsIn(const InboxFilter(source: InboxSource.catalog)),
        isEmpty,
      );
    },
  );

  test('a unit with both a catalog and a manual source still counts as '
      'catalog', () async {
    // The documented tie-break: the toggle put it there first, so a manual
    // source added later — meeting the word again, say — must not flip
    // its bucket over to «Мои».
    final id = await captureWord('casa', fromCatalog: true);
    await capture.addSource(learningUnitId: id, kind: SourceKind.manual);

    expect(await headwordsIn(const InboxFilter(source: InboxSource.catalog)), [
      'casa',
    ]);
    expect(
      await headwordsIn(const InboxFilter(source: InboxSource.mine)),
      isEmpty,
    );
  });

  test('Глаголы matches a pipe-delimited tag, never a substring', () async {
    await catalogFixture();
    // `poder` is tagged `noun|verb` in the bundle, so a naive equality test
    // would drop it.
    await captureWord('poder');
    // And `adverb` contains the substring `verb`, which is what makes
    // `LIKE '%verb%'` wrong rather than merely loose.
    await capture.captureSense(
      enrichment: const LemmaEnrichment(
        text: 'ahora',
        language: 'es',
        partOfSpeech: 'adverb',
        dataSource: DataSource.openData,
        senses: [
          SenseEnrichment(
            gloss: 'сейчас',
            orderIndex: 0,
            dataSource: DataSource.openData,
          ),
        ],
      ),
      sense: const SenseEnrichment(
        gloss: 'сейчас',
        orderIndex: 0,
        dataSource: DataSource.openData,
      ),
    );

    final verbs = await headwordsIn(const InboxFilter(verbsOnly: true));
    expect(verbs, containsAll(['ir', 'tener', 'poder']));
    expect(verbs, isNot(contains('ahora')));
    expect(verbs, isNot(contains('casa')));
  });

  test('a filter combines source and part of speech', () async {
    await catalogFixture();

    expect(
      await headwordsIn(
        const InboxFilter(source: InboxSource.catalog, verbsOnly: true),
      ),
      ['tener', 'ir'],
    );
  });

  test(
    'hydrate returns exactly the window, in the order it was asked for',
    () async {
      await catalogFixture();
      final ids = await triage.inboxIds();
      expect(ids, hasLength(4));

      final window = ids.sublist(1, 3);
      final entries = await triage.hydrate(window);
      expect(entries.map((e) => e.unitId), window);

      expect(await triage.hydrate(const []), isEmpty);
      // An id that disappeared while the window was in flight is simply absent.
      expect(await triage.hydrate(['nope', ids.first]), hasLength(1));
    },
  );

  test('an entry carries what the row renders', () async {
    await catalogFixture();
    final entries = await triage.hydrate(await triage.inboxIds());
    final tener = entries.firstWhere((e) => e.headword == 'tener');

    expect(tener.kind, UnitKind.sense);
    expect(tener.lemmaId, isNotNull);
    expect(tener.gloss, isNotEmpty);
    expect(tener.frequencyRank, 2);
    expect(tener.isVerb, isTrue);
    // Six senses in the bundle, so the row says «+5 значений»: promoting this
    // takes up ONE meaning, not the word.
    expect(tener.senseCount, 6);
    expect(tener.otherSenseCount, 5);
    expect(tener.dataSource, DataSource.openData);

    final casa = entries.firstWhere((e) => e.headword == 'casa');
    expect(casa.isVerb, isFalse);
    expect(casa.otherSenseCount, 0);
  });

  test('phrase units are listed — the old kind filter hid them', () async {
    await catalogFixture();

    final now = clock.nowMs();
    await db
        .into(db.phrases)
        .insert(
          PhrasesCompanion.insert(
            id: 'phrase-1',
            phrase: 'de vez en cuando',
            language: 'es',
            translation: 'время от времени',
            dataSource: DataSource.user,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: 'unit-phrase',
            kind: UnitKind.phrase,
            phraseId: const Value('phrase-1'),
            status: UnitStatus.inbox,
            createdAt: now,
            updatedAt: now,
          ),
        );

    final entries = await triage.hydrate(await triage.inboxIds());
    final phrase = entries.firstWhere((e) => e.kind == UnitKind.phrase);
    expect(phrase.headword, 'de vez en cuando');
    expect(phrase.gloss, 'время от времени');
    expect(phrase.lemmaId, isNull);
  });

  test('promoted and removed units leave the inbox', () async {
    await catalogFixture();
    final ids = await triage.inboxIds();

    await db
        .update(db.learningUnits)
        .replace(
          (await (db.select(
            db.learningUnits,
          )..where((u) => u.id.equals(ids.first))).getSingle()).copyWith(
            status: UnitStatus.active,
          ),
        );
    await capture.softDelete(ids[1]);

    final remaining = await triage.inboxIds();
    expect(remaining, hasLength(2));
    expect(remaining, isNot(contains(ids.first)));
    expect(remaining, isNot(contains(ids[1])));

    // `hydrate` is a window fetch, not a second filter — the promoted unit
    // still resolves, because a caller may legitimately ask about it. What it
    // does enforce is the soft delete: a removed row is simply gone.
    final hydrated = await triage.hydrate(ids);
    expect(hydrated, hasLength(3));
    expect(hydrated.map((e) => e.unitId), isNot(contains(ids[1])));
  });

  test('watchCounts drives the nav badge and the chips, live', () async {
    final counts = <InboxCounts>[];
    final subscription = triage.watchCounts().listen(counts.add);

    await catalogFixture();
    await pumpEventQueue();

    expect(counts.last, const InboxCounts(total: 4, fromCatalog: 3));
    expect(counts.last.mine, 1);

    await capture.softDelete((await triage.inboxIds()).first);
    await pumpEventQueue();
    expect(counts.last.total, 3);

    await subscription.cancel();
  });
}
