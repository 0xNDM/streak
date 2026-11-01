import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:streak/core/extensions/date_extensions.dart';

enum FocusTimeframe {
  last30Days,
  week,
  month,
  year,
  allTime,
}

@immutable
class FocusTimeframeOption {
  const FocusTimeframeOption({
    required this.offset,
    required this.label,
  });

  final int offset;
  final String label;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FocusTimeframeOption &&
          runtimeType == other.runtimeType &&
          offset == other.offset &&
          label == other.label;

  @override
  int get hashCode => Object.hash(offset, label);

  @override
  String toString() => 'FocusTimeframeOption(offset: $offset, label: $label)';
}

@immutable
class FocusTimeframeSelection {
  const FocusTimeframeSelection({
    required this.timeframe,
    this.offset = 0,
  }) : assert(offset <= 0, 'Offset cannot be positive (no future navigation)');

  final FocusTimeframe timeframe;
  final int offset;

  FocusTimeframeSelection copyWith({
    FocusTimeframe? timeframe,
    int? offset,
  }) {
    final nextOffset = offset ?? this.offset;
    return FocusTimeframeSelection(
      timeframe: timeframe ?? this.timeframe,
      offset: nextOffset > 0 ? 0 : nextOffset,
    );
  }

  bool get canNavigate =>
      timeframe == FocusTimeframe.week ||
      timeframe == FocusTimeframe.month ||
      timeframe == FocusTimeframe.year;

  bool get canGoNext => canNavigate && offset < 0;

  bool canGoPrevious({
    required DateTime now,
    DateTime? oldestSession,
    int weekStart = 1,
  }) =>
      canNavigate &&
      offset >
          minOffset(
            now: now,
            oldestSession: oldestSession,
            weekStart: weekStart,
          );

  int minOffset({
    required DateTime now,
    DateTime? oldestSession,
    int weekStart = 1,
  }) {
    switch (timeframe) {
      case FocusTimeframe.week:
        if (oldestSession == null) return 0;
        final oldestWeekStart = oldestSession.startOfWeek(weekStart).atMidnight;
        final currentWeekStart = now.startOfWeek(weekStart).atMidnight;
        if (!oldestWeekStart.isBefore(currentWeekStart)) return 0;
        final diffDays = currentWeekStart.difference(oldestWeekStart).inDays;
        final weeks = (diffDays / 7).floor();
        return -weeks.clamp(0, 51);
      case FocusTimeframe.month:
        if (oldestSession == null) return 0;
        final months =
            (now.year - oldestSession.year) * 12 + (now.month - oldestSession.month);
        if (months <= 0) return 0;
        return -months.clamp(0, 11);
      case FocusTimeframe.year:
        final oldestYear = oldestSession?.year ?? now.year;
        return oldestYear < now.year ? oldestYear - now.year : 0;
      case FocusTimeframe.last30Days:
      case FocusTimeframe.allTime:
        return 0;
    }
  }

  DateTimeRange dateRange({
    required DateTime now,
    required int weekStart,
    DateTime? oldestSession,
  }) {
    final today = now.atMidnight;
    switch (timeframe) {
      case FocusTimeframe.last30Days:
        return DateTimeRange(
          start: today.addDays(-29),
          end: today.addDays(1),
        );
      case FocusTimeframe.week:
        final start = today.startOfWeek(weekStart).addDays(offset * 7).atMidnight;
        return DateTimeRange(
          start: start,
          end: start.addDays(7),
        );
      case FocusTimeframe.month:
        final anchor = DateTime(now.year, now.month + offset);
        final start = DateTime(anchor.year, anchor.month, 1).atMidnight;
        final end = DateTime(anchor.year, anchor.month + 1, 1).atMidnight;
        return DateTimeRange(start: start, end: end);
      case FocusTimeframe.year:
        final anchorYear = now.year + offset;
        final start = DateTime(anchorYear, 1, 1).atMidnight;
        final end = DateTime(anchorYear + 1, 1, 1).atMidnight;
        return DateTimeRange(start: start, end: end);
      case FocusTimeframe.allTime:
        var start = oldestSession?.atMidnight ?? today.addDays(-365);
        final end = today.addDays(1);
        if (!start.isBefore(end)) {
          start = end.addDays(-1);
        }
        return DateTimeRange(start: start, end: end);
    }
  }

