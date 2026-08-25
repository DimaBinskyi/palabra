import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/enrichment/enrichment_provider.dart';
import '../domain/text/text_fold.dart';
import '../domain/time/clock.dart';
import 'db/app_database.dart';
import 'db/tables.dart';
import 'queries.dart';

/// Writes captured words into the user database. **Write-only.**
///
/// This is where **copy-on-capture** happens: the reference rows a word needs
/// are copied out of the read-only bundle into the user DB, so every foreign key
/// stays inside one database and the user's data remains self-contained (which
/// is what keeps a later sync layer possible). The bundle itself is only ever a
/// lookup source. See `DATA_MODEL.md`, "Bundled <-> user database".
///
/// Two things it deliberately no longer does. It does not list the Inbox —
/// that is `TriageRepository`, which needs an id-list/hydrate split this class
/// has no business knowing about. And capturing a verb creates NO conjugation
/// units at all: reference `ConjugationForms` rows are copied here, because the
/// word card needs the paradigm the moment the word exists, but a form gets a
/// learning unit only when it is first practised — see [ensureUnitForForm].
///
/// The arithmetic is what settled it. A verb carries 123 forms across 25 tenses,
/// so copying reference rows for the bundle's 1479 verbs is the whole
/// 181617-row conjugation table, while creating units for all of them would be
/// as many cards nobody asked for. Reference data is cheap; a decision is not.
class CaptureRepository {
  CaptureRepository(this._db, {this.clock = const SystemClock()});

  final AppDatabase _db;

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;
  static const _uuid = Uuid();

  /// Captures the [sense] the user picked out of a dictionary hit.
  ///
  /// The whole lemma is copied — every sense, every conjugation form and every
  /// example sentence, not just the chosen sense — because the others belong on
  /// the word's reference card. Only the chosen sense becomes a [LearningUnit].
  Future<CaptureResult> captureSense({
    required LemmaEnrichment enrichment,
    required SenseEnrichment sense,
  }) {
    return _db.transaction(() async {
      final lemmaId = await _ensureLemma(enrichment);

      final localSense =
          await (_db.select(_db.senses)..where(
                (s) =>
                    s.lemmaId.equals(lemmaId) &
                    s.orderIndex.equals(sense.orderIndex),
              ))
              .getSingleOrNull();

      // Defensive: an existing lemma copied by an older build might not have
      // this sense. Add it rather than failing the capture.
      final senseId =
          localSense?.id ?? await _insertSense(lemmaId: lemmaId, sense: sense);

      final unit = await _ensureUnit(
        kind: UnitKind.sense,
        senseId: senseId,
        alreadyExists: (units) => units.senseId.equals(senseId),
      );

      return CaptureResult(
        learningUnitId: unit.id,
        lemmaId: lemmaId,
        senseId: senseId,
        wasAlreadyCaptured: unit.isExisting,
      );
    });
  }

  /// Captures a word the bundle does not know.
  ///
  /// A dictionary miss is a normal path, not a failure: the user supplies the
  /// translation and it is stored with [DataSource.user].
  Future<CaptureResult> captureManual({
    required String word,
    required String gloss,
    required String language,
  }) {
    return _db.transaction(() async {
      final enrichment = LemmaEnrichment(
        text: word.trim(),
        language: language,
        partOfSpeech: 'unknown',
        dataSource: DataSource.user,
        senses: [
          SenseEnrichment(
            gloss: gloss.trim(),
            orderIndex: 0,
            dataSource: DataSource.user,
          ),
        ],
      );

      final lemmaId = await _ensureLemma(enrichment);
      final localSense =
          await (_db.select(_db.senses)
                ..where((s) => s.lemmaId.equals(lemmaId))
                ..orderBy([(s) => OrderingTerm.asc(s.orderIndex)])
                ..limit(1))
              .getSingleOrNull();

      final senseId =
          localSense?.id ??
          await _insertSense(lemmaId: lemmaId, sense: enrichment.senses.first);

      final unit = await _ensureUnit(
        kind: UnitKind.sense,
        senseId: senseId,
        alreadyExists: (units) => units.senseId.equals(senseId),
      );

      return CaptureResult(
        learningUnitId: unit.id,
        lemmaId: lemmaId,
        senseId: senseId,
        wasAlreadyCaptured: unit.isExisting,
      );
    });
  }

