/// One candidate in, one question out.
///
/// This is the only place the five parts of the exercise engine meet: the cloze
/// resolver, the eligibility rules, the weighted selector, the distractor pool
/// and the display caps. It is constructed lazily inside the review session
/// (`ReviewSessionController.start()`), not in the app's service graph, so a
/// user who never opens a review never pays for the bundle being read into
/// memory.
///
/// Everything is a function of `(candidate, sessionSeed, questionIndex)`: the
/// single [Random] is seeded from a stable FNV-1a of those three, never from
/// `String.hashCode`, which Dart re-seeds per isolate. A widget rebuild
/// mid-question must not reshuffle the options under the user's finger.
library;

import 'dart:math' show Random;

import '../../data/db/app_database.dart';
import '../../data/db/tables.dart';
import '../../data/queries.dart' show lemmaKeyOf;
import '../text/gloss_text.dart';
import '../text/text_fold.dart';
import 'cloze_builder.dart';
import 'distractor_pool.dart';
import 'distractor_selector.dart';
import 'exercise.dart';
import 'exercise_eligibility.dart';
import 'exercise_selector.dart';
import 'review_candidate.dart';

/// What [ExerciseBuilder.build] produced.
sealed class BuildOutcome {
  const BuildOutcome();
}

/// A question, plus what was decided along the way.
class BuiltExercise extends BuildOutcome {
  const BuiltExercise({
    required this.exercise,
    required this.stage,
    required this.eligible,
  });

  final Exercise exercise;
  final ExerciseStage stage;

  /// Everything this unit COULD have been asked as. Carried so the session can
  /// requeue with `ExerciseSelector.easier` without re-deriving eligibility.
  final Set<ExerciseType> eligible;

  @override
  String toString() =>
      'BuiltExercise(${exercise.type.name}, ${stage.name}, '
      '${exercise.input.name})';
}

/// Why a unit was not asked.
enum SkipReason {
  /// The unit itself cannot be asked anything — see [UnitDefect]. NO ReviewLog
  /// is written and FSRS is not called.
  defect,

  /// The unit is fine, but the user pinned a single exercise type it is not
  /// eligible for. Reported as «не подходят выбранному режиму», never graded.
  modeMismatch,
}

/// A unit the session must pass over.
class SkippedUnit extends BuildOutcome {
  const SkippedUnit({
    required this.unitId,
    required this.reason,
    this.defect,
    this.eligible = const {},
  });

  final String unitId;
  final SkipReason reason;

  /// Set only when [reason] is [SkipReason.defect].
  final UnitDefect? defect;

  /// What the unit could have been asked as, for [SkipReason.modeMismatch].
  final Set<ExerciseType> eligible;

  @override
  String toString() {
    final why = defect == null
        ? reason.name
        : '${reason.name}: ${defect!.name}';
    return 'SkippedUnit($unitId, $why)';
  }
}

/// Builds one question for one unit.
class ExerciseBuilder {
  ExerciseBuilder({
    required this.pool,
    this.selector = const ExerciseSelector(),
    this.clozeBuilder = const ClozeBuilder(),
    this.eligibility = const ExerciseEligibility(),
    DistractorSelector? distractors,
  }) : distractors = distractors ?? DistractorSelector(pool);

  final DistractorPool pool;
  final DistractorSelector distractors;
  final ExerciseSelector selector;
  final ClozeBuilder clozeBuilder;
  final ExerciseEligibility eligibility;

  /// Options per multiple-choice question: one right, three wrong.
  static const int optionCount = 4;

  /// Cap on the Russian side of a PROMPT.
  ///
  /// Wider than the option caps on purpose. An option is compared against three
  /// siblings, so its length is a tell and every option must be capped
  /// identically; a prompt is compared against nothing, so the only limit that
  /// matters is the screen.
  static const int promptMaxVariants = 3;
  static const int promptMaxChars = 80;

