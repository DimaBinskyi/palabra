import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/domain/srs/fsrs/fsrs_algorithm.dart';

/// Replays py-fsrs 6.3.2's own numbers through the vendored Dart port.
///
/// The port carries five hand-applied patches (see `fsrs/VENDORED.md`) to an
/// algorithm nobody can verify by reading, so the only honest claim of
/// correctness is that the reference implementation and this one produce the
/// same numbers for the same inputs. The vectors are GENERATED — see
/// `tools/fsrs-vectors/generate_vectors.py` — because the upstream Dart
/// package's own hardcoded expectations were computed from the OLD default
/// weights that patch P3 replaces, so every one of them is wrong for us, and
/// "fixing" them by pasting in whatever our port prints would be inventing the
/// answer and calling it a test.
void main() {
  late Map<String, dynamic> vectors;
  late Scheduler scheduler;

  setUpAll(() {
    final file = File('test/srs/fixtures/fsrs_vectors.json');
    vectors = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

    scheduler = Scheduler(
      parameters: (vectors['parameters'] as List).cast<num>().map(_d).toList(),
      desiredRetention: _d(vectors['desiredRetention'] as num),
      learningSteps: _steps(vectors['learningStepsSeconds'] as List),
      relearningSteps: _steps(vectors['relearningStepsSeconds'] as List),
      maximumInterval: vectors['maximumInterval'] as int,
      enableFuzzing: vectors['enableFuzzing'] as bool,
    );
  });

  group('provenance', () {
    test('the vectors come from the version the port is patched against', () {
      // Bumping py-fsrs without re-reading VENDORED.md is how a port silently
      // stops conforming to anything.
      expect(vectors['pyFsrsVersion'], '6.3.2');
      expect(vectors['enableFuzzing'], isFalse);
    });

    test('PATCH P3: defaultParameters are py-fsrs 6.3.2 to the last digit', () {
      final reference = (vectors['parameters'] as List).cast<num>().map(_d);
      expect(defaultParameters, orderedEquals(reference));

      // A spot check that survives a corrupted fixture: these two are the ones
      // that visibly changed from the FSRS-5-era numbers dart-fsrs 2.0.1 still
      // ships (initial stability for Good was 3.2602; decay was 0.2).
      expect(defaultParameters[2], 2.3065);
      expect(defaultParameters[20], 0.1542);
      expect(defaultParameters, hasLength(21));
    });

    test('the fixture uses the step ladder the app schedules with', () {
      expect(vectors['learningStepsSeconds'], [60, 600]);
      expect(vectors['relearningStepsSeconds'], [600]);
    });
  });

  group('conformance', () {
    test('every generated vector reproduces exactly', () {
      final cases = (vectors['cases'] as List).cast<Map<String, dynamic>>();
      expect(cases.length, greaterThan(300), reason: 'fixture looks truncated');

      final failures = <String>[];
      for (var i = 0; i < cases.length; i++) {
        final failure = _replay(scheduler, cases[i]);
        if (failure != null) failures.add('case $i: $failure');
      }

      // Reported together rather than one at a time: when a patch regresses,
      // the SHAPE of the failure set (all Hard cases, or only same-day ones) is
      // what identifies which patch broke.
      expect(
        failures,
        isEmpty,
        reason:
            '${failures.length} of ${cases.length} vectors diverged from '
            'py-fsrs:\n${failures.take(10).join('\n')}',
      );
    });
  });

  group('patch regressions', () {
    // These three fail loudly against the UNPATCHED upstream port. They are
    // written out separately from the bulk replay because a single named test
    // is what tells the next reader which patch a regression belongs to.

    final reviewedAt = DateTime.utc(2026, 6, 15, 9);

    test('PATCH P1: a same-day Hard does not reduce stability', () {
      // Good, then Hard one minute later. Against unpatched dart-fsrs the
      // stability COLLAPSES — 2.3065 -> 1.3334 with these weights, 3.2602 ->
      // 1.6644 with upstream's own. Palabra requeues failed cards inside the
      // same session by design, so this is the normal path for every word the
      // user is currently struggling with.
      final first = scheduler
          .reviewCard(
            Card(cardId: 0, state: State.learning, step: 0, due: reviewedAt),
            Rating.good,
            reviewDateTime: reviewedAt,
          )
          .card;
      expect(first.stability, closeTo(2.3065, 1e-9));

      final second = scheduler
          .reviewCard(
            first,
            Rating.hard,
            reviewDateTime: reviewedAt.add(const Duration(minutes: 1)),
          )
          .card;

      expect(second.stability, greaterThanOrEqualTo(first.stability!));
      expect(second.stability, closeTo(2.3065, 1e-9));
    });

    test('PATCH P2: mean reversion targets the UNCLAMPED D0(Easy)', () {
      // A review-state card rated Good moves difficulty only by mean reversion.
      // The anchor is D0(Easy) = 6.4133 - e^(0.8334*3) + 1 = -4.7716, which is
      // far outside [1, 10]; clamping it first (what upstream does) would leave
      // 4.996 instead of 4.990 here, and would keep pulling every difficulty in
      // the deck toward the wrong value on every review.
      final card = Card(
        cardId: 0,
        state: State.review,
        stability: 10,
        difficulty: 5,
        due: reviewedAt,
        lastReview: reviewedAt,
      );

      final after = scheduler
          .reviewCard(card, Rating.good, reviewDateTime: reviewedAt)
          .card;

      expect(after.difficulty, closeTo(4.990228369296838, 1e-12));
      expect(after.difficulty, isNot(closeTo(4.996, 1e-4)));
    });

    test('PATCH P4: a first review with only one of S/D set does not throw', () {
      // Upstream's `&&` sends this card down the short-term branch, where
      // `card.difficulty!` throws. Not hypothetical: every `fresh` unit reaches
      // FSRS with both null, and a half-written row reaches it with one.
      final card = Card(
        cardId: 0,
        state: State.learning,
        step: 0,
        stability: 5,
        due: reviewedAt,
      );

      final after = scheduler
          .reviewCard(card, Rating.good, reviewDateTime: reviewedAt)
          .card;

      expect(after.stability, closeTo(2.3065, 1e-9));
      expect(after.difficulty, isNotNull);
    });

    test('PATCH P5: a seeded Random makes fuzzed intervals reproducible', () {
      // Upstream hides the generator behind a @visibleForTesting factory, which
      // production wiring cannot call without tripping the analyzer.
      Duration run(int seed) {
        final fuzzy = Scheduler(
          enableFuzzing: true,
          random: _SeededRandom(seed),
        );
        final card = Card(
          cardId: 0,
          state: State.review,
          stability: 90,
          difficulty: 5,
          due: reviewedAt,
          lastReview: reviewedAt.subtract(const Duration(days: 90)),
        );
        final after = fuzzy
            .reviewCard(card, Rating.good, reviewDateTime: reviewedAt)
            .card;
        return after.due.difference(reviewedAt);
      }

      expect(run(7), run(7));
      expect(run(7), isNot(run(99)));
    });
  });
}

