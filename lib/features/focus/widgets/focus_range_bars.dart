import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/date_labels.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/data/focus_stats.dart';
import 'package:streak/features/focus/data/focus_timeframe.dart';
import 'package:streak/features/settings/state/settings_controller.dart';
import 'package:streak/features/statistics/widgets/stat_charts.dart';

class FocusRangeBars extends StatelessWidget {
  const FocusRangeBars({
    super.key,
    required this.stats,
    this.range,
    this.timeframe,
    required this.color,
    this.height = 150,
    this.onBarTap,
  }) : assert(range != null || timeframe != null, 'Either range or timeframe must be provided');

  final FocusStats stats;
  final FocusRange? range;
  final FocusTimeframe? timeframe;
  final Color color;
  final double height;
  final void Function(DateTime start, DateTime end, String title)? onBarTap;

  double get _barWidth {
    if (timeframe != null) {
      return switch (timeframe!) {
        FocusTimeframe.last30Days => 11,
        FocusTimeframe.week => 24,
        FocusTimeframe.month => 26,
        FocusTimeframe.year => 20,
        FocusTimeframe.allTime => stats.buckets.length > 20
            ? 10.0
            : (stats.buckets.length > 12 ? 14.0 : 20.0),
      };
    }
    return switch (range!) {
      FocusRange.week => 24,
      FocusRange.month => 26,
      FocusRange.year => 20,
    };
  }

  void _handleBarTap(BuildContext context, int index) {
    if (onBarTap == null || index < 0 || index >= stats.buckets.length) return;
    final bucket = stats.buckets[index];
    final locale = Localizations.localeOf(context).toString();
    DateTime start;
    DateTime end;
    String title;

    if (timeframe != null) {
      switch (timeframe!) {
        case FocusTimeframe.last30Days:
        case FocusTimeframe.week:
          start = bucket.atMidnight;
          end = start.addDays(1).subtract(const Duration(milliseconds: 1));
          title = DateFormat.yMMMMEEEEd(locale).format(start);
        case FocusTimeframe.month:
          start = bucket.atMidnight;
          end = start.addDays(7).subtract(const Duration(milliseconds: 1));
          title =
              '${DateFormat.MMMd(locale).format(start)} - '
              '${DateFormat.yMMMd(locale).format(start.addDays(6))}';
        case FocusTimeframe.year:
        case FocusTimeframe.allTime:
          start = DateTime(bucket.year, bucket.month, 1).atMidnight;
          final next = DateTime(bucket.year, bucket.month + 1, 1).atMidnight;
          end = next.subtract(const Duration(milliseconds: 1));
          title = DateFormat.yMMMM(locale).format(start);
      }
    } else {
      switch (range!) {
        case FocusRange.week:
          start = bucket.atMidnight;
          end = start.addDays(1).subtract(const Duration(milliseconds: 1));
          title = DateFormat.yMMMMEEEEd(locale).format(start);
        case FocusRange.month:
          start = bucket.atMidnight;
          end = start.addDays(7).subtract(const Duration(milliseconds: 1));
          title =
              '${DateFormat.MMMd(locale).format(start)} - '
              '${DateFormat.yMMMd(locale).format(start.addDays(6))}';
        case FocusRange.year:
          start = DateTime(bucket.year, bucket.month, 1).atMidnight;
          final next = DateTime(bucket.year, bucket.month + 1, 1).atMidnight;
          end = next.subtract(const Duration(milliseconds: 1));
          title = DateFormat.yMMMM(locale).format(start);
      }
    }

    onBarTap!(start, end, title);
  }

  String _label(BuildContext context, int index) {
    if (index < 0 || index >= stats.buckets.length) return '';
    final locale = Localizations.localeOf(context);

    if (timeframe != null) {
      switch (timeframe!) {
        case FocusTimeframe.last30Days:
          return (index % 5 == 0 || index == stats.buckets.length - 1)
              ? DateFormat.d(locale.toString()).format(stats.buckets[index])
              : '';
        case FocusTimeframe.week:
          return WeekdayLabels.narrowFrom(
            locale.languageCode,
            context.read<SettingsController>().weekStart,
          )[index];
        case FocusTimeframe.month:
          return context.l10n.focus_week_number(index + 1);
        case FocusTimeframe.year:
          return index.isEven
              ? DateFormat.MMM(locale.toString()).format(stats.buckets[index])
              : '';
        case FocusTimeframe.allTime:
          if (stats.buckets.length <= 12) {
            return index.isEven
                ? DateFormat.MMM(locale.toString()).format(stats.buckets[index])
                : '';
          }
          if (stats.buckets[index].month == 1) {
            return '${stats.buckets[index].year}';
          }
          return index % 3 == 0
              ? DateFormat.MMM(locale.toString()).format(stats.buckets[index])
              : '';
      }
    }

    switch (range!) {
      case FocusRange.week:
        return WeekdayLabels.narrowFrom(
          locale.languageCode,
          context.read<SettingsController>().weekStart,
        )[index];
      case FocusRange.month:
        return context.l10n.focus_week_number(index + 1);
      case FocusRange.year:
        return index.isEven
            ? DateFormat.MMM(locale.toString()).format(stats.buckets[index])
            : '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueBars(
      key: ValueKey(timeframe ?? range),
      values: [for (final seconds in stats.series) seconds / 60],
      color: color,
      height: height,
      barWidth: _barWidth,
      label: (index) => _label(context, index),
      tooltip: (value) => formatHoursShort((value * 60).round()),
      axisFormat: (value) =>
          value <= 0 ? '0' : formatHoursShort((value * 60).round()),
      onBarTap: onBarTap != null
          ? (index) => _handleBarTap(context, index)
          : null,
    );
  }
}
