import 'package:streak/core/extensions/date_extensions.dart';

class FocusSession {
  FocusSession({
    required this.id,
    required this.habitId,
    required this.targetMinutes,
    required this.pauseSeconds,
    required this.completed,
    required this.startedAt,
    required this.endedAt,
    this.counted = false,
    List<String> labelIds = const [],
    this.schema = 3,
  }) : labelIds = List.unmodifiable(labelIds.where((id) => id.isNotEmpty));

  final String id;
  final String habitId;
  final int targetMinutes;
  final int pauseSeconds;
  final bool completed;
  final DateTime startedAt;
  final DateTime endedAt;
  final bool counted;
  final List<String> labelIds;
  final int schema;

  int get spanSeconds {
    final diff = endedAt.difference(startedAt).inSeconds;
    return diff > 0 ? diff : 0;
  }

  int get seconds {
    final span = spanSeconds;
    if (span <= 0) return 0;
    final safePause = pauseSeconds < 0 ? 0 : pauseSeconds;
    final rawFocus = span - safePause;
    return rawFocus.clamp(0, span);
  }

  int get minutes => seconds ~/ 60;

  bool get hasPauses => pauseSeconds >= 60;
  int get intensityPercent {
    if (spanSeconds <= 0) return 100;
    return ((seconds / spanSeconds) * 100).round().clamp(0, 100);
  }

  DateTime get countedOn => logicalDayOf(endedAt);

  static DateTime logicalDayOf(DateTime moment) =>
      moment.subtract(const Duration(seconds: 1)).subtract(
            Duration(hours: AppClock.cutoffHour),
          ).atMidnight;

