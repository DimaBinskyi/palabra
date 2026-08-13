/// Injectable time, and the one definition of a review day.
///
/// Deliberately no `package:clock` dependency: an object passed in is easier to
/// reason about than zone-scoped time, and this is a few dozen lines. Logic that
/// schedules or grades must take a [Clock] rather than call `DateTime.now()`,
/// otherwise its tests are only reproducible until midnight.
library;

/// The single source of "now".
abstract class Clock {
  const Clock();

  /// The current instant, in UTC.
  DateTime nowUtc();

  /// The current instant in the device's zone.
  ///
  /// Only day boundaries and displayed dates may use this — a stored timestamp
  /// is always UTC epoch milliseconds.
  DateTime nowLocal() => nowUtc().toLocal();

  /// Milliseconds since epoch, the form every timestamp column stores.
  int nowMs() => nowUtc().millisecondsSinceEpoch;
}

/// Reads the device clock. The only implementation that ships in a build.
class SystemClock extends Clock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

/// A clock that stands still until a test moves it.
class FixedClock extends Clock {
  FixedClock(DateTime now) : _now = now.toUtc();

  DateTime _now;

  @override
  DateTime nowUtc() => _now;

  /// Jumps to [value]; local and UTC instants are both accepted.
  set now(DateTime value) {
    _now = value.toUtc();
  }

  /// Moves time forward (or backward, with a negative duration).
  void advance(Duration by) {
    _now = _now.add(by);
  }
}

/// The local 04:00-to-04:00 window a moment belongs to.
///
/// This is the ONLY place the day boundary is computed; nothing else may derive
/// it. The 04:00 rollover means a 01:30 session still counts as the previous
/// day, which is how humans experience a late evening, and it is what stops a
/// card scheduled "+1 day" at 23:50 from surfacing ten minutes later.
///
/// Recompute per call. A [ReviewDay] held across a launch — or across four in
/// the morning — is simply wrong, and the failure is silent.
class ReviewDay {
  const ReviewDay._(this.start, this.end);

  /// Local start of the window, inclusive.
  final DateTime start;

  /// Local start of the *next* window, exclusive.
  final DateTime end;

  /// The window containing [t]. UTC input is converted to local first.
  factory ReviewDay.of(DateTime t, {int cutoffHour = 4}) {
    final local = t.isUtc ? t.toLocal() : t;
    final dayOffset = local.hour < cutoffHour ? -1 : 0;

    // Calendar arithmetic, never `start.add(const Duration(days: 1))`: across a
    // DST transition an exact 24 hours lands at 03:00 or 05:00, and from then
    // on every day in that zone is off by an hour, forever.
    return ReviewDay._(
      DateTime(local.year, local.month, local.day + dayOffset, cutoffHour),
      DateTime(local.year, local.month, local.day + dayOffset + 1, cutoffHour),
    );
  }

  /// The window [clock] is currently in.
  static ReviewDay today(Clock clock, {int cutoffHour = 4}) =>
      ReviewDay.of(clock.nowLocal(), cutoffHour: cutoffHour);

  int get startMs => start.millisecondsSinceEpoch;

  /// The bound the day-based due predicate compares against: fresh and review
  /// units are due when `due_at <= endMs`.
  int get endMs => end.millisecondsSinceEpoch;

  /// Whether the instant [msEpoch] falls inside this window.
  ///
  /// Membership, not dueness: a card due before [start] is overdue and still
  /// due, which is [endMs]'s job. This answers "did that happen today", as the
  /// per-day introduction budget asks of each first exposure.
  bool contains(int msEpoch) {
    final t = DateTime.fromMillisecondsSinceEpoch(msEpoch);
    return !t.isBefore(start) && t.isBefore(end);
  }

  @override
  String toString() => 'ReviewDay($start -> $end)';
}
