/// Decides WHICH of the eligible questions a unit gets, and how it is answered.
///
/// A weighted draw over one const table, plus two dampers and one floor. The
/// table is the product decision — «a unit being introduced is mostly
/// recognition; a unit at master is mostly typing and cloze» — and it is
/// deliberately readable as a sentence, because a weight nobody can argue with
/// is a weight nobody maintains.
library;

import 'dart:math' show Random;

import '../../data/db/tables.dart';
import 'exercise.dart';

/// Weighted, damped, floored selection over the eligible set.
class ExerciseSelector {
  const ExerciseSelector();

  /// Relative weight of each type at each stage.
  ///
  /// The shape of the table is the product decision — «a unit being introduced
  /// leans on recognition; a unit at master is mostly typing and cloze» — but
  /// the LEAN IS NOT A MONOPOLY, and it used to be. `mcRecognition` held 60 of
  /// the 90 points at [ExerciseStage.introduce] with typing on 5 and cloze on 0,
  /// and since a new archive is almost entirely `introduce`, the default mix
  /// served «выберите перевод» card after card: four buttons, then four buttons,
  /// then four buttons. Every individual draw was correct and the run was
  /// monotonous, which is the failure a per-card weighting cannot see.
  ///
  /// So recognition still leads where a word is new, and it now leads a field
  /// rather than owning it: at [ExerciseStage.introduce] the three meaning types
  /// split roughly 40/30/20 with a slice for cloze, which — with the two dampers
  /// below — puts two or three DIFFERENT shapes of question in any short run.
  ///
  /// `conjugationDrill` is 100 everywhere and that is not a thumb on the scale:
  /// a `conjugationForm` unit can be asked as a drill or (rarely) as a cloze
  /// and nothing else, so its weight only ever competes with cloze's.
  ///
  /// `listening` is 0 at every stage BY DESIGN, and [select] additionally
  /// removes it from every automatic draw. It ships opt-in: on Android the
  /// system voice may fetch data over the network, and this app's headline
  /// claim is that it makes none of its own — so the user reaches audio by
  /// choosing it in the mode selector, knowingly, and never by accident.
  static const Map<ExerciseStage, Map<ExerciseType, int>> stageWeights = {
    ExerciseStage.introduce: {
      ExerciseType.mcRecognition: 35,
      ExerciseType.mcProduction: 25,
      ExerciseType.typedProduction: 18,
      // Non-zero at the first stage now. A cloze is only ever offered when a
      // sentence containing this exact surface exists, and at every stage below
      // `master` it is answered by CHOICE (see [inputFor]) — so on a new word it
      // is recognition in context, which is a fair first question and a
      // different-looking one.
      ExerciseType.cloze: 12,
      ExerciseType.conjugationDrill: 100,
      ExerciseType.listening: 0,
    },
    ExerciseStage.consolidate: {
      ExerciseType.mcRecognition: 22,
      ExerciseType.mcProduction: 25,
      ExerciseType.typedProduction: 25,
      ExerciseType.cloze: 18,
      ExerciseType.conjugationDrill: 100,
      ExerciseType.listening: 0,
    },
    ExerciseStage.strengthen: {
      ExerciseType.mcRecognition: 10,
      ExerciseType.mcProduction: 20,
      ExerciseType.typedProduction: 30,
      ExerciseType.cloze: 20,
      ExerciseType.conjugationDrill: 100,
      ExerciseType.listening: 0,
    },
    ExerciseStage.master: {
      ExerciseType.mcRecognition: 3,
      ExerciseType.mcProduction: 10,
      ExerciseType.typedProduction: 30,
      ExerciseType.cloze: 35,
      ExerciseType.conjugationDrill: 100,
      ExerciseType.listening: 0,
    },
  };

  /// Applied when this unit was LAST asked as this type.
  ///
  /// Not zero: repeating a type is sometimes right, and forbidding it outright
  /// would make a unit with two eligible types alternate mechanically.
  static const double repeatPenalty = 0.3;

  /// Applied when the type appeared anywhere in the last [recentWindow]
  /// questions of the SESSION, whatever the unit.
  ///
  /// A session of nine typed answers in a row is exhausting in a way none of
  /// the per-unit weights can see. THIS is the damper that makes a run feel
  /// mixed, and it was too weak to do it: at 0.6 over a two-card window,
  /// recognition's 60 points at `introduce` still beat the whole rest of the
  /// table after two recognitions in a row, so the run settled on one shape and
  /// stayed there.
  static const double recentPenalty = 0.45;

  /// Applied INSTEAD of [recentPenalty] when the type was the one asked
  /// immediately before.
  ///
  /// Harder than the window penalty because back-to-back is the repetition a
  /// user actually notices — «опять выберите перевод» is about the previous
  /// card, not about the distribution over the session. It only ever lowers a
  /// weight, never to zero: two of a kind in a row is sometimes the right
  /// question, and a hard ban would make a unit with two eligible types
  /// alternate mechanically, which is its own kind of predictable.
  static const double previousPenalty = 0.25;

  /// Questions of session history the damper can see. Three, so a type is
  /// discouraged for two more cards after the one that used it.
  static const int recentWindow = 3;

