import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_timeframe.dart';

/// Splits [totalSeconds] equally across unique, trimmed, non-empty [labelIds]
/// while preserving insertion order and distributing remainder seconds (+1s) to
/// the earliest labels so the sum of returned values always equals [totalSeconds].
Map<String, int> splitDurationAcrossLabels(
  int totalSeconds,
  Iterable<String> labelIds,
) {
  if (totalSeconds <= 0) return const {};

  final unique = <String>[];
  final seen = <String>{};
  for (final rawId in labelIds) {
    final id = rawId.trim();
    if (id.isNotEmpty && seen.add(id)) {
      unique.add(id);
    }
  }

  if (unique.isEmpty) return const {};
  if (unique.length == 1) return {unique.first: totalSeconds};

  final count = unique.length;
  final base = totalSeconds ~/ count;
  final remainder = totalSeconds % count;
  return {
    for (var i = 0; i < count; i++) unique[i]: base + (i < remainder ? 1 : 0),
  };
}

enum FocusRange { week, month, year }

@immutable
class FocusStats {
  const FocusStats({
    required this.todaySeconds,
    required this.weekSeconds,
    required this.previousWeekSeconds,
    required this.monthSeconds,
    required this.totalSeconds,
    required this.sessionCount,
    required this.longestSessionSeconds,
    required this.longestDaySeconds,
    required this.longestDayDate,
    required this.currentStreak,
    required this.longestStreak,
    required this.buckets,
    required this.series,
    required this.perHabit,
    required this.rangeCount,
    this.perLabel = const {},
    this.timeframe,
  });

  final int todaySeconds;
  final int weekSeconds;
  final int previousWeekSeconds;
  final int monthSeconds;
  final int totalSeconds;
  final int sessionCount;
  final int longestSessionSeconds;
  final int longestDaySeconds;
  final DateTime? longestDayDate;
  final int currentStreak;
  final int longestStreak;
  final List<DateTime> buckets;
  final List<int> series;
  final Map<String, int> perHabit;
  final Map<String, int> perLabel;
  final int rangeCount;
  final FocusTimeframe? timeframe;

  double get weeklyChangePercent {
    if (previousWeekSeconds == 0) return weekSeconds > 0 ? 100.0 : 0.0;
    return ((weekSeconds - previousWeekSeconds) / previousWeekSeconds) * 100.0;
  }

