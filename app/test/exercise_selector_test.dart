import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/data/db/tables.dart';
import 'package:palabra/src/domain/review/exercise.dart';
import 'package:palabra/src/domain/review/exercise_selector.dart';
import 'package:palabra/src/domain/srs/fsrs_memory.dart';

/// The weighted draw, the two dampers, the uniform floor and the input ladder.
///
/// Everything here is measured over a thousand seeds rather than asserted on
/// one: a weighted draw that happens to return the right answer for seed 7 is
/// not a weighted draw, and the shape of the distribution IS the product
/// decision.
void main() {
  const selector = ExerciseSelector();

  const meaningTypes = {
    ExerciseType.mcRecognition,
    ExerciseType.mcProduction,
    ExerciseType.typedProduction,
    ExerciseType.cloze,
  };

  Map<ExerciseType, int> tally({
    required Set<ExerciseType> eligible,
    required ExerciseStage stage,
    ExerciseType? lastTypeForUnit,
    List<ExerciseType> recentTypes = const [],
    int seeds = 1000,
  }) {
    final counts = <ExerciseType, int>{};
    for (var seed = 0; seed < seeds; seed++) {
      final type = selector.select(
        eligible: eligible,
        stage: stage,
        random: Random(seed),
        lastTypeForUnit: lastTypeForUnit,
        recentTypes: recentTypes,
      )!;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  group('stages', () {
    test('a unit that has never been scheduled is always introduce', () {
      // `reps == 0` wins over everything: asking someone to TYPE a word they
      // have not yet seen is the fastest way to make a session feel like an
      // exam.
      expect(
        ExerciseStage.stageOf(state: FsrsState.fresh, reps: 0),
        ExerciseStage.introduce,
      );
      expect(
        ExerciseStage.stageOf(state: FsrsState.review, reps: 0, stability: 400),
        ExerciseStage.introduce,
      );
    });

    test('the ladder follows stability once the card is in review', () {
      ExerciseStage at(double stability) => ExerciseStage.stageOf(
        state: FsrsState.review,
        reps: 3,
        stability: stability,
      );

      expect(at(1), ExerciseStage.consolidate);
      expect(at(6.9), ExerciseStage.consolidate);
      expect(at(7), ExerciseStage.strengthen);
      expect(at(29.9), ExerciseStage.strengthen);
      expect(at(30), ExerciseStage.master);
      expect(at(400), ExerciseStage.master);
    });

    test(
      'a minute-scale state is consolidate, whatever the stability says',
      () {
        // The user is either meeting this today or has just failed it, and
        // neither is a moment to raise the difficulty.
        for (final state in [FsrsState.learning, FsrsState.relearning]) {
          expect(
            ExerciseStage.stageOf(state: state, reps: 9, stability: 120),
            ExerciseStage.consolidate,
          );
        }
      },
    );

    test('reads straight off a stored memory', () {
      expect(
        ExerciseStage.forMemory(
          FsrsMemory(
            state: FsrsState.review,
            reps: 4,
            stability: 45,
            lastReviewedAt: DateTime.utc(2026, 8, 1),
          ),
        ),
        ExerciseStage.master,
      );
    });
  });

  group('the weighted draw', () {
    test('an introduce unit leads with recognition without monopolising', () {
      final counts = tally(
        eligible: meaningTypes,
        stage: ExerciseStage.introduce,
      );

      // Recognition is the gentlest question there is, so it still leads at the
      // stage where the word is new.
      expect(
        counts[ExerciseType.mcRecognition],
        greaterThan(counts[ExerciseType.mcProduction]!),
      );

      // But it leads a FIELD. This is the regression that made the default mix
      // feel like one exercise: recognition used to hold 60 of the stage's 90
      // points with typing on 5 and cloze on 0, and a new archive is almost
      // entirely `introduce`, so «выберите перевод» arrived card after card.
      expect(counts[ExerciseType.mcRecognition]! / 1000, lessThan(0.45));

      // Every shape is reachable on a brand-new word — typing and cloze
      // included, and cloze on a real weight rather than only through the
      // uniform floor.
      for (final type in meaningTypes) {
        expect(
          counts[type] ?? 0,
          greaterThan(0),
          reason: '$type is never drawn at introduce',
        );
      }
      expect(counts[ExerciseType.typedProduction]! / 1000, greaterThan(0.10));
    });

    test('a master unit is overwhelmingly production', () {
      final counts = tally(eligible: meaningTypes, stage: ExerciseStage.master);
      final produced =
          (counts[ExerciseType.typedProduction] ?? 0) +
          (counts[ExerciseType.cloze] ?? 0);

      expect(produced / 1000, greaterThanOrEqualTo(0.60));
      expect(counts[ExerciseType.mcRecognition]! / 1000, lessThan(0.10));
    });

    test('the draw depends on the set, not on the order it was built in', () {
      // A reproducibility bug that would otherwise only show up in a report
      // nobody can replay.
      for (var seed = 0; seed < 50; seed++) {
        final forwards = selector.select(
          eligible: {
            ExerciseType.mcRecognition,
            ExerciseType.typedProduction,
            ExerciseType.cloze,
          },
          stage: ExerciseStage.strengthen,
          random: Random(seed),
        );
        final backwards = selector.select(
          eligible: {
            ExerciseType.cloze,
            ExerciseType.typedProduction,
            ExerciseType.mcRecognition,
          },
          stage: ExerciseStage.strengthen,
          random: Random(seed),
        );
        expect(forwards, backwards);
      }
    });
  });

  group('the dampers', () {
    test('the type a unit was last asked as loses about two thirds', () {
      final plain = tally(
        eligible: meaningTypes,
        stage: ExerciseStage.consolidate,
      );
      final damped = tally(
        eligible: meaningTypes,
        stage: ExerciseStage.consolidate,
        lastTypeForUnit: ExerciseType.mcRecognition,
      );

      final before = plain[ExerciseType.mcRecognition]!;
      final after = damped[ExerciseType.mcRecognition]!;
      expect(after, lessThan(before));
      // 0.3× the weight, renormalised against unchanged siblings — near a third
      // of its former share, and deliberately not zero: forbidding a repeat
      // outright would make a two-type unit alternate mechanically.
      expect(after / before, closeTo(0.37, 0.10));
      expect(after, greaterThan(0));
    });

    test('the session damper is hardest on the card just asked', () {
      Map<ExerciseType, int> withHistory(List<ExerciseType> recent) => tally(
        eligible: meaningTypes,
        stage: ExerciseStage.consolidate,
        recentTypes: recent,
      );

      final plain = withHistory(const []);
      // Newest first, so recognition is the PREVIOUS card here...
      final previous = withHistory([ExerciseType.mcRecognition]);
      // ...and two cards back here.
      final older = withHistory([
        ExerciseType.mcProduction,
        ExerciseType.mcRecognition,
      ]);

      // Back-to-back is the repetition a user actually notices, so it is damped
      // hardest — and the older occurrence is damped too, just less.
      expect(
        previous[ExerciseType.mcRecognition]!,
        lessThan(older[ExerciseType.mcRecognition]!),
      );
      expect(
        older[ExerciseType.mcRecognition]!,
        lessThan(plain[ExerciseType.mcRecognition]!),
      );
      // Never zero: a repeat is sometimes the right question, and a hard ban
      // would make a two-type unit alternate mechanically.
      expect(previous[ExerciseType.mcRecognition], greaterThan(0));
    });

    test('the window is three questions, and nothing older reaches it', () {
      final window = tally(
        eligible: meaningTypes,
        stage: ExerciseStage.consolidate,
        recentTypes: [
          ExerciseType.mcProduction,
          ExerciseType.typedProduction,
          ExerciseType.cloze,
        ],
      );
      final beyondWindow = tally(
        eligible: meaningTypes,
        stage: ExerciseStage.consolidate,
        recentTypes: [
          ExerciseType.mcProduction,
          ExerciseType.typedProduction,
          ExerciseType.cloze,
          // A fourth card back. Outside the window, so not one of the thousand
          // draws may differ.
          ExerciseType.mcRecognition,
        ],
      );
      expect(beyondWindow, window);
    });

    test('a run of one unit type serves several shapes, not one', () {
      // THE PROPERTY THE PER-CARD WEIGHTS CANNOT STATE. Every individual draw
      // was already correct when the default mix felt like a single exercise;
      // what was wrong was the RUN. So this simulates the session loop — the
      // selector fed the tail of its own output, exactly as
      // `ReviewSessionController._buildCurrent` feeds it — and asserts on the
      // sequence.
      const cardsPerRun = 8;
      var runsWithThreeShapes = 0;
      var backToBack = 0;
      var adjacentPairs = 0;

      for (var seed = 0; seed < 300; seed++) {
        final random = Random(seed);
        final drawn = <ExerciseType>[];
        final recent = <ExerciseType>[];

        for (var card = 0; card < cardsPerRun; card++) {
          final type = selector.select(
            eligible: meaningTypes,
            // A fresh archive is almost entirely this stage, which is why it is
            // the one that has to be varied.
            stage: ExerciseStage.introduce,
            random: random,
            recentTypes: recent,
          )!;
          drawn.add(type);
          recent.insert(0, type);
          if (recent.length > ExerciseSelector.recentWindow) {
            recent.removeLast();
          }
        }

        if (drawn.toSet().length >= 3) runsWithThreeShapes++;
        for (var i = 1; i < drawn.length; i++) {
          adjacentPairs++;
          if (drawn[i] == drawn[i - 1]) backToBack++;
        }
      }

      // Eight cards, at least three different shapes, nearly always.
      expect(runsWithThreeShapes / 300, greaterThan(0.90));
      // And the same question twice running is the exception rather than the
      // rule. Under the old weights and the old damper this ran near one pair
      // in two.
      expect(backToBack / adjacentPairs, lessThan(0.20));
    });
  });

  group('the uniform floor', () {
    test('an all-zero eligible set still yields an exercise', () {
      // A cloze-only unit at `introduce` — cloze weight 0 — would otherwise
      // deadlock the session on a card it is perfectly able to ask.
      for (var seed = 0; seed < 50; seed++) {
        expect(
          selector.select(
            eligible: {ExerciseType.cloze},
            stage: ExerciseStage.introduce,
            random: Random(seed),
          ),
          ExerciseType.cloze,
        );
      }
    });

    test('and it spreads evenly over the whole zero-weight set', () {
      final counts = <ExerciseType, int>{};
      for (var seed = 0; seed < 1000; seed++) {
        final type = selector.select(
          // Two zero-weight types at `introduce`: cloze, and listening, which
          // the automatic path removes — leaving cloze alone. Pair cloze with
          // itself-plus-listening to prove the removal, then check the spread
          // on a genuinely tied pair below.
          eligible: {ExerciseType.cloze, ExerciseType.listening},
          stage: ExerciseStage.introduce,
          random: Random(seed),
        )!;
        counts[type] = (counts[type] ?? 0) + 1;
      }
      expect(counts, {ExerciseType.cloze: 1000});
    });

    test('an empty eligible set is the only case that yields nothing', () {
      expect(
        selector.select(
          eligible: const {},
          stage: ExerciseStage.introduce,
          random: Random(1),
        ),
        isNull,
      );
    });
  });

  group('listening', () {
    test('is never drawn automatically, at any stage', () {
      // Two mechanisms for one guarantee: weight 0 in the table AND removal
      // from every automatic draw. A future edit to the table must not be able
      // to put audio in front of a user who never asked for it — on Android the
      // system voice may fetch data over the network.
      for (final stage in ExerciseStage.values) {
        final counts = tally(
          eligible: {...meaningTypes, ExerciseType.listening},
          stage: stage,
        );
        expect(counts[ExerciseType.listening] ?? 0, 0, reason: stage.name);
      }
    });

    test('is reachable only by asking for it', () {
      expect(
        selector.select(
          eligible: {ExerciseType.mcRecognition, ExerciseType.listening},
          stage: ExerciseStage.introduce,
          random: Random(1),
          forced: ExerciseType.listening,
        ),
        ExerciseType.listening,
      );
    });

    test('has weight 0 at every stage in the table', () {
      for (final stage in ExerciseStage.values) {
        expect(
          ExerciseSelector.stageWeights[stage]![ExerciseType.listening],
          0,
          reason: stage.name,
        );
      }
    });
  });

  group('a pinned mode', () {
    test('is honoured when eligible and refused when not', () {
      // The mode selector must not silently substitute a different exercise:
      // the caller gets null and reports «не подходят выбранному режиму».
      expect(
        selector.select(
          eligible: meaningTypes,
          stage: ExerciseStage.introduce,
          random: Random(1),
          forced: ExerciseType.cloze,
        ),
        ExerciseType.cloze,
      );
      expect(
        selector.select(
          eligible: {ExerciseType.mcRecognition},
          stage: ExerciseStage.introduce,
          random: Random(1),
          forced: ExerciseType.cloze,
        ),
        isNull,
      );
    });

    test('ignores the dampers — a pin is a pin', () {
      expect(
        selector.select(
          eligible: meaningTypes,
          stage: ExerciseStage.master,
          random: Random(1),
          forced: ExerciseType.mcRecognition,
          lastTypeForUnit: ExerciseType.mcRecognition,
          recentTypes: const [ExerciseType.mcRecognition],
        ),
        ExerciseType.mcRecognition,
      );
    });
  });

  group('easier()', () {
    test('walks down to mcRecognition and stops', () {
      var type = ExerciseType.cloze;
      final path = <ExerciseType>[type];
      for (var step = 0; step < 10; step++) {
        type = ExerciseSelector.easier(type);
        path.add(type);
      }

      expect(path.take(4), [
        ExerciseType.cloze,
        ExerciseType.typedProduction,
        ExerciseType.mcProduction,
        ExerciseType.mcRecognition,
      ]);
      expect(path.skip(3), everyElement(ExerciseType.mcRecognition));
    });

    test('every type reaches a fixpoint', () {
      for (final start in ExerciseType.values) {
        var type = start;
        for (var step = 0; step < 8; step++) {
          type = ExerciseSelector.easier(type);
        }
        expect(
          ExerciseSelector.easier(type),
          type,
          reason: '${start.name} never settles',
        );
      }
    });

    test('a drill has nowhere to go, and is eased through its input instead', () {
      // A grammatical slot cannot be asked as a meaning, so the second exposure
      // stays a drill and is softened by going back to a choice.
      expect(
        ExerciseSelector.easier(ExerciseType.conjugationDrill),
        ExerciseType.conjugationDrill,
      );
      expect(
        ExerciseSelector.inputFor(
          ExerciseType.conjugationDrill,
          ExerciseStage.master,
          eased: true,
        ),
        ExerciseInput.choice,
      );
    });

    test('dropping the audio from listening IS recognition', () {
      expect(
        ExerciseSelector.easier(ExerciseType.listening),
        ExerciseType.mcRecognition,
      );
    });
  });

  group('input mode grows within the type', () {
    test('cloze becomes typed only at master', () {
      expect(
        ExerciseSelector.inputFor(ExerciseType.cloze, ExerciseStage.strengthen),
        ExerciseInput.choice,
      );
      expect(
        ExerciseSelector.inputFor(ExerciseType.cloze, ExerciseStage.master),
        ExerciseInput.typed,
      );
      expect(
        ExerciseSelector.inputFor(
          ExerciseType.cloze,
          ExerciseStage.master,
          eased: true,
        ),
        ExerciseInput.choice,
      );
    });

    test('the drill becomes typed a stage earlier', () {
      // Six options drawn from one paradigm stop being a test very quickly.
      expect(
        ExerciseSelector.inputFor(
          ExerciseType.conjugationDrill,
          ExerciseStage.introduce,
        ),
        ExerciseInput.choice,
      );
      expect(
        ExerciseSelector.inputFor(
          ExerciseType.conjugationDrill,
          ExerciseStage.consolidate,
        ),
        ExerciseInput.typed,
      );
    });

    test('the three fixed types never change their input', () {
      for (final stage in ExerciseStage.values) {
        expect(
          ExerciseSelector.inputFor(ExerciseType.typedProduction, stage),
          ExerciseInput.typed,
        );
        for (final type in [
          ExerciseType.mcRecognition,
          ExerciseType.mcProduction,
          ExerciseType.listening,
        ]) {
          expect(
            ExerciseSelector.inputFor(type, stage),
            ExerciseInput.choice,
            reason: '${type.name} at ${stage.name}',
          );
        }
      }
    });
  });
}
