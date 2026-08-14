/// The stopwatch behind every grade.
///
/// Palabra never asks «как вам это далось?» — the grade is DERIVED, and speed
/// is one of its four inputs. That makes this class part of the scheduler's
/// input path rather than a UI detail: a timer that runs a second too long
/// turns a clean recall into `Hard`, and the user is then punished with a
/// shorter interval for the app's own frame budget.
///
/// Four rules, each of which exists because breaking it produces a wrong grade
/// that nobody can see afterwards:
///
/// 1. **[Clock]-driven, never `DateTime.now()` or `Stopwatch`.** A fake clock
///    makes every timing assertion in the test suite exact instead of flaky.
/// 2. **Started on the post-frame callback**, once the prompt is actually
///    interactive — not on route push, which would bill the user for the
///    transition animation.
/// 3. **Held while the app is backgrounded** (`AppLifecycleState`), so
///    answering after a phone call is not graded `Hard`.
/// 4. **Held while audio plays.** Correction B3's other half: a listening
///    exercise cannot be answered before the word has been said, so counting
///    the playback would make every audio card look slow.
///
/// [timeToFirstKeystrokeMs] is the rest of correction B3. A Russian speaker's
/// phone sits in the Cyrillic layout, so every typed Spanish answer opens with
/// a layout switch that has nothing to do with recall; the grader subtracts it,
/// capped, and `review_logs.duration_ms` still stores the raw value so the
/// thresholds stay retunable.
library;

import 'package:flutter/widgets.dart' show AppLifecycleState;

import '../../domain/time/clock.dart';

/// Why the stopwatch is currently held.
///
/// A SET rather than a bool because the two reasons overlap in real life: a
/// notification arrives while a listening prompt is still speaking, and a
/// single `resume` must not restart a timer that audio is still holding.
enum AnswerTimerHold {
  /// The app is not in the foreground.
  lifecycle,

  /// Speech synthesis is playing.
  audio,
}

/// Measured time on ONE question, excluding everything that was not recall.
class AnswerTimer {
  AnswerTimer({this.clock = const SystemClock()});

  /// The one source of "now". Never `DateTime.now()` — see `domain/time/`.
  final Clock clock;

  final Set<AnswerTimerHold> _holds = <AnswerTimerHold>{};

  /// Time already banked from finished running stretches.
  int _accumulatedMs = 0;

  /// When the current running stretch began, or null while held or stopped.
  int? _runningSinceMs;

  int? _firstKeystrokeMs;

  /// True between [stop] (or construction) and the next [start].
  bool _stopped = true;

  /// Begins measuring a NEW answer, discarding whatever came before.
  ///
  /// Call from `WidgetsBinding.instance.addPostFrameCallback` on the frame that
  /// first paints the prompt. Calling it twice for one question restarts the
  /// measurement, which is why `ReviewSessionController` admits exactly one
  /// [start] per built question.
  void start() {
    _accumulatedMs = 0;
    _firstKeystrokeMs = null;
    _holds.clear();
    _stopped = false;
    _runningSinceMs = clock.nowMs();
  }

  /// Freezes the measurement at the graded action.
  ///
  /// After this, [pause] and [resume] do nothing: a session that has already
  /// recorded an answer must not be able to keep billing time to it.
  void stop() {
    _fold();
    _stopped = true;
  }

  /// Whether time is currently being counted.
  bool get isRunning => _runningSinceMs != null;

  /// Milliseconds of recall time so far.
  int get elapsedMs {
    final since = _runningSinceMs;
    if (since == null) return _accumulatedMs;
    final delta = clock.nowMs() - since;
    // A clock that moved backwards — a fake one in a test, a device one across
    // a time-zone or NTP correction — must not subtract from the measurement.
    return _accumulatedMs + (delta < 0 ? 0 : delta);
  }

  Duration get elapsed => Duration(milliseconds: elapsedMs);

  /// Milliseconds between the prompt becoming interactive and the first
  /// character appearing, or null when nothing was typed.
  int? get timeToFirstKeystrokeMs => _firstKeystrokeMs;

  /// Records that the user has begun typing. Only the FIRST call counts.
  ///
  /// Wire it to the text field's `onChanged`; every later keystroke is part of
  /// the answer and must stay inside the graded duration.
  void markFirstKeystroke() {
    if (_stopped) return;
    _firstKeystrokeMs ??= elapsedMs;
  }

  /// The app went to the background, or a system dialog took the foreground.
  void pause() => hold(AnswerTimerHold.lifecycle);

  /// The app came back.
  void resume() => release(AnswerTimerHold.lifecycle);

  /// Speech began. Nothing between here and [audioFinished] is recall.
  void audioStarted() => hold(AnswerTimerHold.audio);

  void audioFinished() => release(AnswerTimerHold.audio);

  /// Forwards an `AppLifecycleState` from a `WidgetsBindingObserver`.
  ///
  /// Everything that is not [AppLifecycleState.resumed] holds the clock,
  /// `inactive` included: on iOS that is the state during the app switcher and
  /// an incoming call, and treating it as "still answering" is precisely the
  /// case this rule exists for.
  void handleLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      resume();
    } else {
      pause();
    }
  }

  /// Adds a hold. Idempotent per reason.
  void hold(AnswerTimerHold reason) {
    if (!_holds.add(reason)) return;
    _fold();
  }

  /// Removes a hold; the clock restarts only when the LAST one is gone.
  void release(AnswerTimerHold reason) {
    if (!_holds.remove(reason)) return;
    if (_stopped || _holds.isNotEmpty || _runningSinceMs != null) return;
    _runningSinceMs = clock.nowMs();
  }

  /// Banks the running stretch and stops counting.
  void _fold() {
    final since = _runningSinceMs;
    if (since == null) return;
    final delta = clock.nowMs() - since;
    _accumulatedMs += delta < 0 ? 0 : delta;
    _runningSinceMs = null;
  }

  @override
  String toString() =>
      'AnswerTimer(${elapsedMs}ms'
      '${_holds.isEmpty ? '' : ', held by ${_holds.map((h) => h.name).join('+')}'}'
      '${_stopped ? ', stopped' : ''})';
}
