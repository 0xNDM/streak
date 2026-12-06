import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_stats.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_time_of_day_card.dart';
import 'package:streak/features/focus/widgets/focus_weekday_averages_card.dart';

import 'support/app_harness.dart';

final _now = DateTime(2026, 8, 12, 18, 30);

FocusSession _session({
  required String habitId,
  required DateTime startedAt,
  required int minutes,
}) =>
    FocusSession(
      id: '$habitId-${startedAt.toIso8601String()}',
      habitId: habitId,
      targetMinutes: minutes,
      pauseSeconds: 0,
      completed: true,
      startedAt: startedAt,
      endedAt: startedAt.add(Duration(minutes: minutes)),
    );

FocusStats _stats(
  List<FocusSession> sessions, {
  FocusRange range = FocusRange.week,
  int weekStart = DateTime.monday,
  String? habitId,
  int offset = 0,
}) =>
    FocusStats.compute(
      sessions: sessions,
      range: range,
      now: _now,
      weekStart: weekStart,
      habitId: habitId,
      offset: offset,
    );

void main() {
  test('today, week, month and total are separate windows', () {
    final stats = _stats([
      _session(habitId: 'a', startedAt: _now, minutes: 30),
      _session(
        habitId: 'a',
        startedAt: DateTime(2026, 8, 10, 9),
        minutes: 60,
      ),
      _session(habitId: 'a', startedAt: DateTime(2026, 8, 3, 9), minutes: 45),
      _session(habitId: 'a', startedAt: DateTime(2026, 6, 1, 9), minutes: 20),
    ]);

    expect(stats.todaySeconds, 30 * 60);
    expect(stats.weekSeconds, 90 * 60);
    expect(stats.monthSeconds, 135 * 60);
    expect(stats.totalSeconds, 155 * 60);
    expect(stats.sessionCount, 4);
  });

  test('the week starts on the day the user picked', () {
    final sunday = DateTime(2026, 8, 9, 20);
    final monFirst = _stats([
      _session(habitId: 'a', startedAt: sunday, minutes: 25),
    ]);
    final sunFirst = _stats(
      [_session(habitId: 'a', startedAt: sunday, minutes: 25)],
      weekStart: DateTime.sunday,
    );

    expect(monFirst.weekSeconds, 0);
    expect(sunFirst.weekSeconds, 25 * 60);
  });

  test('the series buckets sessions by day inside the week', () {
    final stats = _stats([
      _session(habitId: 'a', startedAt: DateTime(2026, 8, 10, 9), minutes: 60),
      _session(habitId: 'a', startedAt: DateTime(2026, 8, 10, 20), minutes: 30),
      _session(habitId: 'a', startedAt: _now, minutes: 15),
    ]);

    expect(stats.series.length, 7);
    expect(stats.series[0], 90 * 60);
    expect(stats.series[2], 15 * 60);
    expect(stats.rangeSeconds, 105 * 60);
    expect(stats.bestBucket, 0);
  });

  test('the year range buckets by month', () {
    final stats = _stats(
      [
        _session(habitId: 'a', startedAt: DateTime(2026, 2, 3, 9), minutes: 50),
        _session(habitId: 'a', startedAt: _now, minutes: 10),
        _session(habitId: 'a', startedAt: DateTime(2025, 8, 3, 9), minutes: 90),
      ],
      range: FocusRange.year,
    );

    expect(stats.series.length, 12);
    expect(stats.series[1], 50 * 60);
    expect(stats.series[7], 10 * 60);
    expect(stats.rangeSeconds, 60 * 60);
    expect(stats.totalSeconds, 150 * 60);
  });

  test('the month range buckets by calendar week', () {
    final stats = _stats(
      [
        _session(habitId: 'a', startedAt: DateTime(2026, 8, 1, 9), minutes: 10),
        _session(habitId: 'a', startedAt: DateTime(2026, 8, 3, 9), minutes: 20),
      ],
      range: FocusRange.month,
    );

    expect(stats.buckets.first, DateTime(2026, 7, 27));
    expect(stats.buckets.length, 6);
    expect(stats.series[0], 10 * 60);
    expect(stats.series[1], 20 * 60);
  });

  test('time per habit only counts the selected range', () {
    final stats = _stats([
      _session(habitId: 'a', startedAt: _now, minutes: 30),
      _session(habitId: 'b', startedAt: DateTime(2026, 8, 11, 9), minutes: 20),
      _session(habitId: 'b', startedAt: DateTime(2026, 5, 1, 9), minutes: 90),
      _session(habitId: '', startedAt: _now, minutes: 10),
    ]);

    expect(stats.perHabit['a'], 30 * 60);
    expect(stats.perHabit['b'], 20 * 60);
    expect(stats.perHabit[''], 10 * 60);
  });

  test('filtering by habit ignores every other session', () {
    final stats = _stats(
      [
        _session(habitId: 'a', startedAt: _now, minutes: 30),
        _session(habitId: 'b', startedAt: _now, minutes: 90),
      ],
      habitId: 'a',
    );

    expect(stats.totalSeconds, 30 * 60);
    expect(stats.sessionCount, 1);
    expect(stats.averageSeconds, 30 * 60);
  });

  test('an empty history reports zeros instead of dividing by it', () {
    final stats = _stats([]);

    expect(stats.averageSeconds, 0);
    expect(stats.rangeSeconds, 0);
    expect(stats.bestBucket, 0);
  });

  test('the offset walks whole weeks, months and years', () {
    final sessions = [
      _session(habitId: 'a', startedAt: _now, minutes: 30),
      _session(
        habitId: 'a',
        startedAt: _now.subtract(const Duration(days: 7)),
        minutes: 40,
      ),
      _session(habitId: 'a', startedAt: DateTime(2026, 7, 3), minutes: 50),
      _session(habitId: 'a', startedAt: DateTime(2025, 5, 9), minutes: 60),
    ];

    expect(_stats(sessions).rangeSeconds, 30 * 60);
    expect(_stats(sessions, offset: -1).rangeSeconds, 40 * 60);
    expect(_stats(sessions, offset: -1).rangeCount, 1);

    final lastMonth = _stats(sessions, range: FocusRange.month, offset: -1);
    expect(lastMonth.buckets.first, DateTime(2026, 6, 29));
    expect(lastMonth.rangeSeconds, 50 * 60);

    final lastYear = _stats(sessions, range: FocusRange.year, offset: -1);
    expect(lastYear.buckets.first.year, 2025);
    expect(lastYear.rangeSeconds, 60 * 60);
    expect(lastYear.series[4], 60 * 60);
  });

  test('a period with nothing in it reports zeros, not the whole history', () {
    final stats = _stats(
      [_session(habitId: 'a', startedAt: _now, minutes: 30)],
      offset: -3,
    );

    expect(stats.rangeSeconds, 0);
    expect(stats.rangeCount, 0);
    expect(stats.totalSeconds, 30 * 60);
  });

  test('streaks use the logical focus day at the configured cutoff', () {
    addTearDown(() => AppClock.cutoffHour = 0);
    AppClock.cutoffHour = 4;

    final stats = FocusStats.compute(
      sessions: [
        _session(
          habitId: 'a',
          startedAt: DateTime(2026, 8, 12, 1, 30),
          minutes: 30,
        ),
        _session(
          habitId: 'a',
          startedAt: DateTime(2026, 8, 11, 4, 30),
          minutes: 30,
        ),
      ],
      range: FocusRange.week,
      now: DateTime(2026, 8, 12, 2),
      weekStart: DateTime.monday,
    );

    expect(stats.currentStreak, 1);
    expect(stats.longestStreak, 1);
  });

  test('slices split across cutoffHour = 4 with pauses credit both days and preserve totals', () {
    addTearDown(() => AppClock.cutoffHour = 0);
    AppClock.cutoffHour = 4;

    final session = FocusSession(
      id: 'split-pause',
      habitId: 'a',
      targetMinutes: 50,
      pauseSeconds: 1200, // 20 min pause over 70 min span -> 50 min focus
      completed: true,
      startedAt: DateTime(2026, 8, 11, 3, 0),
      endedAt: DateTime(2026, 8, 11, 4, 10),
    );

    final pieces = session.slices();
    expect(pieces.length, 2);
    expect(pieces[0].countedOn, DateTime(2026, 8, 10));
    expect(pieces[1].countedOn, DateTime(2026, 8, 11));
    expect(pieces[0].seconds, greaterThan(0));
    expect(pieces[1].seconds, greaterThan(0));
    expect(pieces[0].seconds, 2571);
    expect(pieces[1].seconds, 429);
    expect(pieces.fold<int>(0, (sum, p) => sum + p.seconds), session.seconds);
    expect(
      pieces.fold<int>(0, (sum, p) => sum + p.pauseSeconds),
      session.pauseSeconds,
    );
    expect(pieces.map((p) => p.completed), [false, true]);
  });

  test('FocusSession.fromMap normalizes UTC timestamps to local time', () {
    final utcStart = DateTime.utc(2026, 8, 12, 10, 0);
    final utcEnd = DateTime.utc(2026, 8, 12, 10, 30);
    final restored = FocusSession.fromMap({
      'id': 'utc-session',
      'habitId': 'a',
      'targetMinutes': 30,
      'pauseSeconds': 0,
      'completed': true,
      'startedAt': utcStart.toIso8601String(),
      'endedAt': utcEnd.toIso8601String(),
      'schema': 3,
    });

    expect(restored.startedAt.isUtc, isFalse);
    expect(restored.endedAt.isUtc, isFalse);
    expect(restored.startedAt, utcStart.toLocal());
    expect(restored.endedAt, utcEnd.toLocal());
  });

  group('Day of Week averages', () {
    test(
      'excludes incomplete today, clamps to firstSessionDate, and counts completed missed days as zero',
      () {
        final now = DateTime(2026, 8, 12, 18, 30); // Wednesday
        final sessions = [
          // First session on Mon Aug 3 (Aug 1 Sat and Aug 2 Sun are pre-app)
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 3, 9),
            minutes: 60,
          ),
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 4, 9),
            minutes: 40,
          ),
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 10, 9),
            minutes: 30,
          ),
          // Tue Aug 11 missed (counts as 0 in Tuesday denominator)
          // Wed Aug 12 today (must be excluded from both numerator & denominator)
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 12, 10),
            minutes: 120,
          ),
        ];

        final averages = FocusWeekdayAveragesCard.computeAverages(
          sessions: sessions,
          range: DateTimeRange(
            start: DateTime(2026, 8, 1),
            end: DateTime(2026, 8, 13),
          ),
          now: now,
          oldestSession: DateTime(2026, 8, 3),
        );

        // Completed days in [Aug 3, Aug 12): Mon(2), Tue(2), Wed..Sun(1 each)
        expect(averages[DateTime.monday], 2700.0); // (3600 + 1800) / 2
        expect(averages[DateTime.tuesday], 1200.0); // (2400 + 0) / 2
        expect(averages[DateTime.wednesday], 0.0); // Aug 5 = 0, Aug 12 excluded
        expect(averages[DateTime.thursday], 0.0);
        expect(averages[DateTime.friday], 0.0);
        expect(averages[DateTime.saturday], 0.0);
        expect(averages[DateTime.sunday], 0.0);
      },
    );

    test('returns all zeros when the user started today', () {
      final now = DateTime(2026, 8, 12, 18, 30);
      final averages = FocusWeekdayAveragesCard.computeAverages(
        sessions: [
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 12, 10),
            minutes: 45,
          ),
        ],
        range: DateTimeRange(
          start: DateTime(2026, 8, 10),
          end: DateTime(2026, 8, 17),
        ),
        now: now,
        oldestSession: DateTime(2026, 8, 12),
      );

      for (var d = 1; d <= 7; d++) {
        expect(averages[d], 0.0);
      }
    });

    test('past completed month includes all days from firstSessionDate through month end', () {
      final now = DateTime(2026, 8, 12, 18, 30);
      final averages = FocusWeekdayAveragesCard.computeAverages(
        sessions: [
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 7, 23, 9), // Thursday
            minutes: 60,
          ),
          // Thu Jul 30 missed -> counts as 0
        ],
        range: DateTimeRange(
          start: DateTime(2026, 7, 1),
          end: DateTime(2026, 8, 1),
        ),
        now: now,
        oldestSession: DateTime(2026, 7, 23),
      );

      // Completed days in [Jul 23, Aug 1): Thu has Jul 23 & Jul 30 -> 3600 / 2
      expect(averages[DateTime.thursday], 1800.0);
      expect(averages[DateTime.monday], 0.0);
    });
  });

  group('Time of Day breakdown (Option 4A)', () {
    test('allocates single-bucket session to one bucket', () {
      final result = FocusTimeOfDayCard.computeBreakdown(
        sessions: [
          _session(
            habitId: 'a',
            startedAt: DateTime(2026, 8, 10, 10, 0),
            minutes: 30,
          ),
        ],
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 11),
      );

      expect(result.morningSec, 1800);
      expect(result.afternoonSec, 0);
      expect(result.eveningSec, 0);
      expect(result.nightSec, 0);
      expect(result.totalSec, 1800);
    });

    test('allocates multi-bucket session with pauses proportionally', () {
      // 09:00 - 12:00 (3h span, 30m pause -> 9000s focus): 2h Morning, 1h Afternoon
      final session = FocusSession(
        id: 'multi-pause',
        habitId: 'a',
        targetMinutes: 150,
        pauseSeconds: 1800,
        completed: true,
        startedAt: DateTime(2026, 8, 10, 9, 0),
        endedAt: DateTime(2026, 8, 10, 12, 0),
      );

      final result = FocusTimeOfDayCard.computeBreakdown(
        sessions: [session],
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 11),
      );

      expect(result.morningSec, 6000);
      expect(result.afternoonSec, 3000);
      expect(result.eveningSec, 0);
      expect(result.nightSec, 0);
      expect(result.totalSec, 9000);
    });

    test('splits night wrap across midnight between Night and Morning', () {
      // 23:00 - 05:00 (6h = 21600s): 5h Night (23:00-04:00), 1h Morning (04:00-05:00)
      final session = FocusSession(
        id: 'night-wrap',
        habitId: 'a',
        targetMinutes: 360,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime(2026, 8, 10, 23, 0),
        endedAt: DateTime(2026, 8, 11, 5, 0),
      );

      final result = FocusTimeOfDayCard.computeBreakdown(
        sessions: [session],
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 12),
      );

      expect(result.nightSec, 18000);
      expect(result.morningSec, 3600);
      expect(result.afternoonSec, 0);
      expect(result.eveningSec, 0);
      expect(result.totalSec, 21600);
    });

    test('preserves exact totalSec via Largest Remainder rounding for non-divisible ratios', () {
      // 10:59:00 - 11:02:00 (60s Morning, 120s Afternoon), 80s pause -> 100s focus
      final oneThirdTwoThirds = FocusSession(
        id: 'non-divisible-1',
        habitId: 'a',
        targetMinutes: 2,
        pauseSeconds: 80,
        completed: true,
        startedAt: DateTime(2026, 8, 10, 10, 59, 0),
        endedAt: DateTime(2026, 8, 10, 11, 2, 0),
      );
      // 10:59:30 - 11:00:30 (30s Morning, 30s Afternoon), 5s pause -> 55s focus
      final fiftyFiftyOdd = FocusSession(
        id: 'non-divisible-2',
        habitId: 'a',
        targetMinutes: 1,
        pauseSeconds: 5,
        completed: true,
        startedAt: DateTime(2026, 8, 10, 10, 59, 30),
        endedAt: DateTime(2026, 8, 10, 11, 0, 30),
      );

      final res1 = FocusTimeOfDayCard.computeBreakdown(
        sessions: [oneThirdTwoThirds],
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 11),
      );
      expect(res1.morningSec, 33);
      expect(res1.afternoonSec, 67);
      expect(
        res1.morningSec + res1.afternoonSec + res1.eveningSec + res1.nightSec,
        res1.totalSec,
      );
      expect(res1.totalSec, oneThirdTwoThirds.seconds);

      final res2 = FocusTimeOfDayCard.computeBreakdown(
        sessions: [fiftyFiftyOdd],
        start: DateTime(2026, 8, 10),
        end: DateTime(2026, 8, 11),
      );
      expect(res2.morningSec, 28);
      expect(res2.afternoonSec, 27);
      expect(
        res2.morningSec + res2.afternoonSec + res2.eveningSec + res2.nightSec,
        res2.totalSec,
      );
      expect(res2.totalSec, fiftyFiftyOdd.seconds);
    });
  });

  group('FocusController analytics consistency', () {
    useEmptyStore();

    test(
      'FocusController weekdayAverageSeconds, monthWeekdayAverageSeconds, and timeOfDayBreakdown match shared helpers',
      () async {
        final focus = FocusController();
        addTearDown(focus.dispose);

        final now = AppClock.now();
        final today = now.atMidnight;
        final fourDaysAgo = today.addDays(-4);
        final twoDaysAgo = today.addDays(-2);

        await focus.addSession(
          habitId: 'a',
          startedAt: DateTime(fourDaysAgo.year, fourDaysAgo.month, fourDaysAgo.day, 10, 0),
          endedAt: DateTime(fourDaysAgo.year, fourDaysAgo.month, fourDaysAgo.day, 12, 0),
          minutes: 90,
        );
        await focus.addSession(
          habitId: 'a',
          startedAt: DateTime(twoDaysAgo.year, twoDaysAgo.month, twoDaysAgo.day, 14, 0),
          minutes: 30,
        );
        // Incomplete today session
        await focus.addSession(
          habitId: 'a',
          startedAt: DateTime(today.year, today.month, today.day, 9, 0),
          minutes: 45,
        );

        final allTimeCard = FocusWeekdayAveragesCard.computeAverages(
          sessions: focus.sessions,
          range: DateTimeRange(start: fourDaysAgo, end: today.addDays(1)),
          now: now,
          oldestSession: focus.firstSessionDate,
        );
        expect(focus.weekdayAverageSeconds, allTimeCard);

        final monthStart = DateTime(now.year, now.month, 1);
        final monthEnd = DateTime(now.year, now.month + 1, 1);
        final monthCard = FocusWeekdayAveragesCard.computeAverages(
          sessions: focus.sessions,
          range: DateTimeRange(start: monthStart, end: monthEnd),
          now: now,
          oldestSession: focus.firstSessionDate,
        );
        expect(focus.monthWeekdayAverageSeconds(offset: 0, now: now), monthCard);

        final weekStartAt = today.startOfWeek(DateTime.monday);
        final weekEndAt = weekStartAt.addDays(7);
        final todCard = FocusTimeOfDayCard.computeBreakdown(
          sessions: focus.sessions,
          start: weekStartAt,
          end: weekEndAt,
        );
        final todController = focus.timeOfDayBreakdown(
          period: 'week',
          now: now,
          weekStart: DateTime.monday,
        );
        expect(todController, todCard);
      },
    );
  });

  group('Best Focus Day (longestDayDate) regression', () {
    test('UTC-stored, late-night, and cross-cutoff sessions report exact logical day', () {
      addTearDown(() => AppClock.cutoffHour = 0);
      AppClock.cutoffHour = 4;

      final lateNightLocalStart = DateTime(2026, 8, 11, 1, 30);
      final lateNightLocalEnd = DateTime(2026, 8, 11, 3, 0); // 90m -> logical Aug 10
      final utcRestored = FocusSession.fromMap({
        'id': 'utc-late',
        'habitId': 'a',
        'targetMinutes': 90,
        'pauseSeconds': 0,
        'completed': true,
        'startedAt': lateNightLocalStart.toUtc().toIso8601String(),
        'endedAt': lateNightLocalEnd.toUtc().toIso8601String(),
        'schema': 3,
      });

      final crossCutoff = FocusSession(
        id: 'cross-cutoff',
        habitId: 'a',
        targetMinutes: 90,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime(2026, 8, 11, 3, 0),
        endedAt: DateTime(2026, 8, 11, 4, 30), // 60m on Aug 10, 30m on Aug 11
      );

      final daytimeAug11 = _session(
        habitId: 'a',
        startedAt: DateTime(2026, 8, 11, 10, 0),
        minutes: 45, // 30 + 45 = 75m on Aug 11 vs 90 + 60 = 150m on Aug 10
      );

      final stats = FocusStats.compute(
        sessions: [utcRestored, crossCutoff, daytimeAug11],
        range: FocusRange.week,
        now: DateTime(2026, 8, 12, 12, 0),
        weekStart: DateTime.monday,
      );

      expect(stats.longestDayDate, DateTime(2026, 8, 10));
      expect(stats.longestDaySeconds, 150 * 60);
    });

    test('session ending exactly at midnight counts on the preceding logical day', () {
      addTearDown(() => AppClock.cutoffHour = 0);
      AppClock.cutoffHour = 0;

      final endsAtMidnight = FocusSession(
        id: 'ends-midnight',
        habitId: 'a',
        targetMinutes: 60,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime(2026, 8, 10, 23, 0),
        endedAt: DateTime(2026, 8, 11, 0, 0),
      );

      final stats = FocusStats.compute(
        sessions: [endsAtMidnight],
        range: FocusRange.week,
        now: DateTime(2026, 8, 12, 12, 0),
        weekStart: DateTime.monday,
      );

      expect(stats.longestDayDate, DateTime(2026, 8, 10));
      expect(stats.longestDaySeconds, 3600);
    });
  });

  group('Multi-label splitting with strict habit isolation', () {
    test('perLabel splits 3h equally while perHabit retains 100% of focused time', () {
      final threeHourMultiLabel = FocusSession(
        id: 'multi-3h',
        habitId: 'h1',
        targetMinutes: 180,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime(2026, 8, 12, 9, 0),
        endedAt: DateTime(2026, 8, 12, 12, 0),
        labelIds: const ['deep', 'code'],
      );
      final singleLabel = FocusSession(
        id: 'single-30m',
        habitId: 'h2',
        targetMinutes: 30,
        pauseSeconds: 0,
        completed: true,
        startedAt: DateTime(2026, 8, 12, 13, 0),
        endedAt: DateTime(2026, 8, 12, 13, 30),
        labelIds: const ['read'],
      );

      final stats = _stats([threeHourMultiLabel, singleLabel]);

      expect(stats.perHabit['h1'], 10800);
      expect(stats.perHabit['h2'], 1800);
      expect(stats.perLabel, {
        'deep': 5400,
        'code': 5400,
        'read': 1800,
      });
    });
  });
}
