/// What a review question IS, once the engine has decided how to ask it.
///
/// Six shapes, one per [ExerciseType]. Every one of them is a plain value:
/// building an exercise reads the database not at all, calls no clock and
/// consumes only the [Random] the builder hands it, so the same unit, session
/// seed and question index always produce the same screen. That determinism is
/// not academic — a widget rebuild mid-question must not reshuffle the options
/// under the user's finger.
///
/// The one thing this file deliberately does NOT hold is user-facing Russian
/// copy. Prompt labels, the «_____» blank and the feedback lines live in
/// `l10n/app_ru.arb`; what is here is the Spanish, the glosses and the
/// structure.
library;

import 'package:flutter/foundation.dart' show immutable;

import '../../data/db/tables.dart';
import '../enrichment/enrichment_provider.dart' show ConjugationEnrichment;
import '../srs/answer_match.dart';
import '../srs/fsrs_memory.dart';

/// How well a unit is known, which is what decides HOW it is asked.
///
/// Four buckets rather than a continuous function of stability because the
/// weight table is a product decision that has to be readable: «at `introduce`
/// this unit is 60% recognition» is a sentence someone can disagree with, and
/// `weight = f(stability)` is not.
///
/// Difficulty grows WITHIN a type by stage — cloze becomes typed at [master],
/// the conjugation drill becomes typed at [consolidate] — rather than by adding
/// enum values, so `ReviewLogs.exercise_type` stays comparable across the whole
/// review history and no migration is needed for a distinction that is really a
/// delivery detail.
enum ExerciseStage {
  /// Never scheduled. The user is meeting this for the first time.
  introduce,

  /// On the step ladder, or a memory too young to have survived a night.
  consolidate,

  /// Holds for a week or more.
  strengthen,

  /// Holds for a month or more.
  master;

  /// Stability at which [consolidate] becomes [strengthen], in days.
  static const double strengthenStabilityDays = 7;

  /// Stability at which [strengthen] becomes [master], in days.
  static const double masterStabilityDays = 30;

  /// The stage of a unit in the given FSRS state.
  ///
  /// `reps == 0` wins over everything: a unit that has never been scheduled is
  /// being introduced no matter what state column says, and asking a user to
  /// TYPE a word they have not yet seen is the fastest way to make a review
  /// session feel like an exam.
  static ExerciseStage stageOf({
    required FsrsState state,
    required int reps,
    double? stability,
  }) {
    if (reps == 0 || state == FsrsState.fresh) return ExerciseStage.introduce;

    // Learning and relearning are minute-scale states: whatever the stored
    // stability says, the user is either meeting this today or has just failed
    // it, and neither is a moment to raise the difficulty.
    if (state == FsrsState.learning || state == FsrsState.relearning) {
      return ExerciseStage.consolidate;
    }

    final days = stability ?? 0;
    if (days < strengthenStabilityDays) return ExerciseStage.consolidate;
    if (days < masterStabilityDays) return ExerciseStage.strengthen;
    return ExerciseStage.master;
  }

  /// The stage of a unit whose memory has already been read off its row.
  static ExerciseStage forMemory(FsrsMemory memory) => stageOf(
    state: memory.state,
    reps: memory.reps,
    stability: memory.stability,
  );
}

/// Whether the user picks an option or types the answer.
///
/// A property of the DELIVERY, not of the type — which is exactly why it is a
/// separate enum and not four more [ExerciseType] values.
enum ExerciseInput { choice, typed }

/// One multiple-choice option.
///
/// [key] is a stable identifier of the option's CONTENT — a bundle sense id, a
/// bundle lemma id, a local sense/lemma/conjugation-form id — never its
/// position. It is what `ReviewLogs` records through `AnswerOutcome.chosenKey`,
/// so a wrong choice stays interpretable years after the shuffle that produced
/// it is gone. Keys from the bundle (`lem_00042_s0`) and from the user database
/// (a UUID) share this field and cannot collide; nothing ever parses one, they
/// are only ever compared with [Exercise.correctKey].
@immutable
class McOption {
  const McOption({required this.text, required this.key});