  /// The question for [candidate], or the reason there is none.
  ///
  /// [sessionSeed] is any per-session constant — a session id. [questionIndex]
  /// is the position in the queue, so the SAME unit re-exposed later in the
  /// same session gets different distractors, which is most of the point of
  /// requeueing it at all.
  ///
  /// [forcedType] pins the exercise to the user's chosen mode. [eased] is the
  /// requeue after a wrong answer: it forces the gentler input mode.
  BuildOutcome build({
    required ReviewCandidate candidate,
    required String sessionSeed,
    required int questionIndex,
    ExerciseType? forcedType,
    List<ExerciseType> recentTypes = const [],
    bool eased = false,
  }) {
    final random = Random(
      stableSeed(candidate.unitId, sessionSeed, questionIndex),
    );

    final target = _targetFor(candidate);
    final clozeSource = clozeBuilder.build(candidate);

    // Memoised: three rules ask about distractors and each answer costs a walk
    // of the widening ladder.
    final availability = <DistractorMode, bool>{};
    final verdict = eligibility.evaluate(
      candidate: candidate,
      hasDistractors: (mode) => availability[mode] ??=
          target != null &&
          distractors.canSupply(
            target: target,
            mode: mode,
            count: optionCount - 1,
          ),
      hasClozeSource: clozeSource != null,
    );

    if (verdict.isDefective) {
      return SkippedUnit(
        unitId: candidate.unitId,
        reason: SkipReason.defect,
        defect: verdict.defect,
      );
    }

    final stage = ExerciseStage.forMemory(candidate.memory);
    final type = selector.select(
      eligible: verdict.types,
      stage: stage,
      random: random,
      forced: forcedType,
      lastTypeForUnit: candidate.lastExerciseType,
      recentTypes: recentTypes,
    );
    if (type == null) {
      return SkippedUnit(
        unitId: candidate.unitId,
        reason: SkipReason.modeMismatch,
        eligible: verdict.types,
      );
    }

    final input = ExerciseSelector.inputFor(type, stage, eased: eased);
    final exercise = switch (type) {
      ExerciseType.mcRecognition => _mcRecognition(
        candidate,
        stage,
        target!,
        random,
      ),
      ExerciseType.mcProduction => _mcProduction(
        candidate,
        stage,
        target!,
        random,
      ),
      ExerciseType.typedProduction => _typedProduction(candidate, stage),
      ExerciseType.cloze => _cloze(
        candidate,
        stage,
        clozeSource!,
        target,
        input,
        random,
      ),
      ExerciseType.conjugationDrill => _conjugationDrill(
        candidate,
        stage,
        input,
        random,
      ),
      ExerciseType.listening => _listening(candidate, stage, target!, random),
    };

    return BuiltExercise(
      exercise: exercise,
      stage: stage,
      eligible: verdict.types,
    );
  }

  /// The answer, as the distractor rules see it.
  ///
  /// Null for a conjugation unit: its distractors are the other forms of the
  /// same verb, which come from the candidate, not from the bundle.
  DistractorTarget? _targetFor(ReviewCandidate candidate) {
    if (candidate.kind == UnitKind.conjugationForm) return null;
    final surface = candidate.targetSurface;
    if (surface == null || surface.trim().isEmpty) return null;

    final lemma = candidate.lemma;
    return DistractorTarget.resolve(
      pool: pool,
      word: surface,
      language: lemma?.language ?? 'es',
      partOfSpeech: lemma?.partOfSpeech ?? 'unknown',
      gloss: candidate.promptGloss,
    );
  }

  /// es→ru multiple choice, or typing when the options collapse.
  ///
  /// The fallback is unreachable in practice — eligibility already confirmed
  /// three distractors — but it is the difference between a degraded question
  /// and a two-button card with the answer on one of them.
  Exercise _mcRecognition(
    ReviewCandidate candidate,
    ExerciseStage stage,
    DistractorTarget target,
    Random random,
  ) {
    final correct = _correctGlossOption(candidate);
    final options = _glossOptions(correct, target, random);
    if (options.length < 2) return _typedProduction(candidate, stage);

    return McRecognitionExercise(
      unitId: candidate.unitId,
      stage: stage,
      word: candidate.targetSurface!,
      options: options,
      correctKey: correct.key,
      gender: candidate.lemma?.gender,
      ipa: candidate.lemma?.ipa,
    );
  }

  Exercise _listening(
    ReviewCandidate candidate,
    ExerciseStage stage,
    DistractorTarget target,
    Random random,
  ) {
    final correct = _correctGlossOption(candidate);
    final options = _glossOptions(correct, target, random);
    if (options.length < 2) return _typedProduction(candidate, stage);

    return ListeningExercise(
      unitId: candidate.unitId,
      stage: stage,
      spokenText: candidate.targetSurface!,
      options: options,
      correctKey: correct.key,
    );
  }

