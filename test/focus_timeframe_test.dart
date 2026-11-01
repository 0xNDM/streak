import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_timeframe.dart';

void main() {
  group('FocusTimeframe - Last 30 Days', () {
    test('date range boundaries are exact 30 days ending tomorrow midnight', () {
      final now = DateTime(2026, 11, 1, 14, 30);
      const selection = FocusTimeframeSelection(
        timeframe: FocusTimeframe.last30Days,
      );

      final range = selection.dateRange(now: now, weekStart: 1);

      // Oct 3 to Nov 2 (exclusive) is exactly 30 days
      expect(range.start, DateTime(2026, 10, 3));
      expect(range.end, DateTime(2026, 11, 2));
      expect(range.end.difference(range.start).inDays, 30);
      expect(range.start, now.atMidnight.addDays(-29));
      expect(range.end, now.atMidnight.addDays(1));

      expect(
        selection.formatPeriod(now: now, weekStart: 1),
        'Last 30 Days',
      );
    });
  });

  group('FocusTimeframe - Week calculation', () {
    final wednesday = DateTime(2026, 10, 28, 12, 0);

    test('calculates week boundaries for Monday week start', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final range = selection.dateRange(now: wednesday, weekStart: DateTime.monday);

      expect(range.start, DateTime(2026, 10, 26));
      expect(range.end, DateTime(2026, 11, 2));
      expect(range.end.difference(range.start).inDays, 7);
    });

    test('calculates week boundaries for Sunday week start', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final range = selection.dateRange(now: wednesday, weekStart: DateTime.sunday);

      expect(range.start, DateTime(2026, 10, 25));
      expect(range.end, DateTime(2026, 11, 1));
      expect(range.end.difference(range.start).inDays, 7);
    });

    test('calculates week boundaries for Saturday week start', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final range = selection.dateRange(now: wednesday, weekStart: DateTime.saturday);

      expect(range.start, DateTime(2026, 10, 24));
      expect(range.end, DateTime(2026, 10, 31));
      expect(range.end.difference(range.start).inDays, 7);
    });

    test('past offsets move backward by whole 7-day increments', () {
      const prevWeek = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -1,
      );
      final range = prevWeek.dateRange(now: wednesday, weekStart: DateTime.monday);

      expect(range.start, DateTime(2026, 10, 19));
      expect(range.end, DateTime(2026, 10, 26));
    });
  });

  group('FocusTimeframe - ISO week numbering', () {
    test('calculates standard ISO week number mid-year', () {
      // 2026-10-26 (Monday) is Week 44
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2026, 10, 26)), 44);
    });

    test('calculates ISO week number for custom start days using Thursday rule', () {
      // For Sunday start 2026-10-25: the Thursday in this 7-day period is 2026-10-29 (Week 44)
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2026, 10, 25)), 44);

      // For Saturday start 2026-10-24: Thursday is 2026-10-29 (Week 44)
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2026, 10, 24)), 44);
    });

    test('handles year boundaries where Thursday falls in the new year', () {
      // Jan 1, 2026 is a Thursday.
      // Week starting Mon 2025-12-29 has Thursday 2026-01-01 -> Week 1 of 2026
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2025, 12, 29)), 1);
      // Week starting Sun 2025-12-28 has Thursday 2026-01-01 -> Week 1 of 2026
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2025, 12, 28)), 1);
    });

    test('handles 53-week years (e.g. 2020)', () {
      // Dec 31, 2020 was a Thursday -> Week 53 of 2020
      expect(FocusTimeframeSelection.isoWeekNumber(DateTime(2020, 12, 28)), 53);
    });

    test('formats period label matching specification (W44 Oct 26 - Nov 1)', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final label = selection.formatPeriod(
        now: DateTime(2026, 10, 28),
        weekStart: DateTime.monday,
      );
      expect(label, 'W44 Oct 26 - Nov 1');
    });
  });

  group('FocusTimeframe - Dropdown options count', () {
    final now = DateTime(2026, 11, 1);

    test('generates exactly 52 weeks (offset 0 down to -51)', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final options = selection.availableOptions(now: now, weekStart: 1);

      expect(options.length, 52);
      expect(options.first.offset, 0);
      expect(options.last.offset, -51);
    });

    test('generates exactly 12 months (offset 0 down to -11)', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.month);
      final options = selection.availableOptions(now: now, weekStart: 1);

      expect(options.length, 12);
      expect(options.first.offset, 0);
      expect(options.last.offset, -11);
    });

    test('generates years bounded down to oldest session year', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.year);
      final oldest = DateTime(2023, 4, 15);
      final options = selection.availableOptions(
        now: now,
        weekStart: 1,
        oldestSession: oldest,
      );

      // 2026, 2025, 2024, 2023 -> 4 options
      expect(options.length, 4);
      expect(options.first.offset, 0);
      expect(options.first.label, '2026');
      expect(options.last.offset, -3);
      expect(options.last.label, '2023');
    });

    test('generates current year option when oldest session is null or current year', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.year);
      final options = selection.availableOptions(now: now, weekStart: 1);

      expect(options.length, 1);
      expect(options.first.offset, 0);
      expect(options.first.label, '2026');
    });

    test('clamps week options to elapsed weeks since oldest session', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      // now is 2026-11-01 (Sunday). Oldest session is 2 weeks ago: 2026-10-18
      final oldest = DateTime(2026, 10, 18);
      final options = selection.availableOptions(
        now: now,
        weekStart: DateTime.monday,
        oldestSession: oldest,
      );

      // Current week + previous 2 weeks = 3 options
      expect(options.length, 3);
      expect(options.first.offset, 0);
      expect(options.last.offset, -2);
    });

    test('clamps month options to elapsed months since oldest session', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.month);
      // now is 2026-11-01. Oldest session is 2026-09-10 (2 months ago)
      final oldest = DateTime(2026, 9, 10);
      final options = selection.availableOptions(
        now: now,
        weekStart: 1,
        oldestSession: oldest,
      );

      // Nov, Oct, Sep = 3 options
      expect(options.length, 3);
      expect(options.first.offset, 0);
      expect(options.last.offset, -2);
    });

    test('generates single option for week and month when oldest session is null', () {
      const weekSel = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      expect(weekSel.availableOptions(now: now, weekStart: 1).length, 1);

      const monthSel = FocusTimeframeSelection(timeframe: FocusTimeframe.month);
      expect(monthSel.availableOptions(now: now, weekStart: 1).length, 1);
    });
  });

  group('FocusTimeframe - Offset boundaries and navigation', () {
    final now = DateTime(2026, 11, 1);
    final yearAgo = DateTime(2025, 10, 1);

    test('asserts when positive offset is passed to const constructor', () {
      expect(
        () => FocusTimeframeSelection(
          timeframe: FocusTimeframe.week,
          offset: 1,
        ),
        throwsA(isA<AssertionError>()),
      );
    });

    test('copyWith clamps positive offset to 0', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final updated = selection.copyWith(offset: 5);
      expect(updated.offset, 0);
    });

    test('canGoNext is disabled at offset 0, enabled when negative', () {
      const current = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      expect(current.canGoNext, isFalse);

      const past = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -1,
      );
      expect(past.canGoNext, isTrue);
    });

    test('canGoPrevious disables at minOffset limit', () {
      const atLimit = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -51,
      );
      expect(
        atLimit.canGoPrevious(now: now, oldestSession: yearAgo),
        isFalse,
      );

      const notAtLimit = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -50,
      );
      expect(
        notAtLimit.canGoPrevious(now: now, oldestSession: yearAgo),
        isTrue,
      );
    });

    test('last30Days and allTime cannot navigate', () {
      const last30 = FocusTimeframeSelection(
        timeframe: FocusTimeframe.last30Days,
      );
      expect(last30.canNavigate, isFalse);
      expect(last30.canGoNext, isFalse);
      expect(last30.canGoPrevious(now: now), isFalse);

      const allTime = FocusTimeframeSelection(
        timeframe: FocusTimeframe.allTime,
      );
      expect(allTime.canNavigate, isFalse);
      expect(allTime.canGoNext, isFalse);
      expect(allTime.canGoPrevious(now: now), isFalse);
    });
  });
}