  /// Calculates the ISO 8601 week number for the 7-day period starting at [start].
  ///
  /// Uses the ISO 8601 Thursday rule: the week number is the ISO week of the
  /// Thursday that falls within this 7-day window. Works regardless of whether
  /// [weekStart] is Monday (1), Saturday (6), or Sunday (7).
  static int isoWeekNumber(DateTime start) {
    final daysUntilThursday = (DateTime.thursday - start.weekday + 7) % 7;
    final thursday = start.addDays(daysUntilThursday).atMidnight;

    final jan4 = DateTime(thursday.year, 1, 4).atMidnight;
    final jan4DaysFromMon = (jan4.weekday - DateTime.monday + 7) % 7;
    final firstThursdayOfYear = jan4.addDays(-jan4DaysFromMon + 3);

    final dayDiff = thursday.epochDay - firstThursdayOfYear.epochDay;
    return 1 + (dayDiff ~/ 7);
  }

  String formatPeriod({
    required DateTime now,
    required int weekStart,
    DateTime? oldestSession,
    String? locale,
  }) {
    final range = dateRange(
      now: now,
      weekStart: weekStart,
      oldestSession: oldestSession,
    );

    switch (timeframe) {
      case FocusTimeframe.last30Days:
        return 'Last 30 Days';
      case FocusTimeframe.allTime:
        return 'All Time';
      case FocusTimeframe.year:
        return '${range.start.year}';
      case FocusTimeframe.month:
        return DateFormat.yMMMM(locale).format(range.start);
      case FocusTimeframe.week:
        final isoWeek = isoWeekNumber(range.start);
        final endInclusive = range.end.subtract(const Duration(days: 1));
        final startFmt = DateFormat.MMMd(locale).format(range.start);
        final endFmt = DateFormat.MMMd(locale).format(endInclusive);
        return 'W$isoWeek $startFmt - $endFmt';
    }
  }

  List<FocusTimeframeOption> availableOptions({
    required DateTime now,
    required int weekStart,
    DateTime? oldestSession,
    String? locale,
  }) {
    switch (timeframe) {
      case FocusTimeframe.last30Days:
        return [
          FocusTimeframeOption(
            offset: 0,
            label: formatPeriod(
              now: now,
              weekStart: weekStart,
              oldestSession: oldestSession,
              locale: locale,
            ),
          ),
        ];
      case FocusTimeframe.allTime:
        return [
          FocusTimeframeOption(
            offset: 0,
            label: formatPeriod(
              now: now,
              weekStart: weekStart,
              oldestSession: oldestSession,
              locale: locale,
            ),
          ),
        ];
      case FocusTimeframe.week:
        final minWeek = minOffset(
          now: now,
          oldestSession: oldestSession,
          weekStart: weekStart,
        );
        return [
          for (var o = 0; o >= minWeek; o--)
            FocusTimeframeOption(
              offset: o,
              label: FocusTimeframeSelection(
                timeframe: FocusTimeframe.week,
                offset: o,
              ).formatPeriod(
                now: now,
                weekStart: weekStart,
                oldestSession: oldestSession,
                locale: locale,
              ),
            ),
        ];
      case FocusTimeframe.month:
        final minMonth = minOffset(
          now: now,
          oldestSession: oldestSession,
          weekStart: weekStart,
        );
        return [
          for (var o = 0; o >= minMonth; o--)
            FocusTimeframeOption(
              offset: o,
              label: FocusTimeframeSelection(
                timeframe: FocusTimeframe.month,
                offset: o,
              ).formatPeriod(
                now: now,
                weekStart: weekStart,
                oldestSession: oldestSession,
                locale: locale,
              ),
            ),
        ];
      case FocusTimeframe.year:
        final minYear = minOffset(
          now: now,
          oldestSession: oldestSession,
          weekStart: weekStart,
        );
        return [
          for (var o = 0; o >= minYear; o--)
            FocusTimeframeOption(
              offset: o,
              label: FocusTimeframeSelection(
                timeframe: FocusTimeframe.year,
                offset: o,
              ).formatPeriod(
                now: now,
                weekStart: weekStart,
                oldestSession: oldestSession,
                locale: locale,
              ),
            ),
        ];
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FocusTimeframeSelection &&
          runtimeType == other.runtimeType &&
          timeframe == other.timeframe &&
          offset == other.offset;

  @override
  int get hashCode => Object.hash(timeframe, offset);

  @override
  String toString() =>
      'FocusTimeframeSelection(timeframe: $timeframe, offset: $offset)';
}
