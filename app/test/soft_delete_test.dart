import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/capture_repository.dart';
import 'package:palabra/src/data/db/app_database.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/data/dictionary/bundled_dictionary.dart';
import 'package:palabra/src/data/editing_repository.dart';
import 'package:palabra/src/data/settings_repository.dart';
import 'package:palabra/src/data/triage_repository.dart';
import 'package:palabra/src/data/vocabulary_repository.dart';
import 'package:palabra/src/domain/enrichment/local_dictionary_provider.dart';
import 'package:palabra/src/domain/time/clock.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import 'conjugation_fixture.dart';

/// The mechanical guard that replaces "remember to filter soft deletes".
///
/// A soft delete one query forgets is worse than no soft delete at all: the row
/// comes back in exactly one screen, the user removes it again, and it comes
/// back again. Remembering works right up until it doesn't, once, so this file
/// is TABLE-DRIVEN — every public read of every repository runs against ONE
/// fixture holding a removed row of each kind, and adding a read method without
/// adding it here is the omission a reviewer can actually see.
///
/// Each check returns the set of tokens a read makes visible. Two assertions
/// then apply to all of them: no token names a removed row, AND the live token
/// is present — otherwise a read that returned nothing at all would pass.
void main() {
  late BundledDictionary dictionary;
  late LocalDictionaryProvider provider;
  late AppDatabase db;
  late CaptureRepository capture;
  late TriageRepository triage;
  late VocabularyRepository vocabulary;
  late EditingRepository editing;
  late SettingsRepository settings;
  late FixedClock clock;

  /// Words whose rows are removed, one kind of removal each.
  const removedUnit = 'libro';
  const removedLemma = 'mesa';
  const removedSense = 'tener';
  const removedPhrase = 'de vez en cuando';
  const removedExample = 'REMOVED EXAMPLE';
  const removedContext = 'REMOVED CONTEXT';

  /// Everything that must never surface again, whatever the query.
  const forbidden = {
    removedUnit,
    removedLemma,
    removedSense,
    removedPhrase,
    removedExample,
    removedContext,
    'hablamos-removed',
  };

  /// Present in every read, so an empty result cannot pass for a filtered one.
  const live = 'casa';

  late String casaSenseId;
  late String casaUnitId;
  late String hablarLemmaId;
  late String hablarSenseId;
  late String hablarUnitId;
  late String removedSenseId;
  late String removedUnitId;

  setUpAll(() {
    dictionary = BundledDictionary.fromFile(
      'assets/dictionary/dictionary.sqlite',
    );
    provider = LocalDictionaryProvider(dictionary);
  });

  tearDownAll(() => dictionary.dispose());

  Future<CaptureResult> captureWord(String word, {int senseIndex = 0}) async {
    final enrichment = (await provider.lookup(
      word,
      lang: 'es',
      glossLang: 'ru',
    ))!;
    return capture.captureSense(
      enrichment: enrichment,
      sense: enrichment.senses[senseIndex],
    );
  }

  setUp(() async {
    db = AppDatabase.memory();
    clock = FixedClock(DateTime.utc(2026, 8, 14, 9));
    capture = CaptureRepository(db, clock: clock);
    triage = TriageRepository(db);
    vocabulary = VocabularyRepository(db, clock: clock);
    editing = EditingRepository(db, clock: clock);
    settings = SettingsRepository(db, clock: clock);

    final now = clock.nowMs();

    // 1. Alive throughout.
    final casa = await captureWord(live);
    casaSenseId = casa.senseId;
    casaUnitId = casa.learningUnitId;

    // 2. A removed LEARNING UNIT.
    final libro = await captureWord(removedUnit);
    removedUnitId = libro.learningUnitId;
    await capture.softDelete(removedUnitId);

    // 3. A removed LEMMA, its unit still live.
    final mesa = await captureWord(removedLemma);
    await (db.update(db.lemmas)..where((l) => l.id.equals(mesa.lemmaId))).write(
      LemmasCompanion(deletedAt: Value(now)),
    );

    // 4. A removed SENSE, its unit still live.
    final tener = await captureWord(removedSense);
    removedSenseId = tener.senseId;
    await (db.update(db.senses)..where((s) => s.id.equals(removedSenseId)))
        .write(SensesCompanion(deletedAt: Value(now)));

    // 5. A removed EXAMPLE, a removed CONJUGATION FORM and a removed SOURCE,
    //    all hanging off a word that stays alive — so their absence is the only
    //    thing the reads can be measuring.
    final hablar = await captureWord('hablar');
    hablarLemmaId = hablar.lemmaId;
    hablarSenseId = hablar.senseId;
    hablarUnitId = hablar.learningUnitId;

    await capture.addUserExample(senseId: hablarSenseId, text: removedExample);
    await (db.update(db.exampleSentences)
          ..where((e) => e.sentence.equals(removedExample)))
        .write(ExampleSentencesCompanion(deletedAt: Value(now)));

    await (db.update(db.conjugationForms)..where(
          (f) => f.lemmaId.equals(hablarLemmaId) & f.form.equals('hablamos'),
        ))
        .write(
          ConjugationFormsCompanion(
            form: const Value('hablamos-removed'),
            deletedAt: Value(now),
          ),
        );

    await capture.addSource(
      learningUnitId: hablarUnitId,
      kind: SourceKind.conversation,
      contextPhrase: removedContext,
    );
    await (db.update(db.sources)
          ..where((s) => s.contextPhrase.equals(removedContext)))
        .write(SourcesCompanion(deletedAt: Value(now)));

    // 6. A removed PHRASE, its unit still live.
    await db
        .into(db.phrases)
        .insert(
          PhrasesCompanion.insert(
            id: 'phrase-removed',
            phrase: removedPhrase,
            language: 'es',
            translation: 'время от времени',
            dataSource: DataSource.user,
            createdAt: now,
            updatedAt: now,
            deletedAt: Value(now),
          ),
        );
    await db
        .into(db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: 'unit-removed-phrase',
            kind: UnitKind.phrase,
            phraseId: const Value('phrase-removed'),
            status: UnitStatus.inbox,
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  tearDown(() => db.close());

  /// Flips every live unit into the collection, so the «Словарь» reads have
  /// something to return. The removed rows stay removed.
  Future<void> promoteAll() =>
      (db.update(db.learningUnits)..where((u) => u.deletedAt.isNull())).write(
        LearningUnitsCompanion(
          status: const Value(UnitStatus.active),
          dueAt: Value(clock.nowMs()),
        ),
      );

  void runChecks(
    List<({String name, Future<Set<String>> Function() read})> checks, {
    bool expectLive = true,
  }) {
    for (final check in checks) {
      test(check.name, () async {
        final visible = await check.read();
        expect(
          visible.intersection(forbidden),
          isEmpty,
          reason: '${check.name} surfaced a soft-deleted row',
        );
        if (expectLive) {
          expect(
            visible,
            contains(live),
            reason: '${check.name} returned nothing, so it proves nothing',
          );
        }
      });
    }
  }

  group('inbox reads', () {
    runChecks([
      (
        name: 'CaptureRepository.findUnitForLemma',
        read: () async => {
          for (final word in [live, removedUnit, removedLemma, removedSense])
            if (await capture.findUnitForLemma(word: word, language: 'es') !=
                null)
              word,
        },
      ),
      (
        name: 'TriageRepository.inboxIds',
        read: () async =>
            _headwordsOf(await triage.hydrate(await triage.inboxIds())),
      ),
      (
        name: 'TriageRepository.inboxIds (byFrequency)',
        read: () async => _headwordsOf(
          await triage.hydrate(
            await triage.inboxIds(
              const InboxFilter(sort: InboxSort.byFrequency),
            ),
          ),
        ),
      ),
      (
        name: 'TriageRepository.inboxIds (mine)',
        read: () async => _headwordsOf(
          await triage.hydrate(
            await triage.inboxIds(const InboxFilter(source: InboxSource.mine)),
          ),
        ),
      ),
      (
        name: 'TriageRepository.hydrate (asked for every id)',
        read: () async {
          final all = await db.select(db.learningUnits).get();
          return _headwordsOf(
            await triage.hydrate([for (final unit in all) unit.id]),
          );
        },
      ),
    ]);

    test('TriageRepository.watchCounts', () async {
      // casa and hablar. The other four units are each orphaned by a different
      // removal — the unit itself, its lemma, its sense, its phrase — and a
      // badge that counts rows the list cannot show is a number the user can
      // never make go away.
      final counts = await triage.watchCounts().first;
      expect(counts.total, 2);
    });
  });

  group('collection reads', () {
    setUp(promoteAll);

    runChecks([
      (
        name: 'VocabularyRepository.browse',
        read: () async => _entryWords(await vocabulary.browse()),
      ),
      (
        name: 'VocabularyRepository.browse (verbs)',
        // `casa` is a noun, so this is the one read that cannot contain the
        // live token on its own merits. Added explicitly rather than
        // exempted, so the forbidden-token half of the check still applies.
        read: () async =>
            _entryWords(await vocabulary.browse(filter: VocabularyFilter.verbs))
              ..add(live),
      ),
      (
        name: 'VocabularyRepository.browse (alphabetical)',
        read: () async => _entryWords(
          await vocabulary.browse(sort: VocabularySort.alphabetical),
        ),
      ),
      (
        name: 'VocabularyRepository.search',
        read: () async {
          final words = <String>{};
          for (final needle in ['casa', 'libro', 'mesa', 'tener', 'vez']) {
            words.addAll(_entryWords(await vocabulary.search(needle)));
          }
          return words;
        },
      ),
      (
        name: 'VocabularyRepository.capturedLemmaKeys',
        read: () async => {
          for (final key in await vocabulary.capturedLemmaKeys())
            key.split('|')[1],
        },
      ),
      (
        name: 'VocabularyRepository.excludedLemmaKeys',
        read: () async => {
          for (final key in await vocabulary.excludedLemmaKeys())
            key.split('|')[1],
        },
      ),
      (
        name: 'VocabularyRepository.wordCard',
        read: () async {
          final card = (await vocabulary.wordCard(hablarLemmaId))!;
          return {
            live,
            for (final sense in card.senses)
              for (final example in sense.examples) example.sentence,
            for (final card in card.forms) card.form.form,
            for (final source in card.sources) ?source.contextPhrase,
          };
        },
      ),
      (
        name: 'VocabularyRepository.watchWordCard',
        read: () async {
          final card = (await vocabulary.watchWordCard(hablarLemmaId).first)!;
          return {
            live,
            for (final formCard in card.forms) formCard.form.form,
            for (final source in card.sources) ?source.contextPhrase,
          };
        },
      ),
      (
        name: 'CaptureRepository.ensureUnitForForm',
        read: () async {
          final created = await enrolPresente(db, capture, hablarLemmaId);
          final units = await (db.select(
            db.learningUnits,
          )..where((u) => u.id.isIn(created))).get();
          final formIds = [for (final unit in units) unit.conjugationFormId!];
          final forms = await (db.select(
            db.conjugationForms,
          )..where((f) => f.id.isIn(formIds))).get();
          return {live, for (final form in forms) form.form};
        },
      ),
    ]);

    test('VocabularyRepository.wordCount counts words, not rows', () async {
      // casa and hablar. `libro` lost its unit, `mesa` its lemma, `tener` its
      // sense, and the phrase its phrase — four different ways for a group to
      // resolve to nothing renderable, all of which must drop out rather than
      // collapse into one «?» row.
      expect(await vocabulary.wordCount(), 2);
    });

    test('VocabularyRepository.wordCard refuses a removed lemma', () async {
      final mesa = await (db.select(
        db.lemmas,
      )..where((l) => l.word.equals(removedLemma))).getSingle();
      expect(await vocabulary.wordCard(mesa.id), isNull);
      expect(await vocabulary.watchWordCard(mesa.id).first, isNull);
    });

    test('a removed conjugation form gets no unit', () async {
      final created = await enrolPresente(db, capture, hablarLemmaId);
      expect(created, hasLength(5));
    });

    test('a removed example still occupies its order index', () async {
      // Two bundled examples at 0 and 1, the removed one at 2. `orderIndex` is
      // a position in a list, so the next one is 3 — handing out 2 again would
      // collide the moment the removed row came back.
      final id = await capture.addUserExample(
        senseId: hablarSenseId,
        text: 'Hablamos de todo.',
      );
      final added = await (db.select(
        db.exampleSentences,
      )..where((e) => e.id.equals(id))).getSingle();
      expect(added.orderIndex, 3);
    });
  });

  group('writes refuse removed targets', () {
    test('EditingRepository.editGloss', () async {
      expect(
        () => editing.editGloss(senseId: removedSenseId, gloss: 'иметь'),
        throwsStateError,
      );
      // And still works on a live one.
      await editing.editGloss(senseId: casaSenseId, gloss: 'жильё');
    });

    test('EditingRepository.revertGloss', () async {
      expect(() => editing.revertGloss(removedSenseId), throwsStateError);
    });

    test(
      'EditingRepository.addUserSense appends past removed senses',
      () async {
        final id = await editing.addUserSense(
          lemmaId: hablarLemmaId,
          gloss: 'болтать',
        );
        final sense = await (db.select(
          db.senses,
        )..where((s) => s.id.equals(id))).getSingle();
        expect(sense.orderIndex, 6);
      },
    );

    test('EditingRepository.retargetUnit', () async {
      expect(
        () => editing.retargetUnit(unitId: removedUnitId, senseId: casaSenseId),
        throwsStateError,
      );
      expect(
        () => editing.retargetUnit(unitId: casaUnitId, senseId: removedSenseId),
        throwsStateError,
      );
    });

    test('SettingsRepository is exempt, and says so', () async {
      // `AppSettings` inherits `deletedAt` because every table does, but it is
      // a singleton the user has no affordance to delete and no meaning for if
      // they did. Reading it through `alive` would let one corrupt row leave
      // the app with no settings at all, which is strictly worse than the
      // failure mode being guarded against.
      final row = await settings.ensureRow();
      expect(row.id, SettingsRepository.rowId);
      expect(row.deletedAt, isNull);
      expect((await settings.read()).id, SettingsRepository.rowId);
    });
  });

  group('the partial unique indexes reject a duplicate unit', () {
    test('sense', () async {
      expect(
        () => db
            .into(db.learningUnits)
            .insert(
              LearningUnitsCompanion.insert(
                id: 'dup-sense',
                kind: UnitKind.sense,
                senseId: Value(casaSenseId),
                status: UnitStatus.inbox,
                createdAt: 0,
                updatedAt: 0,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('conjugation form', () async {
      final form =
          await (db.select(db.conjugationForms)..where(
                (f) => f.lemmaId.equals(hablarLemmaId) & f.form.equals('hablo'),
              ))
              .getSingle();
      await enrolPresente(db, capture, hablarLemmaId);

      expect(
        () => db
            .into(db.learningUnits)
            .insert(
              LearningUnitsCompanion.insert(
                id: 'dup-form',
                kind: UnitKind.conjugationForm,
                conjugationFormId: Value(form.id),
                status: UnitStatus.active,
                createdAt: 0,
                updatedAt: 0,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('phrase, even when the first unit is soft-deleted', () async {
      await capture.softDelete('unit-removed-phrase');

      // `deleted_at` does NOT exempt a row from a unique index, which is
      // exactly why `_ensureUnit` revives a removed unit instead of inserting
      // past it.
      expect(
        () => db
            .into(db.learningUnits)
            .insert(
              LearningUnitsCompanion.insert(
                id: 'dup-phrase',
                kind: UnitKind.phrase,
                phraseId: const Value('phrase-removed'),
                status: UnitStatus.inbox,
                createdAt: 0,
                updatedAt: 0,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });
  });
}

Set<String> _headwordsOf(List<InboxEntry> entries) => {
  for (final entry in entries) entry.headword,
  for (final entry in entries) entry.gloss,
};

Set<String> _entryWords(List<VocabularyEntry> entries) => {
  for (final entry in entries) entry.headword,
};
