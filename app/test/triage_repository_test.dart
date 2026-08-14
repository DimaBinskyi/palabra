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
/// with the seed importer stamping a whole batch with one identical
/// `createdAt`, it puts hand-captured words above the seed and orders the seed
/// by textbook frequency inside its own tie — with no extra column and no "is
/// this mine" flag anybody has to remember to set.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository capture;
  late TriageRepository triage;
  late FixedClock clock;

  /// The instant a whole seed batch shares.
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

  Future<String> captureWord(String word, {bool fromTextbook = false}) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    final result = await capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses.first,
    );
    if (fromTextbook) {
      await capture.addSource(
        learningUnitId: result.learningUnitId,
        kind: SourceKind.lesson,
        note: 'Nuevo español en marcha A1–A2',
      );
    }
    return result.learningUnitId;
  }

  /// A seed batch (ranks 1, 2, 6) stamped with one shared timestamp, then a
  /// hand-captured word a minute later.
  Future<void> seedFixture() async {
    await captureWord('ir', fromTextbook: true);
    await captureWord('tener', fromTextbook: true);
    await captureWord('casa', fromTextbook: true);
    clock.advance(const Duration(minutes: 1));
    await captureWord('ordenador');
  }

  Future<List<String>> headwordsIn(InboxFilter filter) async {
    final entries = await triage.hydrate(await triage.inboxIds(filter));
    return [for (final entry in entries) entry.headword];
  }

  test(
    'hand-captured words sort above a seed batch, which self-orders by rank',
    () async {
      await seedFixture();

      expect(await headwordsIn(const InboxFilter()), [
        // Captured a minute later, so it wins on `createdAt`.
        'ordenador',
        // The batch shares one timestamp, so the frequency tie-break decides:
        // ranks 1, 2, 6.
        'ir',
        'tener',
        'casa',
      ]);
    },
  );

  test('the other two sorts', () async {
    await seedFixture();

    expect(await headwordsIn(const InboxFilter(sort: InboxSort.byFrequency)), [
      'ir',
      'tener',
      'casa',
      'ordenador',
    ]);
    expect(await headwordsIn(const InboxFilter(sort: InboxSort.oldestFirst)), [
      'ir',
      'tener',
      'casa',
      'ordenador',
    ]);
  });

  test('Мои and Из учебника are complements', () async {
    await seedFixture();

    expect(await headwordsIn(const InboxFilter(source: InboxSource.textbook)), [
      'ir',
      'tener',
      'casa',
    ]);
    expect(await headwordsIn(const InboxFilter(source: InboxSource.mine)), [
      'ordenador',
    ]);
  });

  test('Глаголы matches a pipe-delimited tag, never a substring', () async {
    await seedFixture();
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
    await seedFixture();

    expect(
      await headwordsIn(
        const InboxFilter(source: InboxSource.textbook, verbsOnly: true),
      ),
      ['ir', 'tener'],
    );
  });

  test(
    'hydrate returns exactly the window, in the order it was asked for',
    () async {
      await seedFixture();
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
    await seedFixture();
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
    // And «+6 форм», so the promotion cascade is never a surprise.
    expect(tener.conjugationFormCount, 6);
    expect(tener.dataSource, DataSource.openData);

    final casa = entries.firstWhere((e) => e.headword == 'casa');
    expect(casa.isVerb, isFalse);
    expect(casa.conjugationFormCount, 0);
    expect(casa.otherSenseCount, 0);
  });

  test('phrase units are listed — the old kind filter hid them', () async {
    await seedFixture();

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
    await seedFixture();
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

    await seedFixture();
    await pumpEventQueue();

    expect(counts.last, const InboxCounts(total: 4, fromTextbook: 3));
    expect(counts.last.mine, 1);

    await capture.softDelete((await triage.inboxIds()).first);
    await pumpEventQueue();
    expect(counts.last.total, 3);

    await subscription.cancel();
  });
}