  /// Copies the lemma (and its senses, examples and conjugation forms) if it is
  /// not already local, and returns the local id.
  ///
  /// Dedupes on `(language, text, part_of_speech)` — the same key the bundle
  /// and `DATA_MODEL.md` use — so re-capturing a word does not fork it.
  Future<String> _ensureLemma(LemmaEnrichment enrichment) async {
    final existing =
        await (_db.select(_db.lemmas)..where(
              (l) =>
                  l.word.equals(enrichment.text) &
                  l.language.equals(enrichment.language) &
                  l.partOfSpeech.equals(enrichment.partOfSpeech),
            ))
            .getSingleOrNull();
    if (existing != null) {
      await _fillMissingReference(existing, enrichment);
      return existing.id;
    }

    final now = _now();
    final lemmaId = _uuid.v4();

    await _db
        .into(_db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: lemmaId,
            word: enrichment.text,
            // Written on EVERY insert path. A row without it is invisible to
            // the dictionary search, silently and forever, because SQLite's
            // `lower()` is ASCII-only and cannot derive it in a query.
            wordFolded: Value(foldEs(enrichment.text)),
            language: enrichment.language,
            partOfSpeech: enrichment.partOfSpeech,
            gender: Value(enrichment.gender),
            ipa: Value(enrichment.ipa),
            frequencyRank: Value(enrichment.frequencyRank),
            level: Value(enrichment.level),
            freqGlobal: Value(enrichment.freqGlobal),
            dataSource: enrichment.dataSource,
            createdAt: now,
            updatedAt: now,
          ),
        );

    for (final sense in enrichment.senses) {
      await _insertSense(lemmaId: lemmaId, sense: sense);
    }

