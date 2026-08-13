import 'package:flutter_test/flutter_test.dart';
import 'package:palabra/src/domain/time/clock.dart';

/// Local wall-clock times are built with the `DateTime` constructor so these
/// tests hold in whatever zone the machine happens to be in.
void main() {
  group('Clock', () {
    test('the system clock answers in UTC', () {
      const clock = SystemClock();
      expect(clock.nowUtc().isUtc, isTrue);
      expect(clock.nowLocal().isUtc, isFalse);
    });

    test('a fixed clock stands still', () {
      final clock = FixedClock(DateTime.utc(2026, 8, 13, 10));

      expect(clock.nowUtc(), DateTime.utc(2026, 8, 13, 10));
      expect(clock.nowUtc(), clock.nowUtc());
      expect(
        clock.nowMs(),
        DateTime.utc(2026, 8, 13, 10).millisecondsSinceEpoch,
      );
    });

    test('a fixed clock can be advanced or moved', () {
      final clock = FixedClock(DateTime.utc(2026, 8, 13, 10));

      clock.advance(const Duration(hours: 25));
      expect(clock.nowUtc(), DateTime.utc(2026, 8, 14, 11));

      clock.advance(const Duration(hours: -1));
      expect(clock.nowUtc(), DateTime.utc(2026, 8, 14, 10));

      clock.now = DateTime.utc(2027, 1, 1);
      expect(clock.nowUtc(), DateTime.utc(2027, 1, 1));
    });

    test('a fixed clock accepts local time and normalises it', () {
      final local = DateTime(2026, 8, 13, 10);
      final clock = FixedClock(local);

      expect(clock.nowUtc().isUtc, isTrue);
      expect(clock.nowLocal(), local);
    });
  });

  group('ReviewDay', () {
    test('runs 04:00 to 04:00 local', () {
      final day = ReviewDay.of(DateTime(2026, 8, 13, 12));

      expect(day.start, DateTime(2026, 8, 13, 4));
      expect(day.end, DateTime(2026, 8, 14, 4));
    });

    test('a session before the cutoff still belongs to the previous day', () {
      // 01:30 is a late evening, not a new morning.
      final day = ReviewDay.of(DateTime(2026, 8, 13, 1, 30));

      expect(day.start, DateTime(2026, 8, 12, 4));
      expect(day.end, DateTime(2026, 8, 13, 4));
    });

    test('the cutoff instant itself opens the new day', () {
      expect(
        ReviewDay.of(DateTime(2026, 8, 13, 4)).start,
        DateTime(2026, 8, 13, 4),
      );
      expect(
        ReviewDay.of(DateTime(2026, 8, 13, 3, 59, 59, 999)).start,
        DateTime(2026, 8, 12, 4),
      );
    });

    test('crosses month and year ends', () {
      expect(
        ReviewDay.of(DateTime(2026, 9, 1, 2)).start,
        DateTime(2026, 8, 31, 4),
      );
      expect(
        ReviewDay.of(DateTime(2027, 1, 1, 2)).start,
        DateTime(2026, 12, 31, 4),
      );
    });

    test('a unit due 03:59 tomorrow is inside today, 04:01 is not', () {
      final day = ReviewDay.of(DateTime(2026, 8, 13, 12));

      expect(
        day.contains(DateTime(2026, 8, 14, 3, 59).millisecondsSinceEpoch),
        isTrue,
      );
      expect(
        day.contains(DateTime(2026, 8, 14, 4, 1).millisecondsSinceEpoch),
        isFalse,
      );
      // Half-open: the start belongs to this day, the end to the next one.
      expect(day.contains(day.startMs), isTrue);
      expect(day.contains(day.endMs - 1), isTrue);
      expect(day.contains(day.endMs), isFalse);
      expect(day.contains(day.startMs - 1), isFalse);
    });

    test('today reads the injected clock', () {
      final clock = FixedClock(DateTime(2026, 8, 13, 1, 30));

      expect(ReviewDay.today(clock).start, DateTime(2026, 8, 12, 4));

      clock.advance(const Duration(hours: 3));
      expect(ReviewDay.today(clock).start, DateTime(2026, 8, 13, 4));
    });

    test('honours a configured cutoff hour', () {
      final midnight = ReviewDay.of(
        DateTime(2026, 8, 13, 1, 30),
        cutoffHour: 0,
      );
      expect(midnight.start, DateTime(2026, 8, 13));
      expect(midnight.end, DateTime(2026, 8, 14));

      final sixAm = ReviewDay.of(DateTime(2026, 8, 13, 5), cutoffHour: 6);
      expect(sixAm.start, DateTime(2026, 8, 12, 6));
    });

    test('a DST transition does not shift the window by an hour', () {
      // The bug this guards: computing the end as `start + 24h` lands on 03:00
      // or 05:00 on a transition day, and every day after it is off by an hour.
      // In a zone without DST the loop still asserts the plain calendar rule.
      for (var i = 0; i < 400; i++) {
        final noon = DateTime(2026, 1, 1 + i, 12);
        final day = ReviewDay.of(noon);

        expect(day.start.hour, 4, reason: 'start of $noon');
        expect(day.end.hour, 4, reason: 'end of $noon');
        expect(day.start, DateTime(noon.year, noon.month, noon.day, 4));
        expect(day.end, DateTime(noon.year, noon.month, noon.day + 1, 4));
        expect(day.end.isAfter(day.start), isTrue);
        expect(day.contains(noon.millisecondsSinceEpoch), isTrue);
        expect(day.contains(day.endMs), isFalse);
      }
    });
  });
}
