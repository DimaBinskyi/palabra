import 'package:drift/drift.dart';

/// Drift schema for the **user** database — the only database Palabra writes to.
///
/// Mirrors `docs/DATA_MODEL.md`. The read-only bundled dictionary is a separate
/// SQLite file with its own (smaller) schema; reference rows are *copied* out of
/// it into these tables on capture. See `BundledDictionary`.

/// Where a piece of reference data came from.
///
/// Matters beyond bookkeeping: `openData` rows are Wiktionary-derived and carry
/// CC BY-SA obligations, so the attribution screen needs to know they are present.
enum DataSource { openData, aiFilled, user }

/// Which of the three learnable things a [LearningUnits] row points at.
enum UnitKind { sense, phrase, conjugationForm }

/// Inbox -> Dictionary lifecycle. Only `active` units are ever scheduled.
enum UnitStatus { inbox, active, suspended }

/// FSRS memory state. `fresh` is FSRS's "new" — renamed because `new` is a
/// reserved word in Dart.
enum FsrsState { fresh, learning, review, relearning }

/// FSRS grade. Derived from the answer, never self-rated (decision 2026-07-10).
enum ReviewGrade { again, hard, good, easy }

/// The exercise a review was delivered as. Stored so the grade-derivation
/// thresholds can be retuned later against real history.
enum ExerciseType {
  mcRecognition,
  mcProduction,
  typedProduction,
  cloze,
  listening,
  conjugationDrill,
}

/// How a word entered the app — the provenance that powers "emotional return".
enum SourceKind { manual, lesson, photo, conversation, chat, topic, pdfImport }

