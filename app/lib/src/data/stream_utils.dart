/// Reactive plumbing for queries whose answer changes without a write.
///
/// Drift's own `.watch()` is complete for everything else in this app: a list
/// of words changes only when a word changes, so re-emitting on a table update
/// is exactly right. The review queue is the one exception, because its
/// predicate contains `now`. A badge computed at 08:00 still reads 0 at 09:00
/// when three words have come due, and nothing wrote a row in between — so no
/// stream fires and the number stays wrong until the user happens to capture
/// something.
library;

import 'dart:async';

import 'package:async/async.dart' show StreamGroup;

/// Re-runs [query] on every table update AND on a slow clock tick.
///
/// [updates] is drift's `db.tableUpdates(TableUpdateQuery.onTable(...))`,
/// mapped to `void`; [pulse] is the tick that covers time-dependent predicates.
/// Both are debounced together, because a single `recordAnswer` transaction
/// reports two table updates and a badge has no business rendering the
/// intermediate state.
///
/// The stream emits once as soon as it is listened to: waiting for the first
/// write or the first tick would leave the badge blank for up to [pulse] after
/// launch, which is precisely the window in which the user is looking at it.
///
/// **The subscription must be cancelled on `AppLifecycleState.paused`.** A
/// timer that keeps firing in the background wakes the database once a minute
/// for a number nobody can see; the next `resume` re-listens and emits
/// immediately, so nothing is lost by stopping.
Stream<T> mergeWithPulse<T>({
  required Stream<void> updates,
  required Future<T> Function() query,
  Duration pulse = const Duration(seconds: 60),
  Duration debounce = const Duration(milliseconds: 50),
}) {
  late final StreamController<T> controller;
  StreamSubscription<void>? triggers;
  Timer? pending;
  var cancelled = false;

  // Monotonic token per run. Two queries can be in flight when a write lands
  // while an earlier one is still awaiting, and delivering them in completion
  // order would let the badge flicker backwards to a stale value.
  var generation = 0;

  Future<void> run() async {
    final token = ++generation;
    try {
      final value = await query();
      if (!cancelled && token == generation) controller.add(value);
    } catch (error, stackTrace) {
      if (!cancelled && token == generation) {
        controller.addError(error, stackTrace);
      }
    }
  }

  controller = StreamController<T>(
    onListen: () {
      unawaited(run());
      triggers =
          StreamGroup.merge<void>([
            updates,
            Stream<void>.periodic(pulse, (_) {}),
          ]).listen((_) {
            pending?.cancel();
            pending = Timer(debounce, run);
          });
    },
    onCancel: () async {
      cancelled = true;
      pending?.cancel();
      await triggers?.cancel();
    },
  );

  return controller.stream;
}