  /// Exactly what is rendered. Already through `GlossText.display` when it is a
  /// Russian gloss, with the SAME caps as every other option including the
  /// correct one — option length is otherwise a free tell.
  final String text;

  final String key;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is McOption && other.text == text && other.key == key;

  @override
  int get hashCode => Object.hash(text, key);

  @override
  String toString() => 'McOption("$text", $key)';
}

/// What counts as a correct typed answer.
///
/// More than one string is normal: «делать, производить» is two words a user
/// could legitimately answer a ru→es card with, and a cloze on a sentence that
/// contains the target twice still has one surface form but several spellings
/// once accents are folded — [judge] takes the BEST verdict across all of them.
@immutable
class AcceptedAnswers {
  const AcceptedAnswers({
    required this.exact,
    this.allowTypo = true,
    this.promptGloss,
  }) : assert(exact.length > 0, 'an exercise with no answer cannot be graded');

  /// Accepted surface forms, best first. [primary] is the one shown as «the»
  /// correct answer in feedback.
  final List<String> exact;

  /// Whether a one-edit miss may be forgiven as [AnswerMatch.typo].
  ///
  /// False for the conjugation drill, and only there. The whole content of a
  /// drill is the three or four characters at the end of the word, so a
  /// one-edit tolerance forgives precisely the thing being tested. This is a
  /// choice about which TIER is offered, not about what a tolerated miss is
  /// worth — `accentOnly` still grades Hard everywhere, per the locked
  /// tolerance rule.
  final bool allowTypo;

  /// The Russian gloss the user was shown, when there was one.
  ///
  /// Feeds `AnswerMatcher`'s synonym tier, which cannot fire without something
  /// to be a synonym *of*. Null for a cloze or a drill: the prompt there is a
  /// sentence or a grammatical slot, and «тоже верно» has no meaning.
  final String? promptGloss;

  String get primary => exact.first;

  /// Characters in the expected answer, for the grader's per-character time
  /// allowance.
  int get expectedLength => primary.length;

  /// The closest verdict any accepted answer yields.
  ///
  /// [matcher] arrives from the caller because both of its data-backed
  /// judgements (is this typed string itself a real Spanish word; what else
  /// means what the prompt means) need the bundle, which this value type must
  /// not know about. The default matcher simply has neither, which makes the
  /// typo guard and the synonym tier inert rather than wrong.
  AnswerMatch judge(
    String typed, {
    AnswerMatcher matcher = const AnswerMatcher(),
  }) {
    var best = AnswerMatch.wrong;
    for (final candidate in exact) {
      final verdict = matcher.match(typed, candidate, promptGloss: promptGloss);
      if (verdict.index < best.index) best = verdict;
      if (best == AnswerMatch.exact) break;
    }
    if (best == AnswerMatch.typo && !allowTypo) return AnswerMatch.wrong;
    return best;
  }

  @override
  String toString() =>
      'AcceptedAnswers($exact${allowTypo ? '' : ', no typo tier'})';
}

/// One review question.
///
/// Sealed so that every renderer and every answer path is exhaustive: adding a
/// seventh shape has to break the switch in the session rather than silently
/// fall through to a blank screen.
sealed class Exercise {
  const Exercise({required this.unitId, required this.stage});

  final String unitId;
  final ExerciseStage stage;

  /// The value that lands in `ReviewLogs.exercise_type`.
  ExerciseType get type;

  ExerciseInput get input;

  bool get isTyped => input == ExerciseInput.typed;

  /// The main prompt string. Empty for [ListeningExercise] — the prompt there
  /// is the audio, and showing the word would be the answer.
  String get prompt;

  /// The correct answer as it is shown after answering.
  String get answerDisplay;

  /// Options to tap, or empty when [isTyped].
  List<McOption> get options => const [];

  /// The key of the correct option, or null when [isTyped].
  String? get correctKey => null;

  /// What may be typed, or null when this is a choice.
  AcceptedAnswers? get accepted => null;

  bool isCorrectKey(String key) => correctKey != null && key == correctKey;