  /// Draws a type, or null when [eligible] is empty.
  ///
  /// [lastTypeForUnit] is `ReviewCandidate.lastExerciseType`; [recentTypes] is
  /// the tail of the session, newest first.
  ///
  /// When [forced] is given it is honoured if eligible and refused otherwise —
  /// the mode selector must not silently substitute a different exercise, which
  /// is why the caller gets null and reports «не подходят выбранному режиму»
  /// rather than a card the user did not ask for.
  ExerciseType? select({
    required Set<ExerciseType> eligible,
    required ExerciseStage stage,
    required Random random,
    ExerciseType? forced,
    ExerciseType? lastTypeForUnit,
    List<ExerciseType> recentTypes = const [],
  }) {
    if (forced != null) return eligible.contains(forced) ? forced : null;

    // Listening never enters an automatic draw, weight 0 or not. Two mechanisms
    // for one guarantee, on purpose: a future edit to the weight table must not
    // be able to put audio in front of a user who never asked for it.
    // Sorted by enum index so the draw depends on WHICH types are eligible and
    // not on the order the caller happened to collect them in. Without it the
    // same seed and the same set would select differently depending on how the
    // set was built, which is a reproducibility bug that only shows up in a bug
    // report nobody can replay.
    final candidates =
        eligible.where((t) => t != ExerciseType.listening).toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (candidates.isEmpty) return null;

    final weights = stageWeights[stage]!;
    // Newest first, so `first` is the card immediately before this one.
    final recent = recentTypes.take(recentWindow).toList();

    var total = 0.0;
    final scored = <ExerciseType, double>{};
    for (final type in candidates) {
      var weight = (weights[type] ?? 0).toDouble();
      if (weight > 0) {
        if (type == lastTypeForUnit) weight *= repeatPenalty;
        // Exclusive: the two are the same damper at two distances, so a type
        // that was just asked pays [previousPenalty] and not both.
        if (recent.isNotEmpty && recent.first == type) {
          weight *= previousPenalty;
        } else if (recent.contains(type)) {
          weight *= recentPenalty;
        }
      }
      scored[type] = weight;
      total += weight;
    }

    // THE UNIFORM FLOOR. A non-empty eligible set always yields an exercise:
    // without this, a cloze-only unit at `introduce` (cloze weight 0) would
    // deadlock the session on a card it is perfectly able to ask.
    if (total <= 0) {
      final list = scored.keys.toList();
      return list[random.nextInt(list.length)];
    }

    var roll = random.nextDouble() * total;
    for (final entry in scored.entries) {
      roll -= entry.value;
      if (roll < 0) return entry.key;
    }
    // Only reachable through floating-point drift on the last entry.
    return scored.keys.last;
  }

  /// The easier type to requeue a failed unit as.
  ///
  /// cloze → typedProduction → mcProduction → mcRecognition, which is a
  /// fixpoint. The ladder is production-to-recognition because that is the
  /// direction difficulty actually runs: a word you cannot produce you can
  /// often still recognise, and the point of the second exposure is to end the
  /// card on something the user got right.
  ///
  /// `conjugationDrill` and `listening` have nowhere to go — the first because
  /// a grammatical slot cannot be asked as a meaning, the second because
  /// dropping the audio IS [ExerciseType.mcRecognition]. The drill is eased
  /// instead through [inputFor], which forces it back to a choice.
  static ExerciseType easier(ExerciseType type) => switch (type) {
    ExerciseType.cloze => ExerciseType.typedProduction,
    ExerciseType.typedProduction => ExerciseType.mcProduction,
    ExerciseType.mcProduction => ExerciseType.mcRecognition,
    ExerciseType.mcRecognition => ExerciseType.mcRecognition,
    ExerciseType.listening => ExerciseType.mcRecognition,
    ExerciseType.conjugationDrill => ExerciseType.conjugationDrill,
  };

  /// Whether the user picks or types, given the type and how well they know it.
  ///
  /// This is where difficulty grows WITHIN a type rather than by adding enum
  /// values — which keeps `ReviewLogs.exercise_type` comparable across the
  /// whole review history and costs no migration for what is really a delivery
  /// detail. Cloze becomes typed at [ExerciseStage.master]; the conjugation
  /// drill becomes typed one stage earlier, at [ExerciseStage.consolidate],
  /// because six options drawn from one paradigm stop being a test very
  /// quickly.
  ///
  /// [eased] is the requeue after a wrong answer: whatever the stage says, the
  /// second exposure is a choice.
  static ExerciseInput inputFor(
    ExerciseType type,
    ExerciseStage stage, {
    bool eased = false,
  }) => switch (type) {
    ExerciseType.typedProduction => ExerciseInput.typed,
    ExerciseType.mcRecognition ||
    ExerciseType.mcProduction ||
    ExerciseType.listening => ExerciseInput.choice,
    ExerciseType.cloze =>
      !eased && stage == ExerciseStage.master
          ? ExerciseInput.typed
          : ExerciseInput.choice,
    ExerciseType.conjugationDrill =>
      !eased && stage != ExerciseStage.introduce
          ? ExerciseInput.typed
          : ExerciseInput.choice,
  };
}