/// Columns every table carries, per the conventions in `DATA_MODEL.md`.
///
/// Client-side UUID primary keys, `updatedAt` and soft deletes are what keep a
/// future sync layer possible without a schema rewrite. No sync is built now.
mixin SyncReadyTable on Table {
  TextColumn get id => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A dictionary headword.
///
/// `partOfSpeech` is deliberately free text, not an enum: the bundle inherits
/// Wiktionary's tagging, which is open-ended and can be multi-valued
/// (`adj|noun`). Forcing a closed enum here would mean discarding real data.
class Lemmas extends Table with SyncReadyTable {
  // Named `word` in Dart because a getter called `text` would shadow drift's
  // own `text()` column builder. `.named()` keeps the SQL column as `text`.
  TextColumn get word => text().named('text')();
  TextColumn get language => text()();
  TextColumn get partOfSpeech => text()();
  TextColumn get gender => text().nullable()();
  TextColumn get ipa => text().nullable()();

  /// Corpus frequency, 1 = most frequent.
  ///
  /// Note the deviation from `DATA_MODEL.md`, which places `frequency_rank` on
  /// Sense: the bundle's frequency is computed per lemma from the A1/A2
  /// textbooks, and no per-sense frequency data exists to put there. Kept where
  /// the real data lives rather than modelled where it cannot be filled.
  IntColumn get frequencyRank => integer().nullable()();

  TextColumn get dataSource => textEnum<DataSource>()();

  @override
  List<String> get customConstraints => [
    // The dedupe key: re-capturing a word must find this row, not fork it.
    'UNIQUE (language, text, part_of_speech)',
  ];
}

/// One meaning of a lemma. This — not the lemma — is what gets learned.
class Senses extends Table with SyncReadyTable {
  TextColumn get lemmaId => text().references(Lemmas, #id)();
  TextColumn get gloss => text()();
  TextColumn get definition => text().nullable()();
  TextColumn get register => text().nullable()();
  IntColumn get orderIndex => integer().withDefault(const Constant(0))();
  TextColumn get dataSource => textEnum<DataSource>()();
}

/// An example sentence for a sense. Required for cloze exercises.
///
/// The current bundle ships none — Wiktextract examples were not harvested — so
/// this stays empty until either the pipeline adds them or the user does.
class ExampleSentences extends Table with SyncReadyTable {
  TextColumn get senseId => text().references(Senses, #id)();
  TextColumn get sentence => text().named('text')();
  TextColumn get translation => text().nullable()();
  TextColumn get dataSource => textEnum<DataSource>()();
}

/// A multi-word expression that is not any single lemma's sense.
class Phrases extends Table with SyncReadyTable {
  TextColumn get phrase => text().named('text')();
  TextColumn get language => text()();
  TextColumn get translation => text()();
  TextColumn get headLemmaId => text().nullable().references(Lemmas, #id)();
  TextColumn get note => text().nullable()();
  TextColumn get dataSource => textEnum<DataSource>()();
}

/// A single inflected verb form, generated algorithmically at dev time.
///
/// MVP ships `presente` indicative only (6 forms/verb) — auto-promoting every
/// tense would flood the deck (decision 2026-06-26).
class ConjugationForms extends Table with SyncReadyTable {
  TextColumn get lemmaId => text().references(Lemmas, #id)();
  TextColumn get form => text()();
  TextColumn get tense => text()();
  TextColumn get mood => text()();

  /// 1, 2 or 3.
  IntColumn get person => integer()();

  /// `sg` or `pl`, matching the bundle's encoding.
  TextColumn get number => text()();

  BoolColumn get isIrregular => boolean().withDefault(const Constant(false))();
}

/// The polymorphic heart of the model: the thing that enters FSRS.
///
/// Exactly one of the three target FKs is set, selected by [kind]. Lemmas and
/// senses the user never picks just sit in the reference card, unscheduled.
class LearningUnits extends Table with SyncReadyTable {
  TextColumn get kind => textEnum<UnitKind>()();
  TextColumn get senseId => text().nullable().references(Senses, #id)();
  TextColumn get phraseId => text().nullable().references(Phrases, #id)();
  TextColumn get conjugationFormId =>
      text().nullable().references(ConjugationForms, #id)();

  TextColumn get status => textEnum<UnitStatus>()();

  // --- FSRS memory state (one independent schedule per unit) ---
  RealColumn get fsrsStability => real().withDefault(const Constant(0))();
  RealColumn get fsrsDifficulty => real().withDefault(const Constant(0))();
  TextColumn get fsrsState =>
      textEnum<FsrsState>().withDefault(const Constant('fresh'))();
  IntColumn get reps => integer().withDefault(const Constant(0))();
  IntColumn get lapses => integer().withDefault(const Constant(0))();
  IntColumn get lastReviewedAt => integer().nullable()();

  /// When this next surfaces in Daily Review. Null while in the Inbox — that is
  /// what keeps triage out of the SRS rotation.
  IntColumn get dueAt => integer().nullable()();

  @override
  List<String> get customConstraints => [
    // Exactly the FK matching `kind` is set, and the other two are not.
    "CHECK ((kind = 'sense') = (sense_id IS NOT NULL))",
    "CHECK ((kind = 'phrase') = (phrase_id IS NOT NULL))",
    "CHECK ((kind = 'conjugationForm') = (conjugation_form_id IS NOT NULL))",
  ];
}

/// Where and when a word was met. Several per unit — you meet a word more than once.
class Sources extends Table with SyncReadyTable {
  TextColumn get learningUnitId => text().references(LearningUnits, #id)();
  TextColumn get kind => textEnum<SourceKind>()();
  IntColumn get capturedAt => integer()();

  RealColumn get latitude => real().nullable()();
  RealColumn get longitude => real().nullable()();
  TextColumn get placeName => text().nullable()();
  TextColumn get contextPhrase => text().nullable()();

  /// Relative path — media is never stored as a blob in the DB.
  TextColumn get audioPath => text().nullable()();
  IntColumn get audioClipStartMs => integer().nullable()();
  IntColumn get audioClipEndMs => integer().nullable()();
  TextColumn get photoPath => text().nullable()();

  TextColumn get moodEmoji => text().nullable()();
  TextColumn get note => text().nullable()();
}

/// Append-only review history. Feeds FSRS now, parameter optimisation later.
class ReviewLogs extends Table with SyncReadyTable {
  TextColumn get learningUnitId => text().references(LearningUnits, #id)();
  IntColumn get reviewedAt => integer()();
  TextColumn get grade => textEnum<ReviewGrade>()();

  RealColumn get prevStability => real().nullable()();
  RealColumn get newStability => real().nullable()();
  RealColumn get prevDifficulty => real().nullable()();
  RealColumn get newDifficulty => real().nullable()();
  RealColumn get elapsedDays => real().nullable()();
  RealColumn get scheduledDays => real().nullable()();

  IntColumn get durationMs => integer().nullable()();

  /// Raw signal kept alongside the derived [grade] so the correct/fast ->
  /// Good/Hard/Again thresholds can be retuned without having lost the evidence.
  TextColumn get exerciseType => textEnum<ExerciseType>()();
  BoolColumn get isCorrect => boolean()();
}

/// Single-row user preferences.
class AppSettings extends Table with SyncReadyTable {
  /// Which exercise type to drill. Null means **mix mode**, the default.
  TextColumn get reviewExerciseType => textEnum<ExerciseType>().nullable()();

  /// Whether the one-time load of `seed_inbox.tsv` has already run.
  BoolColumn get seedImported => boolean().withDefault(const Constant(false))();
}
