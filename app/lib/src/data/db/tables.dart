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

/// How a word entered the app — the provenance that powers "emotional
/// return". `catalogLevel` (v4) marks words the CEFR level feed introduced;
/// the level code itself travels in `Sources.note`.
enum SourceKind {
  manual,

  /// Written by no code; kept for schema stability.
  lesson,

  photo,
  conversation,
  chat,
  topic,
  pdfImport,
  catalogLevel,
}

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
@TableIndex.sql('CREATE INDEX idx_lemmas_folded ON lemmas (word_folded)')
class Lemmas extends Table with SyncReadyTable {
  // Named `word` in Dart because a getter called `text` would shadow drift's
  // own `text()` column builder. `.named()` keeps the SQL column as `text`.
  //
  // That SQL name has a cost worth knowing before the next schema change:
  // `drift_dev schema generate` emits `GeneratedColumn<String> get text` inside
  // a `Table` subclass for it, which does not compile. Migration tests are
  // therefore written against hand-written v1 DDL — see `migration_test.dart`.
  TextColumn get word => text().named('text')();

  /// [word] through `foldEs` — lowercased, accents stripped, `ñ` preserved.
  ///
  /// A stored column rather than an expression because SQLite's `lower()` is
  /// ASCII-only: it cannot turn `Está` into `esta`, so search would silently
  /// miss every accented headword. Written on insert and re-derived by the
  /// migration; never edited by hand.
  TextColumn get wordFolded => text().withDefault(const Constant(''))();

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

  /// CEFR level (`A1`..`C2`) copied from the bundle; null for a word the
  /// bundle has never heard of (a user's own capture the dictionary
  /// missed). **v4.**
  TextColumn get level => text().nullable()();

  /// Global corpus frequency, 1 = most frequent in the subtitle corpus.
  ///
  /// Lives NEXT TO [frequencyRank] rather than replacing it: this is the key
  /// every sort, tiebreak, rank label and distractor window reads — the
  /// bundle-side browser order and the distractor pool included.
  /// [frequencyRank] is retired data: it stays in the schema (CC BY-SA change
  /// notice, schema stability) but drives nothing and renders nowhere. **v4.**
  IntColumn get freqGlobal => integer().nullable()();

  TextColumn get dataSource => textEnum<DataSource>()();

  @override
  List<String> get customConstraints => [
    // The dedupe key: re-capturing a word must find this row, not fork it.
    'UNIQUE (language, text, part_of_speech)',
  ];
}