  /// Looks up the option text for [correctKey] without throwing.
  ///
  /// Total by construction: a malformed exercise returns an empty string rather
  /// than crashing the one screen in this app that must never crash.
  String get _correctOptionText {
    for (final option in options) {
      if (option.key == correctKey) return option.text;
    }
    return '';
  }
}

/// es→ru: the Spanish word is shown, the user picks the Russian meaning.
///
/// The gentlest question there is, which is why it carries most of the weight
/// at [ExerciseStage.introduce].
class McRecognitionExercise extends Exercise {
  const McRecognitionExercise({
    required super.unitId,
    required super.stage,
    required this.word,
    required this.options,
    required this.correctKey,
    this.gender,
    this.ipa,
  }) : assert(options.length > 1, 'one option is not a choice');

  /// The Spanish surface, rendered italic serif by `SpanishText`.
  final String word;

  /// Grammatical gender, shown next to the word for nouns. One of the densest
  /// error classes for a Russian speaker, and the bundle now carries it.
  final String? gender;

  final String? ipa;

  @override
  final List<McOption> options;

  @override
  final String correctKey;

  @override
  ExerciseType get type => ExerciseType.mcRecognition;

  @override
  ExerciseInput get input => ExerciseInput.choice;

  @override
  String get prompt => word;

  @override
  String get answerDisplay => _correctOptionText;
}

/// ru→es: the Russian gloss is shown, the user picks the Spanish word.
class McProductionExercise extends Exercise {
  const McProductionExercise({
    required super.unitId,
    required super.stage,
    required this.glossPrompt,
    required this.options,
    required this.correctKey,
  }) : assert(options.length > 1, 'one option is not a choice');

  /// The Russian side, already shortened for layout.
  final String glossPrompt;

  @override
  final List<McOption> options;

  @override
  final String correctKey;

  @override
  ExerciseType get type => ExerciseType.mcProduction;

  @override
  ExerciseInput get input => ExerciseInput.choice;

  @override
  String get prompt => glossPrompt;

  @override
  String get answerDisplay => _correctOptionText;
}

/// ru→es with no options: the user writes the Spanish word.
class TypedProductionExercise extends Exercise {
  const TypedProductionExercise({
    required super.unitId,
    required super.stage,
    required this.glossPrompt,
    required this.accepted,
    this.gender,
    this.partOfSpeech,
  });

  final String glossPrompt;

  /// Shown as a disambiguating chip, never as a hint: «сущ., ж. р.» narrows
  /// «дом»/«здание» without giving away a letter.
  final String? gender;
  final String? partOfSpeech;

  @override
  final AcceptedAnswers accepted;

  @override
  ExerciseType get type => ExerciseType.typedProduction;

  @override
  ExerciseInput get input => ExerciseInput.typed;

  @override
  String get prompt => glossPrompt;

  @override
  String get answerDisplay => accepted.primary;
}

/// Where the sentence behind a cloze came from.
enum ClozeOrigin {
  /// The user's own `Source.contextPhrase`. Theirs, real, and the whole of the
  /// product's «emotional return».
  userContext,

  /// A bundled, attested [ExampleSentences] row.
  bundledExample,
}

/// A real sentence with every occurrence of the target blanked out.
///
/// The graded answer is the SURFACE FORM found in the sentence (`hago`, never
/// `hacer`), the blank is fixed width and the translation is withheld until
/// after the answer. No sentence is ever invented.
class ClozeExercise extends Exercise {
  ClozeExercise({
    required super.unitId,
    required super.stage,
    required this.sentence,
    required this.blanked,
    required this.answer,
    required this.origin,
    this.translation,
    this.attribution,
    this.options = const [],
    this.accepted,
    this.correctKey,
  }) : assert(
         (options.isEmpty) != (accepted == null),
         'a cloze is either a choice or typed, never both and never neither',
       );

  /// The sentence as it really reads, target intact. Shown after answering.
  final String sentence;

  /// The sentence with every occurrence of [answer] replaced by the blank.
  final String blanked;

  /// The surface form the sentence actually contains.
  final String answer;

  final ClozeOrigin origin;