/// Runs one generated case and returns a description of the divergence, or null.
String? _replay(Scheduler scheduler, Map<String, dynamic> testCase) {
  final before = testCase['before'] as Map<String, dynamic>;
  final after = testCase['after'] as Map<String, dynamic>;

  final reviewedAt = DateTime.utc(2026, 3, 15, 9);
  final elapsed = before['elapsedSeconds'] as int?;

  final card = Card(
    cardId: 0,
    state: _state(before['state'] as String),
    step: before['step'] as int?,
    stability: _dn(before['stability'] as num?),
    difficulty: _dn(before['difficulty'] as num?),
    due: reviewedAt,
    lastReview: elapsed == null
        ? null
        : reviewedAt.subtract(Duration(seconds: elapsed)),
  );

  final result = scheduler
      .reviewCard(
        card,
        _rating(testCase['rating'] as String),
        reviewDateTime: reviewedAt,
      )
      .card;

  final problems = <String>[];

  // State, step and interval are exact: they are discrete, and a port that gets
  // them "nearly" right has taken a different branch.
  if (result.state != _state(after['state'] as String)) {
    problems.add('state ${result.state} != ${after['state']}');
  }
  if (result.step != after['step']) {
    problems.add('step ${result.step} != ${after['step']}');
  }
  final interval = result.due.difference(reviewedAt).inSeconds;
  if (interval != after['intervalSeconds']) {
    problems.add('interval ${interval}s != ${after['intervalSeconds']}s');
  }

  // S and D to 1e-6: the two implementations differ only in floating-point
  // association (`math.exp(x)` here, `math.e ** x` there), which lands many
  // orders of magnitude below that.
  final wantStability = _d(after['stability'] as num);
  if ((result.stability! - wantStability).abs() > 1e-6) {
    problems.add('S ${result.stability} != $wantStability');
  }
  final wantDifficulty = _d(after['difficulty'] as num);
  if ((result.difficulty! - wantDifficulty).abs() > 1e-6) {
    problems.add('D ${result.difficulty} != $wantDifficulty');
  }

  if (problems.isEmpty) return null;
  return '${before['state']}/${before['step']} '
      'S=${before['stability']} D=${before['difficulty']} '
      'elapsed=${before['elapsedSeconds']}s ${testCase['rating']} -> '
      '${problems.join('; ')}';
}

List<Duration> _steps(List<dynamic> seconds) => [
  for (final s in seconds) Duration(seconds: s as int),
];

State _state(String name) => switch (name) {
  'Learning' => State.learning,
  'Review' => State.review,
  'Relearning' => State.relearning,
  _ => throw ArgumentError('unknown state $name'),
};

Rating _rating(String name) => switch (name) {
  'Again' => Rating.again,
  'Hard' => Rating.hard,
  'Good' => Rating.good,
  'Easy' => Rating.easy,
  _ => throw ArgumentError('unknown rating $name'),
};

// JSON gives back `int` for a whole number, and the algorithm wants `double`.
double _d(num n) => n.toDouble();
double? _dn(num? n) => n?.toDouble();

/// A linear congruential generator, so "reproducible from a seed" is a property
/// of the test and not of whatever `dart:math` does this release.
class _SeededRandom implements Random {
  _SeededRandom(int seed) : _state = seed & 0x7fffffff;

  int _state;

  int _next() => _state = (_state * 1103515245 + 12345) & 0x7fffffff;

  @override
  double nextDouble() => _next() / 0x80000000;

  @override
  int nextInt(int max) => _next() % max;

  @override
  bool nextBool() => _next().isEven;
}