/// One meaning of a lemma. This — not the lemma — is what gets learned.
@TableIndex.sql('CREATE INDEX idx_senses_folded ON senses (gloss_folded)')
class Senses extends Table with SyncReadyTable {
  TextColumn get lemmaId => text().references(Lemmas, #id)();
  TextColumn get gloss => text()();

  /// [gloss] through `foldRu` — lowercased, `ё` folded to `е`.
  ///
  /// Same reason as [Lemmas.wordFolded]: `lower('Счёт')` is `Счёт` in SQLite, so
  /// a Russian-side search without this column matches nothing a user types in
  /// lower case.
  TextColumn get glossFolded => text().withDefault(const Constant(''))();

  /// What the bundle shipped, kept when the user edits [gloss].
  ///
  /// Null means the gloss is untouched. Editing a translation is normal — the
  /// user's own wording is the one that recalls the word — but the dictionary
  /// reading is what the attribution and any future re-import need, and once
  /// overwritten it cannot be recovered from anywhere.
  TextColumn get originalGloss => text().nullable()();

  TextColumn get definition => text().nullable()();
  TextColumn get register => text().nullable()();
  IntColumn get orderIndex => integer().withDefault(const Constant(0))();
  TextColumn get dataSource => textEnum<DataSource>()();
}

/// An example sentence for a sense. What makes a cloze exercise possible.
///
/// Bundle v2 ships 512 of these, harvested from Wiktextract, 352 with a usable
/// blank. They are copied on capture like every other reference row, and the
/// user's own captured context phrases add to them over time. No sentence is
/// ever invented: a generated filler would need a runtime LLM, which this app
/// does not have and will not get.
class ExampleSentences extends Table with SyncReadyTable {
  TextColumn get senseId => text().references(Senses, #id)();
  TextColumn get sentence => text().named('text')();
  TextColumn get translation => text().nullable()();

  /// Character offset of the target word inside [sentence], inclusive.
  ///
  /// Null when the pipeline could not locate the form — such a sentence still
  /// reads fine on the word card, it just cannot become a cloze.
  IntColumn get blankStart => integer().nullable()();

  /// Character offset one past the target word, exclusive.
  IntColumn get blankEnd => integer().nullable()();

  /// The citation the CC BY-SA licence obliges us to carry, verbatim.
  TextColumn get attribution => text().nullable()();

  /// Which example a cloze picks when a sense has several.
  IntColumn get orderIndex => integer().withDefault(const Constant(0))();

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
///
/// The three partial unique indexes are the other half of that guarantee: the
/// `CHECK`s say *which* FK is set, these say a target can be pointed at only
/// once. Without them a second capture of the same word forks its FSRS history
/// in two, and neither copy is right. `DATA_MODEL.md` has specified them since
/// the first draft; they were never implemented until schema v2.
@TableIndex.sql(
  'CREATE UNIQUE INDEX idx_units_sense ON learning_units (sense_id) '
  'WHERE sense_id IS NOT NULL',
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX idx_units_phrase ON learning_units (phrase_id) '
  'WHERE phrase_id IS NOT NULL',
)
@TableIndex.sql(
  'CREATE UNIQUE INDEX idx_units_conjugation_form ON learning_units '
  '(conjugation_form_id) WHERE conjugation_form_id IS NOT NULL',
)
// The two queue indexes are partial on `deleted_at IS NULL` so they match the
// shape of every predicate in `queries.dart` — a full index would still be
// scanned for soft-deleted rows the queue can never return.
@TableIndex.sql(
  'CREATE INDEX idx_units_status_due ON learning_units (status, due_at) '
  'WHERE deleted_at IS NULL',
)
@TableIndex.sql(
  'CREATE INDEX idx_units_fresh ON learning_units (status, fsrs_state, due_at) '
  'WHERE deleted_at IS NULL',
)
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

  /// Index into the learning / relearning step ladder, null outside those states.
  ///
  /// Not derivable from anything else, which is why it is a column: step 0 and
  /// step 1 schedule 1 minute and 10 minutes apart, and `Good` on the *last*
  /// step is what graduates a unit to `review`. Reconstructing it from
  /// `ReviewLogs` after a restart would mean replaying the whole history.
  IntColumn get fsrsStep => integer().nullable()();

  /// Number of **scheduled** reviews — `COUNT(ReviewLogs WHERE new_stability IS
  /// NOT NULL)` for this unit, Again included.
  ///
  /// Deliberately not the count of all logs: a same-session re-exposure after a
  /// wrong answer writes a log with `newStability: null` and does not call FSRS,
  /// so counting it would inflate `reps` for exactly the words the user is
  /// failing. Nor is it "successful reviews", as `DATA_MODEL.md` first said —
  /// FSRS counts every scheduling event.
  IntColumn get reps => integer().withDefault(const Constant(0))();

  /// How many times a unit already in `review` state was graded Again.
  ///
  /// Only that transition counts. Failing a card that is still in `learning`
  /// means it was never learned, not that it was forgotten, and counting it
  /// would flag half the deck as leeches in the first week.
  IntColumn get lapses => integer().withDefault(const Constant(0))();

  /// Non-null ⇒ flagged as a leech; the value is [lapses] at the moment of
  /// flagging.
  ///
  /// Storing the count rather than a bare boolean is what makes the anti-nag
  /// refractory possible: after a user dismisses the suggestion, the unit is
  /// only raised again once it has lapsed four *more* times. A boolean could
  /// only ever ask once, or ask every single time.
  IntColumn get leechFlaggedAtLapses => integer().nullable()();

  IntColumn get lastReviewedAt => integer().nullable()();

  /// When this next surfaces in Daily Review. Null while in the Inbox — that is
  /// what keeps triage out of the SRS rotation.
  ///
  /// Two readings, by [fsrsState]. For `learning` / `relearning` it is an exact
  /// instant and minutes matter. For `review` it is snapped to the day cutoff.
  /// For `fresh` it is a **queue position, not a schedule**: the introduction
  /// scheduler spreads promoted units over future days with it, and any code
  /// that re-paces introductions may rewrite it freely — nothing has been
  /// learned yet, so there is no schedule to corrupt.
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
@TableIndex.sql('CREATE INDEX idx_sources_unit ON sources (learning_unit_id)')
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

  /// Whether the first-run screen has been shown.
  ///
  /// Renamed from `seedImported` in schema v2: it never meant "the seed is
  /// imported" — a user who picked «пока ничего» also has it set, and so does
  /// one who enabled a level or two, the moment those levels' words land in
  /// the Инбокс.
  BoolColumn get onboardingSeen =>
      boolean().withDefault(const Constant(false))();

  /// Dead since the textbook import was removed, kept because dropping a
  /// column rewrites the table.
  ///
  /// It let a later import top up rather than duplicate — the old 500-word
  /// slice, then the rest of the 2920-word bundle. Nothing reads or writes
  /// this now that the level import fills a whole level in one pass.
  IntColumn get seedImportedRank => integer().withDefault(const Constant(0))();

  /// How many units may be *introduced* per review day.
  ///
  /// One of two independent pacing knobs. This one is what stops bulk-promoting
  /// 500 words from putting 500 cards on one morning.
  IntColumn get dailyNewUnitLimit =>
      integer().withDefault(const Constant(10))();

  /// How many review-state units may appear in one session.
  ///
  /// The other knob. Without it, three weeks away produces «412 просрочено» —
  /// the guilt mechanic the brief forbids. The overdue count is never shown.
  IntColumn get dailyReviewLimit => integer().withDefault(const Constant(40))();

  /// Local hour at which one review day becomes the next.
  ///
  /// 04:00 rather than midnight so a 01:30 session still belongs to the evening
  /// it started in, which is how humans experience a late night.
  IntColumn get dayCutoffHour => integer().withDefault(const Constant(4))();

  /// Lapses before a unit is offered as a leech.
  IntColumn get leechThreshold => integer().withDefault(const Constant(6))();

  /// FSRS target retention. Stored, deliberately not exposed in Settings.
  ///
  /// It is a real tuning knob with a real effect on workload, and it is also the
  /// one setting a user can quietly wreck their schedule with. Keeping the
  /// column means changing it later is a UI decision, not a migration.
  RealColumn get desiredRetention => real().withDefault(const Constant(0.9))();

  /// Dead since v3, kept because dropping a column rewrites the table.
  ///
  /// It gated the promotion cascade — «promoting a verb also creates its six
  /// presente units» — and there is no cascade any more: conjugation units are
  /// created lazily by the conjugation mode. Nothing reads this.
  BoolColumn get autoConjugationOnPromote =>
      boolean().withDefault(const Constant(true))();

  /// Which tenses the conjugation mode drills, as comma-separated
  /// `ConjugationTense` names. **v3.**
  ///
  /// Empty means "the user has never chosen", which resolves to
  /// `ConjugationDrillFilter.defaults()` at read time rather than being
  /// pre-filled here. That indirection is the point: it lets a later release
  /// change which tenses count as core and have that reach every user who never
  /// opened the picker, instead of freezing today's answer into their database.
  TextColumn get conjugationTenses => text().withDefault(const Constant(''))();

  /// Restrict the conjugation drill to forms that deviate from the pattern.
  /// **v3.**
  BoolColumn get conjugationIrregularOnly =>
      boolean().withDefault(const Constant(false))();

  /// When the user last exported a backup, ms epoch. Null = never.
  ///
  /// Shown next to the export button: with no server and no sync, the date of
  /// the last copy is the single most honest number the app can display.
  IntColumn get lastExportAt => integer().nullable()();

  /// Catalog levels feeding the introduction queue, as comma-separated
  /// CEFR codes (`'A1,B1'`). Empty means none — the default, and the state
  /// every pre-v4 user migrates into: nothing flows until the user enables
  /// a level, which is the decision that replaces Inbox triage for catalog
  /// words. **v4.**
  TextColumn get enabledLevels => text().withDefault(const Constant(''))();
}

/// Bundle lemmas the user marked «я это уже знаю».
///
/// Keyed by `language|text|part_of_speech` — the bundle's own dedupe key —
/// rather than by a foreign key, because the row being dismissed lives in the
/// read-only bundle and was never copied into this database. Dismissing is not
/// deleting: the browser hides it, capture still finds it.
class DismissedLemmas extends Table {
  TextColumn get lemmaKey => text()();
  IntColumn get dismissedAt => integer()();

  @override
  Set<Column> get primaryKey => {lemmaKey};
}

/// Retired. Nothing reads or writes this table since level imports began
/// filling the Инбокс whole; it stays because dropping a table is a
/// migration this schema does not otherwise need.
class LevelImportCursors extends Table {
  TextColumn get level => text()();
  IntColumn get importedFreqGlobal =>
      integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {level};
}
