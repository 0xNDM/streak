import 'package:flutter_test/flutter_test.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_timeframe.dart';
import 'package:streak/features/focus/widgets/focus_analytics_widgets.dart';

void main() {
  group('computeIntensityAlpha', () {
    test('returns 0.30 for intensity <= 20%', () {
      expect(computeIntensityAlpha(0), closeTo(0.30, 0.0001));
      expect(computeIntensityAlpha(5), closeTo(0.30, 0.0001));
      expect(computeIntensityAlpha(10), closeTo(0.30, 0.0001));
      expect(computeIntensityAlpha(20), closeTo(0.30, 0.0001));
      expect(computeIntensityAlpha(-10), closeTo(0.30, 0.0001));
    });

    test('returns 1.0 for intensity >= 90%', () {
      expect(computeIntensityAlpha(90), closeTo(1.0, 0.0001));
      expect(computeIntensityAlpha(95), closeTo(1.0, 0.0001));
      expect(computeIntensityAlpha(100), closeTo(1.0, 0.0001));
      expect(computeIntensityAlpha(120), closeTo(1.0, 0.0001));
    });

    test('scales linearly between 20% and 90%', () {
      // At 55% (midpoint of 20 and 90): 0.30 + ((55 - 20) / 70) * 0.70 = 0.30 + 0.35 = 0.65
      expect(computeIntensityAlpha(55), closeTo(0.65, 0.0001));

      // At 37.5%: 0.30 + (17.5 / 70) * 0.70 = 0.30 + 0.175 = 0.475
      expect(computeIntensityAlpha(37.5), closeTo(0.475, 0.0001));

      // At 72.5%: 0.30 + (52.5 / 70) * 0.70 = 0.30 + 0.525 = 0.825
      expect(computeIntensityAlpha(72.5), closeTo(0.825, 0.0001));
    });

    test('evaluates FocusSession intensity correctly', () {
      // 50 min session with 10 min pause: span = 60 min, focus = 50 min -> efficiency = 50/60 = 83%
      final now = DateTime(2026, 11, 1, 12, 0);
      final session = FocusSession(
        id: 'test',
        habitId: '',
        completed: true,
        startedAt: now.subtract(const Duration(minutes: 60)),
        endedAt: now,
        pauseSeconds: 600, // 10 min
        targetMinutes: 50,
      );

      expect(session.intensityPercent, 83);
      final alpha = computeIntensityAlpha(session.intensityPercent);
      // 0.30 + ((83 - 20) / 70) * 0.70 = 0.30 + 0.63 = 0.93
      expect(alpha, closeTo(0.93, 0.0001));
    });
  });

  group('Weekly Timeline navigation & 52-week bounds', () {
    final now = DateTime(2026, 11, 1, 12, 0);

    test('dropdown has exactly 52 week options (offset 0 down to -51)', () {
      const selection = FocusTimeframeSelection(timeframe: FocusTimeframe.week);
      final options = selection.availableOptions(now: now, weekStart: 1);

      expect(options.length, 52);
      expect(options.first.offset, 0);
      expect(options.last.offset, -51);
    });

    test('next navigation is disabled at offset 0 (current week)', () {
      const currentWeek = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: 0,
      );

      expect(currentWeek.canGoNext, isFalse);
      expect(currentWeek.canGoPrevious(now: now), isTrue);
    });

    test('previous navigation is disabled at offset -51 (oldest allowed week)', () {
      const oldestWeek = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -51,
      );

      expect(oldestWeek.canGoNext, isTrue);
      expect(oldestWeek.canGoPrevious(now: now), isFalse);
    });

    test('both directions are allowed for intermediate past weeks', () {
      const pastWeek = FocusTimeframeSelection(
        timeframe: FocusTimeframe.week,
        offset: -20,
      );

      expect(pastWeek.canGoNext, isTrue);
      expect(pastWeek.canGoPrevious(now: now), isTrue);
    });
  });

  group('Logical-day weekly timeline helpers', () {
    test('logicalTimelineLabels rotates 4-hour markers for cutoffHour = 4 and 0', () {
      expect(
        logicalTimelineLabels(4),
        ['04:00', '08:00', '12:00', '16:00', '20:00', '00:00', '04:00'],
      );
      expect(
        logicalTimelineLabels(0),
        ['00:00', '04:00', '08:00', '12:00', '16:00', '20:00', '24:00'],
      );
    });

    test('logicalMinutesFromCutoff maps post-midnight times to the right end when cutoffHour = 4', () {
      expect(
        logicalMinutesFromCutoff(DateTime(2026, 11, 1, 4, 0), 4),
        0,
      );
      expect(
        logicalMinutesFromCutoff(DateTime(2026, 11, 1, 1, 0), 4),
        21 * 60,
      );
      expect(
        logicalMinutesFromCutoff(DateTime(2026, 11, 1, 3, 59), 4),
        23 * 60 + 59,
      );
      expect(
        logicalMinutesFromCutoff(DateTime(2026, 11, 1, 20, 0), 4),
        16 * 60,
      );
      expect(
        logicalMinutesFromCutoff(DateTime(2026, 11, 1, 1, 0), 0),
        60,
      );
    });
  });
}
