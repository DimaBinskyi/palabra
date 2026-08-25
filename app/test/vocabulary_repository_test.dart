import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/editing_repository.dart';
import 'package:palabra/src/data/queries.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/time/clock.dart';

import 'conjugation_fixture.dart';

/// «Словарь» is the user's library, and its unit of display is the WORD.
///
/// The assertion this file exists for is the first one: a promoted verb owns
/// seven learning units and must occupy exactly one row. Listing units instead
/// would show `hablar` seven times and tell the user their collection is half
/// again as large as it is.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository capture;
  late EditingRepository editing;
  late VocabularyRepository vocabulary;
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
    capture = CaptureRepository(db, clock: clock);
    editing = EditingRepository(db, clock: clock);
    vocabulary = VocabularyRepository(db, clock: clock);
  });

  tearDown(() => db.close());

  /// Captures [word] and promotes its unit into the collection.
  Future<CaptureResult> collect(
    String word, {
    int senseIndex = 0,
    UnitStatus status = UnitStatus.active,
  }) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    final result = await capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses[senseIndex],
    );
    await (db.update(
      db.learningUnits,
    )..where((u) => u.id.equals(result.learningUnitId))).write(
      LearningUnitsCompanion(
        status: Value(status),
        dueAt: Value(status == UnitStatus.active ? clock.nowMs() : null),
      ),
    );
    return result;
  }

  test('a promoted verb is ONE row carrying all seven of its units', () async {
    final hablar = await collect('hablar');
    final created = await enrolPresente(db, capture, hablar.lemmaId, dueAt: clock.nowMs() + kMsPerDay,
    );
    expect(created, hasLength(6));

    final rows = await vocabulary.browse();
    expect(rows, hasLength(1));

    final entry = rows.single;
    expect(entry.headword, 'hablar');
    expect(entry.lemmaId, hablar.lemmaId);
    expect(entry.unitCount, 7);
    expect(entry.activeCount, 7);
    expect(entry.isVerb, isTrue);
    // The sense unit is due today; the six forms sit a day behind it, so they
    // never precede the meaning they inflect.
    expect(entry.dueCount, 1);
    expect(entry.glosses, hasLength(6));
    expect(await vocabulary.wordCount(), 1);
  });

  test('the inbox is not the library', () async {
    await collect('casa', status: UnitStatus.inbox);
    await collect('libro');

    expect((await vocabulary.browse()).map((e) => e.headword), ['libro']);
    expect(await vocabulary.wordCount(), 1);
  });

  test(
    'a suspended word stays in the library, and is its own filter',
    () async {
      await collect('casa', status: UnitStatus.suspended);
      await collect('libro');

      expect(await vocabulary.browse(), hasLength(2));
      expect(
        (await vocabulary.browse(filter: VocabularyFilter.suspended))
            .map((e) => e.headword),
        ['casa'],
      );
    },
  );

  test('search finds a word by its Russian gloss and unaccented Spanish', () async {
    await collect('casa');
    await collect('café');

    // The user's mental index of their own vocabulary is Russian, and «дом» is
    // what they type when they cannot remember `casa` — exactly when they need
    // to find it.
    expect(
      (await vocabulary.search('дом')).map((e) => e.headword),
      contains('casa'),
    );
    // Typed without the accent the phone keyboard hides.
    expect(
      (await vocabulary.search('cafe')).map((e) => e.headword),
      contains('café'),
    );
    // And with the ё a Russian keyboard also hides.
    await collect('cuenta');
    expect(
      (await vocabulary.search('счёт')).map((e) => e.headword),
      (await vocabulary.search('счет')).map((e) => e.headword),
    );

    expect(await vocabulary.search('   '), isEmpty);
    expect(await vocabulary.search('%'), isEmpty);
  });

  test('search matches a sense that was never taken up', () async {
    // `mesa` sense 1 is «геогр. столовая гора»; only sense 0 becomes a unit.
    await collect('mesa');

    final hits = await vocabulary.search('столовая гора');
    expect(hits.map((e) => e.headword), ['mesa']);
  });

  test('filters and sorts', () async {
    await collect('hablar');
    clock.advance(const Duration(minutes: 5));
    await collect('casa');
    clock.advance(const Duration(minutes: 5));
    await collect('libro');

    expect(
      (await vocabulary.browse(filter: VocabularyFilter.verbs))
          .map((e) => e.headword),
      ['hablar'],
    );
    expect(
      (await vocabulary.browse(sort: VocabularySort.alphabetical))
          .map((e) => e.headword),
      ['casa', 'hablar', 'libro'],
    );
    expect(
      (await vocabulary.browse(sort: VocabularySort.frequency))
          .map((e) => e.headword),
      // freq_global ranks 71, 86, 384
      ['hablar', 'casa', 'libro'],
    );
    expect((await vocabulary.browse()).map((e) => e.headword), [
      'libro',
      'casa',
      'hablar',
    ]);
  });

  test(
    'Трудные is any unit lapsed four times, and sorts worst first',
    () async {
      final casa = await collect('casa');
      final libro = await collect('libro');
      await (db.update(db.learningUnits)
            ..where((u) => u.id.equals(casa.learningUnitId)))
          .write(const LearningUnitsCompanion(lapses: Value(4)));
      await (db.update(db.learningUnits)
            ..where((u) => u.id.equals(libro.learningUnitId)))
          .write(const LearningUnitsCompanion(lapses: Value(3)));

      expect(
        (await vocabulary.browse(filter: VocabularyFilter.hard))
            .map((e) => e.headword),
        ['casa'],
      );
      expect(
        (await vocabulary.browse(sort: VocabularySort.difficulty))
            .map((e) => e.headword),
        ['casa', 'libro'],
      );
      expect(
        (await vocabulary.browse())
            .firstWhere((e) => e.headword == 'casa')
            .isDifficult,
        isTrue,
      );
    },
  );

  test('paging grows on scroll and never over-reads', () async {
    for (final word in ['casa', 'libro', 'mesa', 'hablar', 'tener']) {
      await collect(word);
      clock.advance(const Duration(minutes: 1));
    }

    final first = await vocabulary.browse(
      sort: VocabularySort.alphabetical,
      limit: 2,
    );
    final second = await vocabulary.browse(
      sort: VocabularySort.alphabetical,
      limit: 2,
      offset: 2,
    );
    expect(first.map((e) => e.headword), ['casa', 'hablar']);
    expect(second.map((e) => e.headword), ['libro', 'mesa']);
    expect(await vocabulary.wordCount(), 5);
  });

  test('the word card assembles senses, forms, examples and encounters', () async {
    final hablar = await collect('hablar');
    await enrolPresente(db, capture, hablar.lemmaId);
    await capture.addSource(
      learningUnitId: hablar.learningUnitId,
      kind: SourceKind.conversation,
      contextPhrase: 'No hablo español muy bien.',
      placeName: 'Valencia',
    );

    final card = (await vocabulary.wordCard(hablar.lemmaId))!;
    expect(card.lemma.word, 'hablar');
    expect(card.isVerb, isTrue);
    expect(card.senses, hasLength(6));
    expect(card.unitCount, 7);
    expect(card.hasOpenDataContent, isTrue);

    // Every sense is on the card, but only the one the user picked is learned —
    // per-sense promotion is what the other five are waiting for.
    expect(card.senses.where((s) => s.unit != null), hasLength(1));
    expect(card.senses.first.unit, isNotNull);
    expect(card.senses.first.examples, hasLength(2));
    expect(card.senses.first.isEdited, isFalse);

    // The whole paradigm, in the order the accordion renders it.
    expect(card.forms, hasLength(123));

    // Presente de indicativo comes FIRST and in pronoun order. Both halves are
    // load-bearing: `ConjugationGrid` groups by walking this list once, so the
    // ordering here IS the on-screen structure, and SQL can express neither —
    // `ORDER BY tense` puts `condicional` before `presente` and `ORDER BY
    // number` puts `pl` before `sg`.
    expect(card.forms.take(6).map((f) => f.pronoun), [
      'yo',
      'tú',
      'él/ella',
      'nosotros',
      'vosotros',
      'ellos/ellas',
    ]);
    expect(card.forms.take(6).map((f) => f.form.form), [
      'hablo',
      'hablas',
      'habla',
      'hablamos',
      'habláis',
      'hablan',
    ]);
    expect(
      card.forms.take(6).every(
        (f) => f.form.mood == 'indicative' && f.form.tense == 'presente',
      ),
      isTrue,
    );

    // Only the six forms the fixture enrolled carry a unit. The other 117 are
    // reference rows — «never practised», which is what the grid's empty status
    // marker says — because units are created lazily, one per form drilled.
    expect(card.forms.where((f) => f.unit != null), hasLength(6));

    expect(card.sources, hasLength(1));
    expect(card.sources.single.contextPhrase, 'No hablo español muy bien.');

    expect(await vocabulary.wordCard('no-such-lemma'), isNull);
  });

  test('the word card is live', () async {
    final casa = await collect('casa');
    final cards = <WordCard?>[];
    final subscription = vocabulary
        .watchWordCard(casa.lemmaId)
        .listen(cards.add);
    await pumpEventQueue();
    expect(cards.last!.senses.single.sense.gloss, isNot('жильё'));

    await editing.editGloss(senseId: casa.senseId, gloss: 'жильё');
    await pumpEventQueue();
    expect(cards.last!.senses.single.sense.gloss, 'жильё');
    expect(cards.last!.senses.single.isEdited, isTrue);

    await editing.revertGloss(casa.senseId);
    await pumpEventQueue();
    // Reverted senses read the dictionary's words again and must stop claiming
    // to be the user's.
    expect(cards.last!.senses.single.isEdited, isFalse);

    await subscription.cancel();
  });

  test('excludedLemmaKeys is the bundle browser\'s one answer', () async {
    await collect('casa');

    final captured = await vocabulary.capturedLemmaKeys();
    expect(
      captured,
      contains(lemmaKeyOf(language: 'es', text: 'casa', partOfSpeech: 'noun')),
    );

    await vocabulary.dismiss(
      language: 'es',
      text: 'libro',
      partOfSpeech: 'noun',
    );

    final excluded = await vocabulary.excludedLemmaKeys();
    expect(excluded, hasLength(2));
    expect(
      excluded,
      contains(lemmaKeyOf(language: 'es', text: 'libro', partOfSpeech: 'noun')),
    );
    // The captured set on its own must not have grown: dismissing is not
    // capturing, and the two restore lists in Settings are different lists.
    expect(await vocabulary.capturedLemmaKeys(), hasLength(1));
  });

  test('dismissing is idempotent, reversible and counted live', () async {
    final counts = <int>[];
    final subscription = vocabulary.watchDismissedCount().listen(counts.add);
    await pumpEventQueue();
    expect(counts.last, 0);

    await vocabulary.dismiss(
      language: 'es',
      text: 'libro',
      partOfSpeech: 'noun',
    );
    await vocabulary.dismiss(
      language: 'es',
      text: 'libro',
      partOfSpeech: 'noun',
    );
    await pumpEventQueue();
    expect(counts.last, 1);
    expect(await vocabulary.dismissedLemmaKeys(), hasLength(1));

    await vocabulary.undismiss(
      language: 'es',
      text: 'libro',
      partOfSpeech: 'noun',
    );
    await pumpEventQueue();
    expect(counts.last, 0);

    await subscription.cancel();
  });

  test('learnedPerLevel counts distinct in-learning lemmas by level', () async {
    // Two A1 lemmas: one being learned (reps > 0), one still queued (fresh),
    // plus one unlevelled capture that must not appear anywhere.
    await _insertLemmaWithUnit(db, word: 'casa', level: 'A1', reps: 3);
    await _insertLemmaWithUnit(db, word: 'perro', level: 'A1', reps: 0);
    await _insertLemmaWithUnit(db, word: 'zzz', level: null, reps: 5);

    final learned = await vocabulary.learnedPerLevel();
    expect(learned['A1'], 1);
    // `learned` is `Map<String, int>` — a null-level lemma has nowhere to
    // key into, which is the point; asserted via `keys` rather than
    // `containsKey(null)` so the check does not fight the map's own type.
    expect(learned.keys, isNot(contains(null)));
  });

  test('a headless phrase is its own row rather than one NULL group', () async {
    await collect('casa');

    final now = clock.nowMs();
    for (final (index, text) in ['de vez en cuando', 'a lo mejor'].indexed) {
      await db
          .into(db.phrases)
          .insert(
            PhrasesCompanion.insert(
              id: 'phrase-$index',
              phrase: text,
              language: 'es',
              translation: 'перевод $index',
              dataSource: DataSource.user,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.learningUnits)
          .insert(
            LearningUnitsCompanion.insert(
              id: 'unit-phrase-$index',
              kind: UnitKind.phrase,
              phraseId: Value('phrase-$index'),
              status: UnitStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    final rows = await vocabulary.browse();
    expect(rows, hasLength(3));

    final phrases = rows.where((e) => e.phraseId != null).toList();
    expect(phrases, hasLength(2));
    expect(phrases.map((e) => e.headword).toSet(), {
      'de vez en cuando',
      'a lo mejor',
    });
    expect(phrases.every((e) => e.lemmaId == null), isTrue);
    expect(phrases.first.glosses, hasLength(1));
  });
}

/// Inserts a lemma with one sense and one active learning unit, for
/// [VocabularyRepository.learnedPerLevel] — controls `level` and `reps`
/// directly rather than going through [CaptureRepository]'s real bundle data.
Future<void> _insertLemmaWithUnit(
  AppDatabase db, {
  required String word,
  required String? level,
  required int reps,
}) async {
  await db
      .into(db.lemmas)
      .insert(
        LemmasCompanion.insert(
          id: 'lemma-$word',
          word: word,
          language: 'es',
          partOfSpeech: 'noun',
          level: Value(level),
          dataSource: DataSource.openData,
          createdAt: 1,
          updatedAt: 1,
        ),
      );
  await db
      .into(db.senses)
      .insert(
        SensesCompanion.insert(
          id: 'sense-$word',
          lemmaId: 'lemma-$word',
          gloss: 'г',
          dataSource: DataSource.openData,
          createdAt: 1,
          updatedAt: 1,
        ),
      );
  await db
      .into(db.learningUnits)
      .insert(
        LearningUnitsCompanion.insert(
          id: 'unit-$word',
          kind: UnitKind.sense,
          senseId: Value('sense-$word'),
          status: UnitStatus.active,
          reps: Value(reps),
          createdAt: 1,
          updatedAt: 1,
        ),
      );
}