  List<FocusSession> slices() {
    if (seconds <= 0 || !endedAt.isAfter(startedAt)) return [this];

    final segments = <({DateTime start, DateTime end, int span})>[];
    var cursor = startedAt;
    while (cursor.isBefore(endedAt)) {
      final border = dayBorderAfter(cursor);
      final segEnd = border.isBefore(endedAt) ? border : endedAt;
      final segSpan = segEnd.difference(cursor).inSeconds;
      if (segSpan > 0) {
        segments.add((start: cursor, end: segEnd, span: segSpan));
      }
      cursor = segEnd;
    }
    if (segments.length <= 1) return [this];

    final totalSpan = segments.fold<int>(0, (sum, seg) => sum + seg.span);
    if (totalSpan <= 0) return [this];

    final totalFocus = seconds.clamp(0, totalSpan);
    final pieces = <FocusSession>[];
    var cumSpan = 0;
    var assignedFocus = 0;

    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      cumSpan += seg.span;
      final isLast = i == segments.length - 1;
      final targetCumFocus =
          isLast ? totalFocus : (totalFocus * cumSpan / totalSpan).round();
      final pieceFocus = (targetCumFocus - assignedFocus).clamp(0, seg.span);
      assignedFocus += pieceFocus;
      final piecePause = (seg.span - pieceFocus).clamp(0, seg.span);

      pieces.add(
        _pieceOf(
          i + 1,
          seg.start,
          seg.end,
          pauseSeconds: piecePause,
          last: isLast,
        ),
      );
    }
    return pieces;
  }

  List<FocusSession> split() => slices();

  FocusSession _pieceOf(
    int index,
    DateTime start,
    DateTime end, {
    required int pauseSeconds,
    required bool last,
  }) =>
      FocusSession(
        id: index == 1 ? id : '$id-$index',
        habitId: habitId,
        targetMinutes: targetMinutes,
        pauseSeconds: pauseSeconds,
        completed: completed && last,
        startedAt: start,
        endedAt: end,
        counted: counted,
        labelIds: labelIds,
        schema: schema,
      );

  FocusSession get asCounted => FocusSession(
        id: id,
        habitId: habitId,
        targetMinutes: targetMinutes,
        pauseSeconds: pauseSeconds,
        completed: completed,
        startedAt: startedAt,
        endedAt: endedAt,
        counted: true,
        labelIds: labelIds,
        schema: schema,
      );

  FocusSession copyWith({
    String? id,
    String? habitId,
    int? targetMinutes,
    int? pauseSeconds,
    bool? completed,
    DateTime? startedAt,
    DateTime? endedAt,
    bool? counted,
    List<String>? labelIds,
    int? schema,
  }) =>
      FocusSession(
        id: id ?? this.id,
        habitId: habitId ?? this.habitId,
        targetMinutes: targetMinutes ?? this.targetMinutes,
        pauseSeconds: pauseSeconds ?? this.pauseSeconds,
        completed: completed ?? this.completed,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt ?? this.endedAt,
        counted: counted ?? this.counted,
        labelIds: labelIds ?? this.labelIds,
        schema: schema ?? this.schema,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'habitId': habitId,
        'targetMinutes': targetMinutes,
        'pauseSeconds': pauseSeconds,
        'completed': completed,
        'startedAt': startedAt.toIso8601String(),
        'endedAt': endedAt.toIso8601String(),
        'schema': 3,
        if (counted) 'counted': true,
        if (labelIds.isNotEmpty) 'labelIds': labelIds,
      };

  factory FocusSession.fromMap(Map<String, dynamic> map) {
    final startedAt =
        DateTime.tryParse((map['startedAt'] ?? '') as String)?.toLocal() ??
            DateTime.now();
    final rawPause = map['pauseSeconds'];
    final legacySeconds = ((map['seconds'] ?? 0) as num).toInt();
    final endedAt =
        DateTime.tryParse((map['endedAt'] ?? '') as String)?.toLocal() ??
            (rawPause != null
                ? startedAt
                : startedAt.add(Duration(seconds: legacySeconds)));
    final span = endedAt.difference(startedAt).inSeconds;
    final pauseSeconds = rawPause != null
        ? (rawPause as num).toInt()
        : (span > legacySeconds ? span - legacySeconds : 0)
            .clamp(0, span > 0 ? span : 0);
    final rawLabels = map['labelIds'];
    final labelIds = rawLabels is List
        ? rawLabels
            .map((value) => value.toString().trim())
            .where((value) => value.isNotEmpty)
            .toList()
        : <String>[];

    return FocusSession(
      id: map['id'] as String,
      habitId: (map['habitId'] ?? '') as String,
      targetMinutes: ((map['targetMinutes'] ?? 0) as num).toInt(),
      pauseSeconds: pauseSeconds,
      completed: (map['completed'] ?? false) as bool,
      startedAt: startedAt,
      endedAt: endedAt,
      counted: map['counted'] == true,
      labelIds: labelIds,
      schema: ((map['schema'] ?? 3) as num).toInt(),
    );
  }
}

DateTime dayBorderAfter(DateTime moment) {
  var day = moment
      .subtract(Duration(hours: AppClock.cutoffHour))
      .atMidnight
      .addDays(1);
  var border = DateTime(day.year, day.month, day.day, AppClock.cutoffHour);
  if (!border.isAfter(moment)) {
    day = day.addDays(1);
    border = DateTime(day.year, day.month, day.day, AppClock.cutoffHour);
  }
  return border;
}

String formatDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final s = (seconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
}

({int current, int longest}) focusStreaks(
  Iterable<FocusSession> slices, {
  required DateTime now,
}) {
  final activeDays = <int>{};
  for (final slice in slices) {
    if (slice.seconds >= 30) activeDays.add(slice.countedOn.epochDay);
  }
  if (activeDays.isEmpty) return (current: 0, longest: 0);

  final days = activeDays.toList()..sort();
  var longest = 1;
  var running = 1;
  for (var i = 1; i < days.length; i++) {
    if (days[i] == days[i - 1] + 1) {
      running++;
    } else {
      running = 1;
    }
    if (running > longest) longest = running;
  }

  final today = now.epochDay;
  final last = days.last;
  var current = 0;
  if (last == today || last == today - 1) {
    current = 1;
    for (var i = days.length - 1; i > 0; i--) {
      if (days[i - 1] != days[i] - 1) break;
      current++;
    }
  }

  return (current: current, longest: longest);
}

String formatHoursShort(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h == 0 && m == 0) return '${seconds}s';
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
