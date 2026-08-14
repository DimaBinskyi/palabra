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
      ExerciseType.mcRecognition: 60,
      ExerciseType.mcProduction: 25,
      ExerciseType.typedProduction: 5,
      ExerciseType.cloze: 0,
      ExerciseType.conjugationDrill: 100,
      ExerciseType.listening: 0,
    },
    ExerciseStage.consolidate: {
      ExerciseType.mcRecognition: 35,
      ExerciseType.mcProduction: 30,
      ExerciseType.typedProduction: 15,
      ExerciseType.cloze: 5,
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
  /// the per-unit weights can see.
  static const double recentPenalty = 0.6;

  static const int recentWindow = 2;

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
    final recent = recentTypes.take(recentWindow).toSet();

    var total = 0.0;
    final scored = <ExerciseType, double>{};
    for (final type in candidates) {
      var weight = (weights[type] ?? 0).toDouble();
      if (weight > 0) {
        if (type == lastTypeForUnit) weight *= repeatPenalty;
        if (recent.contains(type)) weight *= recentPenalty;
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