  Exercise _mcProduction(
    ReviewCandidate candidate,
    ExerciseStage stage,
    DistractorTarget target,
    Random random,
  ) {
    final correct = McOption(
      text: candidate.targetSurface!,
      key: candidate.lemma?.id ?? candidate.unitId,
    );
    final options = _wordOptions(correct, target, random);
    if (options.length < 2) return _typedProduction(candidate, stage);

    return McProductionExercise(
      unitId: candidate.unitId,
      stage: stage,
      glossPrompt: _promptGloss(candidate),
      options: options,
      correctKey: correct.key,
    );
  }

  TypedProductionExercise _typedProduction(
    ReviewCandidate candidate,
    ExerciseStage stage,
  ) => TypedProductionExercise(
    unitId: candidate.unitId,
    stage: stage,
    glossPrompt: _promptGloss(candidate),
    gender: candidate.lemma?.gender,
    partOfSpeech: candidate.lemma?.partOfSpeech,
    accepted: AcceptedAnswers(
      exact: [candidate.targetSurface!],
      promptGloss: candidate.promptGloss,
    ),
  );

  ClozeExercise _cloze(
    ReviewCandidate candidate,
    ExerciseStage stage,
    ClozeSource source,
    DistractorTarget? target,
    ExerciseInput input,
    Random random,
  ) {
    var options = const <McOption>[];
    McOption? correct;

    if (input == ExerciseInput.choice) {
      correct = McOption(
        text: source.answer,
        key: candidate.form?.id ?? candidate.lemma?.id ?? candidate.unitId,
      );
      // A conjugation unit's blank is filled from its own paradigm: `hago` next
      // to `haces` and `hacemos` asks about the slot, which is the card. Only a
      // meaning unit reaches for the bundle.
      options = candidate.kind == UnitKind.conjugationForm
          ? _siblingFormOptions(candidate, correct, random)
          : target == null
          ? const []
          : _wordOptions(correct, target, random, answerText: source.answer);
    }

    // A cloze with nowhere to draw options from becomes typed rather than a
    // one-option "choice", which would be an answer key with a button on it.
    final isChoice = options.length > 1;
    return ClozeExercise(
      unitId: candidate.unitId,
      stage: stage,
      sentence: source.sentence,
      blanked: source.blanked,
      answer: source.answer,
      origin: source.origin,
      translation: source.translation,
      attribution: source.attribution,
      options: isChoice ? options : const [],
      correctKey: isChoice ? correct!.key : null,
      // No `promptGloss` on the typed branch: the prompt is a sentence, so
      // «тоже верно» has nothing to be true of, and a synonym would not fit the
      // blank anyway.
      accepted: isChoice ? null : AcceptedAnswers(exact: [source.answer]),
    );
  }

  ConjugationDrillExercise _conjugationDrill(
    ReviewCandidate candidate,
    ExerciseStage stage,
    ExerciseInput input,
    Random random,
  ) {
    final form = candidate.form!;
    final correct = McOption(text: form.form, key: form.id);
    final options = input == ExerciseInput.choice
        ? _siblingFormOptions(candidate, correct, random)
        : const <McOption>[];
    final isChoice = options.length > 1;

    return ConjugationDrillExercise(
      unitId: candidate.unitId,
      stage: stage,
      infinitive: candidate.lemma!.word,
      person: form.person,
      number: form.number,
      tense: form.tense,
      mood: form.mood,
      answer: form.form,
      gloss: _drillGloss(candidate),
      options: isChoice ? options : const [],
      correctKey: isChoice ? correct.key : null,
      accepted: isChoice
          ? null
          : AcceptedAnswers(
              exact: [form.form],
              // The whole content of a drill is the three or four characters at
              // the end of the word, so a one-edit tolerance would forgive
              // precisely the thing being tested. Accent tolerance is untouched
              // and still grades Hard, per the locked rule.
              allowTypo: false,
            ),
    );
  }

  /// The four gloss options, shuffled. The correct one goes through
  /// `GlossText.display` with EXACTLY the caps the distractors get.
  List<McOption> _glossOptions(
    McOption correct,
    DistractorTarget target,
    Random random,
  ) {
    final texts = <String>{correct.text};
    final chosen =
        distractors.select(
          target: target,
          mode: DistractorMode.recognition,
          random: random,
          count: optionCount - 1,
          // Two options that TRUNCATE to the same string are the same option on
          // screen, however different their glosses are in the database. Only
          // the display caps can see this collision, so only the caller can
          // reject it.
          reject: (entry) => !texts.add(GlossText.display(entry.displayGloss!)),
        ) ??
        const <PoolEntry>[];

    return _shuffled([
      correct,
      for (final entry in chosen)
        McOption(
          text: GlossText.display(entry.displayGloss!),
          key: entry.displaySenseId ?? entry.lemmaId,
        ),
    ], random);
  }

