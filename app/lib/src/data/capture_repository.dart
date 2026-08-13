import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../domain/enrichment/enrichment_provider.dart';
import 'db/app_database.dart';
import 'db/tables.dart';

/// Writes captured words into the user database.
///
/// This is where **copy-on-capture** happens: the reference rows a word needs
/// are copied out of the read-only bundle into the user DB, so every foreign key
/// stays inside one database and the user's data remains self-contained (which
/// is what keeps a later sync layer possible). The bundle itself is only ever a
/// lookup source. See `DATA_MODEL.md`, "Bundled <-> user database".
class CaptureRepository {
  CaptureRepository(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  /// Captures the [sense] the user picked out of a dictionary hit.
  ///
  /// The whole lemma is copied — every sense, not just the chosen one — because
  /// the others belong on the word's reference card. Only the chosen sense
  /// becomes a [LearningUnit].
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

      final conjugationUnits = enrichment.isVerb
          ? await _ensureConjugationUnits(lemmaId)
          : 0;

      return CaptureResult(
        learningUnitId: unit.id,
        wasAlreadyCaptured: unit.isExisting,
        conjugationUnitsCreated: conjugationUnits,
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
        wasAlreadyCaptured: unit.isExisting,
        conjugationUnitsCreated: 0,
      );
    });
  }

  /// Copies the lemma (and its senses and conjugation forms) if it is not
  /// already local, and returns the local id.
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
    if (existing != null) return existing.id;

    final now = _now();
    final lemmaId = _uuid.v4();

    await _db
        .into(_db.lemmas)
        .insert(
          LemmasCompanion.insert(
            id: lemmaId,
            word: enrichment.text,
            language: enrichment.language,
            partOfSpeech: enrichment.partOfSpeech,
            ipa: Value(enrichment.ipa),
            frequencyRank: Value(enrichment.frequencyRank),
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
            definition: Value(sense.definition),
            orderIndex: Value(sense.orderIndex),
            dataSource: sense.dataSource,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  /// Auto-creates a learning unit per conjugation form of the verb.
  ///
  /// Per the 2026-06-26 decision, forms are not hand-picked. They enter as
  /// `inbox` like everything else, so promoting the verb is still one deliberate
  /// act rather than six forms silently joining the review deck.
  Future<int> _ensureConjugationUnits(String lemmaId) async {
    final forms = await (_db.select(
      _db.conjugationForms,
    )..where((f) => f.lemmaId.equals(lemmaId))).get();

    var created = 0;
    for (final form in forms) {
      final unit = await _ensureUnit(
        kind: UnitKind.conjugationForm,
        conjugationFormId: form.id,
        alreadyExists: (units) => units.conjugationFormId.equals(form.id),
      );
      if (!unit.isExisting) created++;
    }
    return created;
  }

  /// Creates a learning unit unless one already targets the same thing.
  ///
  /// Capturing the same word twice should attach a second [Source] to the
  /// existing unit, never split its FSRS history across duplicates.
  Future<_UnitRef> _ensureUnit({
    required UnitKind kind,
    required Expression<bool> Function($LearningUnitsTable) alreadyExists,
    String? senseId,
    String? phraseId,
    String? conjugationFormId,
  }) async {
    final existing = await (_db.select(
      _db.learningUnits,
    )..where(alreadyExists)).getSingleOrNull();
    if (existing != null) return _UnitRef(existing.id, isExisting: true);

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
            // Inbox, and `dueAt` stays null: nothing enters the review rotation
            // until the user promotes it. No forced daily influx.
            status: UnitStatus.inbox,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return _UnitRef(id, isExisting: false);
  }

  /// Records where and when the word was met.
  Future<void> addSource({
    required String learningUnitId,
    required SourceKind kind,
    String? contextPhrase,
    String? placeName,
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
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Everything currently awaiting triage, newest first.
  Future<List<InboxEntry>> inbox({int limit = 100}) async {
    final query = _db.select(_db.learningUnits).join([
      leftOuterJoin(_db.senses, _db.senses.id.equalsExp(_db.learningUnits.senseId)),
      leftOuterJoin(_db.lemmas, _db.lemmas.id.equalsExp(_db.senses.lemmaId)),
    ])
      ..where(
        _db.learningUnits.status.equalsValue(UnitStatus.inbox) &
            _db.learningUnits.kind.equalsValue(UnitKind.sense) &
            _db.learningUnits.deletedAt.isNull(),
      )
      // Millisecond timestamps tie when several words are captured in quick
      // succession, so insertion order breaks the tie and "newest first" stays
      // deterministic.
      ..orderBy([
        OrderingTerm.desc(_db.learningUnits.createdAt),
        OrderingTerm.desc(_db.learningUnits.rowId),
      ])
      ..limit(limit);

    return [
      for (final row in await query.get())
        InboxEntry(
          unitId: row.readTable(_db.learningUnits).id,
          word: row.readTableOrNull(_db.lemmas)?.word ?? '?',
          gloss: row.readTableOrNull(_db.senses)?.gloss ?? '',
        ),
    ];
  }

  static int _now() => DateTime.now().millisecondsSinceEpoch;
}

/// Outcome of a capture, so the UI can say what actually happened.
class CaptureResult {
  const CaptureResult({
    required this.learningUnitId,
    required this.wasAlreadyCaptured,
    required this.conjugationUnitsCreated,
  });

  final String learningUnitId;

  /// True when the word was already in the Inbox or Dictionary.
  final bool wasAlreadyCaptured;

  /// How many `presente` forms were auto-added alongside a verb.
  final int conjugationUnitsCreated;
}

/// A word awaiting triage.
class InboxEntry {
  const InboxEntry({
    required this.unitId,
    required this.word,
    required this.gloss,
  });

  final String unitId;
  final String word;
  final String gloss;
}

class _UnitRef {
  const _UnitRef(this.id, {required this.isExisting});
  final String id;
  final bool isExisting;
}