    for (final form in enrichment.conjugations) {
      await _db
          .into(_db.conjugationForms)
          .insert(
            ConjugationFormsCompanion.insert(
              id: _uuid.v4(),
              lemmaId: lemmaId,
              form: form.form,
              tense: form.tense,
              mood: form.mood,
              person: form.person,
              number: form.number,
              isIrregular: Value(form.isIrregular),
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    return lemmaId;
  }

  /// Backfills reference facts a previously-copied lemma predates.
  ///
  /// `gender` arrived with bundle v2, `level`/`freqGlobal` with v4 — same
  /// rule for all three: gender is one of the densest error classes for a
  /// Russian speaker, and a word's level/global rank is knowable the moment
  /// the bundle carries it, so a permanently-null column on a word the user
  /// captured first is exactly the wrong outcome. Only ever fills a NULL:
  /// this must not overwrite anything, and reference data the user has
  /// edited is marked [DataSource.user] and is not touched here at all.
  Future<void> _fillMissingReference(
    Lemma existing,
    LemmaEnrichment enrichment,
  ) async {
    if (existing.dataSource == DataSource.user) return;

    final fillGender = existing.gender == null && enrichment.gender != null;
    final fillLevel = existing.level == null && enrichment.level != null;
    final fillFreq =
        existing.freqGlobal == null && enrichment.freqGlobal != null;
    if (!fillGender && !fillLevel && !fillFreq) return;

    await (_db.update(
      _db.lemmas,
    )..where((l) => l.id.equals(existing.id))).write(
      LemmasCompanion(
        gender: fillGender ? Value(enrichment.gender) : const Value.absent(),
        level: fillLevel ? Value(enrichment.level) : const Value.absent(),
        freqGlobal: fillFreq
            ? Value(enrichment.freqGlobal)
            : const Value.absent(),
        updatedAt: Value(_now()),
      ),
    );
  }

  Future<String> _insertSense({
    required String lemmaId,
    required SenseEnrichment sense,
  }) async {
    final now = _now();
    final id = _uuid.v4();
    await _db
        .into(_db.senses)
        .insert(
          SensesCompanion.insert(
            id: id,
            lemmaId: lemmaId,
            gloss: sense.gloss,
            glossFolded: Value(foldRu(sense.gloss)),
            definition: Value(sense.definition),
            orderIndex: Value(sense.orderIndex),
            dataSource: sense.dataSource,
            createdAt: now,
            updatedAt: now,
          ),
        );

    // The missing leg of copy-on-capture until now: without these rows cloze is
    // impossible for every word the user ever catches, because no sentence is
    // ever invented and the bundle is the only place attested ones exist.
    for (final example in sense.examples) {
      await _db
          .into(_db.exampleSentences)
          .insert(
            ExampleSentencesCompanion.insert(
              id: _uuid.v4(),
              senseId: id,
              sentence: example.text,
              translation: Value(example.translation),
              // Copied verbatim. The offsets were computed at build time
              // against this exact string; recomputing them here would be a
              // second definition of "where the blank goes".
              blankStart: Value(example.blankStart),
              blankEnd: Value(example.blankEnd),
              attribution: Value(example.attribution),
              orderIndex: Value(example.orderIndex),
              dataSource: example.dataSource,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    return id;
  }

  /// Returns the unit on ONE conjugation form, creating it if there is none.
  ///
  /// This replaced `createConjugationUnits(lemmaId)`, which made a unit for
  /// every form of a verb at once. That was right for a bundle with six forms
  /// per verb and became indefensible at 123: it would have put a hundred cards
  /// in the deck the moment a verb was promoted, most of them tenses the user
  /// has not reached.
  ///
  /// So units are LAZY. A form gets one the first time it is actually asked, in
  /// the conjugation mode, which means the deck only ever contains forms the
  /// user has chosen to practise and `due_at` on such a unit means «when the
  /// conjugation mode should ask again» rather than «put this in tomorrow's
  /// session» — the ordinary queue filters them out entirely, see
  /// [isMeaningUnit].
  ///
  /// Directly [UnitStatus.active], never `inbox`: practising a form IS the
  /// decision, so routing it through a triage queue would ask a question the
  /// user has just answered. Idempotent — `_ensureUnit` revives a soft-deleted
  /// row in place rather than duplicating it, which is what the partial unique
  /// index on `conjugation_form_id` requires.
  Future<String> ensureUnitForForm(String formId, {int? dueAt}) async {
    final unit = await _ensureUnit(
      kind: UnitKind.conjugationForm,
      conjugationFormId: formId,
      status: UnitStatus.active,
      dueAt: dueAt,
      alreadyExists: (units) => units.conjugationFormId.equals(formId),
    );
    return unit.id;
  }

  /// Returns the unit on [senseId], creating an Inbox one if there is none.
  ///
  /// The word card's per-sense «в словарь» toggle needs this: the second and
  /// third meanings of a captured lemma are copied but unlearned, so there is
  /// no unit for `PromotionService` to promote until something makes one. It
  /// lands in the Inbox rather than active for the same reason capture does —
  /// promotion stays a separate, deliberate act.
  Future<String> ensureUnitForSense(String senseId) async {
    final unit = await _ensureUnit(
      kind: UnitKind.sense,
      senseId: senseId,
      alreadyExists: (units) => units.senseId.equals(senseId),
    );
    return unit.id;
  }

  /// Creates a learning unit unless one already targets the same thing.
  ///
  /// Capturing the same word twice should attach a second [Source] to the
  /// existing unit, never split its FSRS history across duplicates.
  ///
  /// The existence check deliberately ignores `deleted_at`, for two reasons
  /// that point the same way: the three partial unique indexes on the
  /// polymorphic target do NOT exempt soft-deleted rows, so inserting past one
  /// is a constraint violation rather than a duplicate; and a user who
  /// re-captures a word they once put away is asking for it back. So a dead
  /// unit is revived in place, keeping whatever review history it had.
  Future<_UnitRef> _ensureUnit({
    required UnitKind kind,
    required Expression<bool> Function($LearningUnitsTable) alreadyExists,
    String? senseId,
    String? phraseId,
    String? conjugationFormId,
    UnitStatus status = UnitStatus.inbox,
    int? dueAt,
  }) async {
    final existing = await (_db.select(
      _db.learningUnits,
    )..where(alreadyExists)).getSingleOrNull();
    if (existing != null) {
      if (existing.deletedAt != null) await restore(existing.id);
      return _UnitRef(existing.id, isExisting: true);
    }

    final now = _now();
    final id = _uuid.v4();
    await _db
        .into(_db.learningUnits)
        .insert(
          LearningUnitsCompanion.insert(
            id: id,
            kind: kind,
            senseId: Value(senseId),
            phraseId: Value(phraseId),
            conjugationFormId: Value(conjugationFormId),
            // Inbox by default, and `dueAt` stays null: nothing enters the
            // review rotation until the user promotes it. No forced daily
            // influx.
            status: status,
            dueAt: Value(dueAt),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return _UnitRef(id, isExisting: false);
  }

  /// Records where and when the word was met.
  ///
  /// [note] carries provenance a kind cannot: the level importer stamps every
  /// row it creates with its CEFR level, which is what `removeLevel` selects
  /// on and what the «Из каталога» filter's rows ultimately trace back to.
  Future<void> addSource({
    required String learningUnitId,
    required SourceKind kind,
    String? contextPhrase,
    String? placeName,
    String? note,
  }) async {
    final now = _now();
    await _db
        .into(_db.sources)
        .insert(
          SourcesCompanion.insert(
            id: _uuid.v4(),
            learningUnitId: learningUnitId,
            kind: kind,
            capturedAt: now,
            contextPhrase: Value(contextPhrase),
            placeName: Value(placeName),
            note: Value(note),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Adds a sentence the user wrote or met themselves.
  ///
  /// Appended at the end of the sense's `orderIndex` run, so several user
  /// sentences keep the order they were added in. Preferring the user's own
  /// wording is a CONSUMER's rule, keyed on `dataSource`, not a storage one —
  /// `orderIndex` means "which of several equally usable examples", and
  /// overloading it to also mean "whose" would make the two orderings
  /// impossible to express at once.
  Future<String> addUserExample({
    required String senseId,
    required String text,
    int? blankStart,
    int? blankEnd,
    String? translation,
  }) async {
    final now = _now();
    final id = _uuid.v4();

    // Deliberately counts REMOVED rows too. `orderIndex` is a position in a
    // list, and handing out one a soft-deleted row still holds would collide
    // the moment that row is restored — and, for senses, breaks the
    // `(lemma_id, order_index)` lookup capture uses to find an existing sense.
    final highest = _db.exampleSentences.orderIndex.max();
    final query = _db.selectOnly(_db.exampleSentences)
      ..addColumns([highest])
      ..where(_db.exampleSentences.senseId.equals(senseId));
    final nextIndex = ((await query.getSingle()).read(highest) ?? -1) + 1;

    await _db
        .into(_db.exampleSentences)
        .insert(
          ExampleSentencesCompanion.insert(
            id: id,
            senseId: senseId,
            sentence: text.trim(),
            translation: Value(translation),
            blankStart: Value(blankStart),
            blankEnd: Value(blankEnd),
            orderIndex: Value(nextIndex),
            dataSource: DataSource.user,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  /// The id of the live learning unit on [word]'s sense number [senseIndex],
  /// or null.
  ///
  /// The capture screen's "you already have this" check, and the seam a Share
  /// Sheet entry point will use to jump straight to a word card instead of
  /// re-capturing. [partOfSpeech] narrows the lookup to one row of the
  /// `(language, text, part_of_speech)` dedupe key; omitted, any part of speech
  /// matches and the OLDEST such unit wins — the one the user has had longest,
  /// which is the one they mean.
  Future<String?> findUnitForLemma({
    required String word,
    required String language,
    int senseIndex = 0,
    String? partOfSpeech,
  }) async {
    final query = _db.select(_db.learningUnits).join([
      innerJoin(_db.senses, _db.senses.id.equalsExp(_db.learningUnits.senseId)),
      innerJoin(_db.lemmas, _db.lemmas.id.equalsExp(_db.senses.lemmaId)),
    ]);

    var predicate =
        alive(_db.learningUnits) &
        alive(_db.senses) &
        alive(_db.lemmas) &
        _db.lemmas.word.equals(word.trim()) &
        _db.lemmas.language.equals(language) &
        _db.senses.orderIndex.equals(senseIndex);
    if (partOfSpeech != null) {
      predicate = predicate & _db.lemmas.partOfSpeech.equals(partOfSpeech);
    }

    query
      ..where(predicate)
      ..orderBy([OrderingTerm.asc(_db.learningUnits.createdAt)])
      ..limit(1);

    final row = await query.getSingleOrNull();
    return row?.readTable(_db.learningUnits).id;
  }

  /// «Отложить» — paused by the user: kept, findable, not scheduled.
  ///
  /// FSRS state is preserved untouched. `dueAt` is cleared because a suspended
  /// unit has no schedule to be late for; promotion re-derives one.
  Future<void> suspend(String unitId) async {
    await (_db.update(
      _db.learningUnits,
    )..where((u) => u.id.equals(unitId))).write(
      LearningUnitsCompanion(
        status: const Value(UnitStatus.suspended),
        dueAt: const Value(null),
        updatedAt: Value(_now()),
      ),
    );
  }

  /// «Убрать» — a soft delete.
  ///
  /// `status` is deliberately left ALONE. That is what makes [restore] exact
  /// with no extra column: a removed active word comes back to the Словарь and
  /// a removed inbox word comes back to the Инбокс, because the status it had
  /// is still written down.
  Future<void> softDelete(String unitId) async {
    final now = _now();
    await (_db.update(
      _db.learningUnits,
    )..where((u) => u.id.equals(unitId))).write(
      LearningUnitsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  /// «Вернуть» — the inverse of [softDelete].
  Future<void> restore(String unitId) async {
    await (_db.update(
      _db.learningUnits,
    )..where((u) => u.id.equals(unitId))).write(
      LearningUnitsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(_now()),
      ),
    );
  }

  int _now() => clock.nowMs();
}

/// Outcome of a capture, so the UI can say what actually happened.
class CaptureResult {
  const CaptureResult({
    required this.learningUnitId,
    required this.lemmaId,
    required this.senseId,
    required this.wasAlreadyCaptured,
  });

  final String learningUnitId;

  /// The local lemma, so the caller can open the word card without a lookup.
  final String lemmaId;

  /// The sense that became the learning unit.
  final String senseId;

  /// True when the word was already in the Inbox or Dictionary.
  final bool wasAlreadyCaptured;
}

class _UnitRef {
  const _UnitRef(this.id, {required this.isExisting});
  final String id;
  final bool isExisting;
}