  List<MapEntry<String, int>> get labelRanking =>
      (perLabel.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(8)
          .toList();

  int get averageSeconds =>
      sessionCount == 0 ? 0 : totalSeconds ~/ sessionCount;

  int get rangeSeconds => series.fold(0, (sum, value) => sum + value);

  int get bestBucket {
    var best = 0;
    for (var i = 1; i < series.length; i++) {
      if (series[i] > series[best]) best = i;
    }
    return best;
  }

  static List<DateTime> _bucketsFor(
    FocusRange range,
    DateTime today,
    int weekStart,
    int offset,
  ) {
    switch (range) {
      case FocusRange.week:
        final first = today.startOfWeek(weekStart).addDays(offset * 7);
        return [for (var i = 0; i < 7; i++) first.addDays(i)];
      case FocusRange.month:
        final anchor = DateTime(today.year, today.month + offset);
        final first = DateTime(anchor.year, anchor.month, 1)
            .startOfWeek(weekStart);
        final last = DateTime(anchor.year, anchor.month + 1, 0);
        final weekCount = ((last.epochDay - first.epochDay) ~/ 7) + 1;
        return [
          for (var i = 0; i < weekCount; i++) first.addDays(i * 7),
        ];
      case FocusRange.year:
        final year = today.year + offset;
        return [for (var m = 1; m <= 12; m++) DateTime(year, m)];
    }
  }

  static List<DateTime> _bucketsForTimeframe(
    FocusTimeframe timeframe,
    DateTime today,
    int weekStart,
    int offset,
    DateTime? oldestSession,
    List<FocusSession> sessions,
  ) {
    switch (timeframe) {
      case FocusTimeframe.last30Days:
        final start = today.addDays(-29);
        return [for (var i = 0; i < 30; i++) start.addDays(i)];
      case FocusTimeframe.week:
        final first = today.startOfWeek(weekStart).addDays(offset * 7);
        return [for (var i = 0; i < 7; i++) first.addDays(i)];
      case FocusTimeframe.month:
        final anchor = DateTime(today.year, today.month + offset);
        final first = DateTime(anchor.year, anchor.month, 1)
            .startOfWeek(weekStart);
        final last = DateTime(anchor.year, anchor.month + 1, 0);
        final weekCount = ((last.epochDay - first.epochDay) ~/ 7) + 1;
        return [
          for (var i = 0; i < weekCount; i++) first.addDays(i * 7),
        ];
      case FocusTimeframe.year:
        final year = today.year + offset;
        return [for (var m = 1; m <= 12; m++) DateTime(year, m)];
      case FocusTimeframe.allTime:
        var earliest = oldestSession?.atMidnight ?? today.addDays(-365);
        if (sessions.isNotEmpty) {
          for (final s in sessions) {
            final d = s.countedOn.atMidnight;
            if (d.isBefore(earliest)) earliest = d;
          }
        }
        if (!earliest.isBefore(today)) earliest = today.addDays(-365);
        final startMonth = DateTime(earliest.year, earliest.month, 1);
        final endMonth = DateTime(today.year, today.month, 1);
        final count = ((endMonth.year - startMonth.year) * 12 +
                (endMonth.month - startMonth.month) +
                1)
            .clamp(1, 1200);
        return [
          for (var i = 0; i < count; i++)
            DateTime(startMonth.year, startMonth.month + i),
        ];
    }
  }

  static FocusStats compute({
    required List<FocusSession> sessions,
    FocusRange? range,
    FocusTimeframe? timeframe,
    required DateTime now,
    required int weekStart,
    String? habitId,
    int offset = 0,
    DateTime? oldestSession,
  }) {
    final effectiveRange = timeframe == null ? (range ?? FocusRange.week) : null;
    final scoped = habitId == null
        ? sessions
        : sessions.where((s) => s.habitId == habitId).toList();
    final scopedSlices = [
      for (final session in scoped) ...session.slices(),
    ];

    final today = now.atMidnight;
    final weekFrom = today.startOfWeek(weekStart);
    final monthAnchor = DateTime(today.year, today.month + offset);
    final buckets = timeframe != null
        ? _bucketsForTimeframe(
            timeframe,
            today,
            weekStart,
            offset,
            oldestSession,
            scoped,
          )
        : _bucketsFor(effectiveRange!, today, weekStart, offset);
    final series = List<int>.filled(buckets.length, 0);
    final perHabit = <String, int>{};
    final perLabel = <String, int>{};

    final todayIndex = today.epochDay;
    final weekIndex = weekFrom.epochDay;
    final firstBucket = buckets.first.epochDay;
    final bucketYear = buckets.first.year;

    var rangeCount = 0;
    var todaySeconds = 0;
    var weekSeconds = 0;
    var previousWeekSeconds = 0;
    var monthSeconds = 0;
    var totalSeconds = 0;
    var longestSession = 0;

    final perDayMap = <int, int>{};
    final perDayDateMap = <int, DateTime>{};

    for (final session in scoped) {
      totalSeconds += session.seconds;
      if (session.seconds > longestSession) longestSession = session.seconds;
    }

    for (final session in scopedSlices) {
      final day = session.countedOn;
      final epoch = day.epochDay;
      final sec = session.seconds;

      // Accumulate per day
      perDayMap[epoch] = (perDayMap[epoch] ?? 0) + sec;
      perDayDateMap[epoch] ??= day;

      if (epoch == todayIndex) todaySeconds += sec;
      final weekOffset = epoch - weekIndex;
      if (weekOffset >= 0 && weekOffset < 7) weekSeconds += sec;
      if (weekOffset >= -7 && weekOffset < 0) previousWeekSeconds += sec;

      if (day.year == today.year && day.month == today.month) {
        monthSeconds += sec;
      }

      final int index;
      if (timeframe != null) {
        switch (timeframe) {
          case FocusTimeframe.last30Days:
          case FocusTimeframe.week:
            index = epoch - firstBucket;
            break;
          case FocusTimeframe.month:
            if (day.year == monthAnchor.year &&
                day.month == monthAnchor.month) {
              index = ((day.startOfWeek(weekStart).epochDay - firstBucket) ~/ 7)
                  .clamp(0, buckets.length - 1);
            } else {
              index = -1;
            }
            break;
          case FocusTimeframe.year:
            index = (day.year == bucketYear ? day.month - 1 : -1);
            break;
          case FocusTimeframe.allTime:
            index = (day.year - buckets.first.year) * 12 +
                (day.month - buckets.first.month);
            break;
        }
      } else {
        if (effectiveRange == FocusRange.year) {
          index = (day.year == bucketYear ? day.month - 1 : -1);
        } else if (effectiveRange == FocusRange.month) {
          if (day.year == monthAnchor.year &&
              day.month == monthAnchor.month) {
            index = ((day.startOfWeek(weekStart).epochDay - firstBucket) ~/ 7)
                .clamp(0, buckets.length - 1);
          } else {
            index = -1;
          }
        } else {
          index = epoch - firstBucket;
        }
      }

      if (index >= 0 && index < buckets.length) {
        rangeCount++;
        series[index] += sec;
      }

      perHabit[session.habitId] =
          (perHabit[session.habitId] ?? 0) + sec;

      splitDurationAcrossLabels(sec, session.labelIds).forEach((labelId, share) {
        perLabel[labelId] = (perLabel[labelId] ?? 0) + share;
      });
    }

    // Longest day
    var longestDaySec = 0;
    DateTime? longestDayDate;
    perDayMap.forEach((epoch, sec) {
      if (sec > longestDaySec) {
        longestDaySec = sec;
        longestDayDate = perDayDateMap[epoch];
      }
    });

    final streaks = focusStreaks(scopedSlices, now: now);

    return FocusStats(
      todaySeconds: todaySeconds,
      weekSeconds: weekSeconds,
      previousWeekSeconds: previousWeekSeconds,
      monthSeconds: monthSeconds,
      totalSeconds: totalSeconds,
      sessionCount: scoped.length,
      longestSessionSeconds: longestSession,
      longestDaySeconds: longestDaySec,
      longestDayDate: longestDayDate,
      currentStreak: streaks.current,
      longestStreak: streaks.longest,
      buckets: buckets,
      series: series,
      perHabit: perHabit,
      perLabel: perLabel,
      rangeCount: rangeCount,
      timeframe: timeframe,
    );
  }
}

/// Computes average focus seconds per ISO weekday (`1..7`) over completed days
/// in `[max(range.start, firstSessionDate), min(range.end, today))`.
///
/// Days strictly before `firstSessionDate` do not dilute the denominator, while
/// missed/rest days on or after `firstSessionDate` and before `today` count as
/// `0` seconds. In-progress `today` is excluded from both numerator and
/// denominator.
Map<int, double> computeWeekdayAverages({
  required List<FocusSession> sessions,
  required DateTimeRange range,
  required DateTime now,
  DateTime? oldestSession,
}) {
  final empty = <int, double>{for (var i = 1; i <= 7; i++) i: 0.0};
  if (sessions.isEmpty) return empty;

  final sliced = <FocusSession>[
    for (final session in sessions) ...session.slices(),
  ];
  if (sliced.isEmpty) return empty;

  var firstDay = oldestSession?.atMidnight;
  if (firstDay == null) {
    for (final slice in sliced) {
      final d = slice.countedOn.atMidnight;
      if (firstDay == null || d.isBefore(firstDay)) {
        firstDay = d;
      }
    }
  }
  if (firstDay == null) return empty;

  final rawStart = range.start.atMidnight;
  final effectiveStart = firstDay.isAfter(rawStart) ? firstDay : rawStart;
  final today = now.atMidnight;
  final rawEnd = range.end.atMidnight;
  final exclusiveEnd = rawEnd.isBefore(today) ? rawEnd : today;

  if (!effectiveStart.isBefore(exclusiveEnd)) return empty;

  final weekdayOccurrences = <int, int>{for (var i = 1; i <= 7; i++) i: 0};
  var cursor = effectiveStart;
  while (cursor.isBefore(exclusiveEnd)) {
    weekdayOccurrences[cursor.weekday] =
        (weekdayOccurrences[cursor.weekday] ?? 0) + 1;
    cursor = cursor.addDays(1);
  }

  final weekdayTotals = <int, int>{for (var i = 1; i <= 7; i++) i: 0};
  for (final slice in sliced) {
    final d = slice.countedOn.atMidnight;
    if (!d.isBefore(effectiveStart) && d.isBefore(exclusiveEnd)) {
      weekdayTotals[d.weekday] =
          (weekdayTotals[d.weekday] ?? 0) + slice.seconds;
    }
  }

  return {
    for (var i = 1; i <= 7; i++)
      i: (weekdayOccurrences[i] ?? 0) == 0
          ? 0.0
          : (weekdayTotals[i] ?? 0) / weekdayOccurrences[i]!,
  };
}

int _timeOfDayBucketIndex(int hour) {
  if (hour >= 4 && hour < 11) return 0; // Morning: 04:00 - 11:00
  if (hour >= 11 && hour < 17) return 1; // Afternoon: 11:00 - 17:00
  if (hour >= 17 && hour < 22) return 2; // Evening: 17:00 - 22:00
  return 3; // Night: 22:00 - 04:00
}

/// Allocates each slice's focus seconds across local time-of-day buckets
/// proportionally to its wall-clock overlap with each bucket (Option 4A),
/// using Largest Remainder (Hamilton) rounding to preserve integer totals.
({
  int morningSec,
  int afternoonSec,
  int eveningSec,
  int nightSec,
  int totalSec,
}) computeTimeOfDayBreakdown({
  required List<FocusSession> sessions,
  DateTime? start,
  DateTime? end,
}) {
  final totals = [0, 0, 0, 0];

  for (final session in sessions) {
    for (final slice in session.slices()) {
      final sec = slice.seconds;
      if (sec <= 0) continue;

      final dt = slice.countedOn.atMidnight;
      if (start != null && dt.isBefore(start)) continue;
      if (end != null && !dt.isBefore(end)) continue;

      final localStart = slice.startedAt.toLocal();
      final localEnd = slice.endedAt.toLocal();

      if (!localEnd.isAfter(localStart)) {
        totals[_timeOfDayBucketIndex(localStart.hour)] += sec;
        continue;
      }

      final overlaps = [0, 0, 0, 0];
      var cursor = localStart;
      while (cursor.isBefore(localEnd)) {
        final y = cursor.year;
        final m = cursor.month;
        final d = cursor.day;
        final boundaries = [
          DateTime(y, m, d, 4),
          DateTime(y, m, d, 11),
          DateTime(y, m, d, 17),
          DateTime(y, m, d, 22),
          DateTime(y, m, d + 1),
        ];
        var nextBoundary = boundaries.last;
        for (final b in boundaries) {
          if (b.isAfter(cursor)) {
            nextBoundary = b;
            break;
          }
        }
        final segEnd =
            nextBoundary.isBefore(localEnd) ? nextBoundary : localEnd;
        final overlapMs = segEnd.difference(cursor).inMilliseconds;
        if (overlapMs > 0) {
          overlaps[_timeOfDayBucketIndex(cursor.hour)] += overlapMs;
        }
        if (!segEnd.isAfter(cursor)) break;
        cursor = segEnd;
      }

      final totalOverlap =
          overlaps[0] + overlaps[1] + overlaps[2] + overlaps[3];
      if (totalOverlap <= 0) {
        totals[_timeOfDayBucketIndex(localStart.hour)] += sec;
        continue;
      }

      final totalOverlapBig = BigInt.from(totalOverlap);
      final secBig = BigInt.from(sec);
      final baseAlloc = List<int>.filled(4, 0);
      final remainders = List<BigInt>.filled(4, BigInt.zero);
      var allocatedSum = 0;

      for (var i = 0; i < 4; i++) {
        final num = secBig * BigInt.from(overlaps[i]);
        final q = (num ~/ totalOverlapBig).toInt();
        baseAlloc[i] = q;
        remainders[i] = num % totalOverlapBig;
        allocatedSum += q;
      }

      final leftover = sec - allocatedSum;
      if (leftover > 0) {
        final order = [0, 1, 2, 3]
          ..sort((a, b) {
            final cmp = remainders[b].compareTo(remainders[a]);
            return cmp != 0 ? cmp : a.compareTo(b);
          });
        for (var i = 0; i < leftover; i++) {
          baseAlloc[order[i]]++;
        }
      }

      for (var i = 0; i < 4; i++) {
        totals[i] += baseAlloc[i];
      }
    }
  }

  return (
    morningSec: totals[0],
    afternoonSec: totals[1],
    eveningSec: totals[2],
    nightSec: totals[3],
    totalSec: totals[0] + totals[1] + totals[2] + totals[3],
  );
}