  /// Revealed only AFTER answering — before that it is the answer.
  final String? translation;

  /// The citation CC BY-SA obliges us to carry, verbatim. Null for the user's
  /// own sentence, which needs none.
  final String? attribution;

  @override
  final List<McOption> options;

  @override
  final AcceptedAnswers? accepted;

  @override
  final String? correctKey;

  @override
  ExerciseType get type => ExerciseType.cloze;

  @override
  ExerciseInput get input =>
      options.isEmpty ? ExerciseInput.typed : ExerciseInput.choice;

  @override
  String get prompt => blanked;

  @override
  String get answerDisplay => answer;
}

/// «hacer — tú, presente» → `haces`.
///
/// The only question a `conjugationForm` unit can be asked, apart from a cloze
/// on a sentence containing that exact form: its content is a grammatical slot,
/// not a meaning, so there is no gloss to recognise or produce.
class ConjugationDrillExercise extends Exercise {
  ConjugationDrillExercise({
    required super.unitId,
    required super.stage,
    required this.infinitive,
    required this.person,
    required this.number,
    required this.tense,
    required this.mood,
    required this.answer,
    this.gloss,
    this.options = const [],
    this.accepted,
    this.correctKey,
  }) : assert(
         (options.isEmpty) != (accepted == null),
         'a drill is either a choice or typed, never both and never neither',
       );

  /// The headword: `hacer`.
  final String infinitive;

  /// 1, 2 or 3.
  final int person;

  /// `sg` or `pl`.
  final String number;

  final String tense;
  final String mood;

  /// The form the user must produce: `haces`.
  final String answer;

  /// The verb's meaning, shown as context. A drill on a word whose meaning the
  /// user has forgotten is a spelling test.
  final String? gloss;

  @override
  final List<McOption> options;

  @override
  final AcceptedAnswers? accepted;

  @override
  final String? correctKey;

  @override
  ExerciseType get type => ExerciseType.conjugationDrill;

  @override
  ExerciseInput get input =>
      options.isEmpty ? ExerciseInput.typed : ExerciseInput.choice;

  @override
  String get prompt => infinitive;

  @override
  String get answerDisplay => answer;

  /// `yo`, `tú`, `él/ella`, ...
  String get pronoun => pronounFor(person: person, number: number);

  /// The pronoun a conjugation slot belongs to.
  ///
  /// Delegates to [ConjugationEnrichment.pronoun] rather than repeating the
  /// switch: a second copy is how the word card and the drill come to disagree
  /// about whether the second person plural is `vosotros`.
  static String pronounFor({required int person, required String number}) =>
      ConjugationEnrichment(
        form: '',
        tense: '',
        mood: '',
        person: person,
        number: number,
        isIrregular: false,
      ).pronoun;
}

/// The Spanish word is SPOKEN, the user picks the Russian meaning.
///
/// Ships opt-in only: eligible solely when a Spanish voice is installed, weight
/// 0 in every stage of the default mix, and reachable only by choosing it in
/// the mode selector. The default graded loop never auto-plays audio, because
/// on Android the system voice may fetch data over the network and this app's
/// headline claim is that it makes no network calls of its own. The user who
/// picks it knows what they are picking.
///
/// The written form is deliberately withheld until after the answer — showing
/// it would turn this into [McRecognitionExercise] with a sound effect.
class ListeningExercise extends Exercise {
  const ListeningExercise({
    required super.unitId,
    required super.stage,
    required this.spokenText,
    required this.options,
    required this.correctKey,
    this.language = 'es-ES',
  }) : assert(options.length > 1, 'one option is not a choice');

  /// Exactly what the synthesiser is asked to say.
  final String spokenText;

  /// BCP-47 tag for the voice.
  final String language;

  @override
  final List<McOption> options;

  @override
  final String correctKey;

  @override
  ExerciseType get type => ExerciseType.listening;

  @override
  ExerciseInput get input => ExerciseInput.choice;

  /// Empty on purpose: the prompt is the audio.
  @override
  String get prompt => '';

  @override
  String get answerDisplay => _correctOptionText;
}