  /// The four Spanish-word options, shuffled.
  List<McOption> _wordOptions(
    McOption correct,
    DistractorTarget target,
    Random random, {
    String? answerText,
  }) {
    // For a cloze the option on the card is the SURFACE form in the sentence
    // (`hago`), not the headword the target was resolved from, so the
    // confusability rule has to be re-applied against what the user will
    // actually read.
    final answer = answerText ?? correct.text;
    final chosen =
        distractors.select(
          target: target,
          mode: DistractorMode.production,
          random: random,
          count: optionCount - 1,
          reject: (entry) => isConfusableSpelling(entry.word, answer),
        ) ??
        const <PoolEntry>[];

    return _shuffled([
      correct,
      for (final entry in chosen)
        McOption(text: entry.word, key: entry.lemmaId),
    ], random);
  }

  /// Options drawn from the verb's own paradigm — THE SAME TENSE ONLY.
  ///
  /// The tense filter is the load-bearing line. `siblingForms` used to be the
  /// six presente forms and is now the whole paradigm, 123 rows across 25
  /// tenses, so drawing freely from it would answer «hablar — tú, presente» with
  /// a choice between `hablas`, `hablado`, `habría hablado` and `no hables`.
  /// Those are not distractors: they are answers to different questions, and a
  /// learner who picks one has been told they got the conjugation wrong when
  /// they got the question wrong.
  ///
  /// Restricted to the asked mood and tense there are five candidates for a
  /// six-person tense and four for an imperative, and the length checks
  /// downstream are what keep a defective paradigm from producing a one-option
  /// "choice".
  List<McOption> _siblingFormOptions(
    ReviewCandidate candidate,
    McOption correct,
    Random random,
  ) {
    final asked = candidate.form;
    final seen = <String>{foldEs(correct.text)};
    final siblings = <ConjugationForm>[];
    for (final form in candidate.siblingForms) {
      if (form.id == asked?.id) continue;
      if (asked != null &&
          (form.mood != asked.mood || form.tense != asked.tense)) {
        continue;
      }
      // Some paradigms repeat a spelling across slots. Two identical options
      // make one of them unanswerable, whichever the user taps.
      if (!seen.add(foldEs(form.form))) continue;
      siblings.add(form);
    }

    final chosen = <McOption>[correct];
    var scanned = 0;
    while (scanned < siblings.length && chosen.length < optionCount) {
      final pick = scanned + random.nextInt(siblings.length - scanned);
      final form = siblings[pick];
      siblings[pick] = siblings[scanned];
      siblings[scanned] = form;
      scanned++;
      chosen.add(McOption(text: form.form, key: form.id));
    }
    return _shuffled(chosen, random);
  }

  McOption _correctGlossOption(ReviewCandidate candidate) => McOption(
    text: GlossText.display(candidate.promptGloss!),
    key: candidate.sense?.id ?? candidate.phrase?.id ?? candidate.unitId,
  );

  String _promptGloss(ReviewCandidate candidate) => GlossText.display(
    candidate.promptGloss!,
    maxVariants: promptMaxVariants,
    maxChars: promptMaxChars,
  );

  /// The verb's meaning, for the drill's context line.
  ///
  /// A drill on a word whose meaning the user has forgotten is a spelling test.
  /// Read from the bundle rather than the user database because a conjugation
  /// candidate carries the form and the lemma but no sense — and it is simply
  /// absent when the verb is one the user typed in themselves.
  String? _drillGloss(ReviewCandidate candidate) {
    final lemma = candidate.lemma;
    if (lemma == null) return null;
    final twin = pool.entryByKey(
      lemmaKeyOf(
        language: lemma.language,
        text: lemma.word,
        partOfSpeech: lemma.partOfSpeech,
      ),
    );
    final gloss = twin?.displayGloss;
    return gloss == null ? null : GlossText.display(gloss);
  }

  /// Fisher-Yates with the seeded [Random], so the correct answer lands in each
  /// of the four positions equally often across seeds — and identically for the
  /// same seed.
  static List<McOption> _shuffled(List<McOption> options, Random random) {
    final out = [...options];
    for (var i = out.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final swap = out[i];
      out[i] = out[j];
      out[j] = swap;
    }
    return out;
  }
}
