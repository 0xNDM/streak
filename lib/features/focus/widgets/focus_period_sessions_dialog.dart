import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/app_empty_state.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_dashboard_widgets.dart';
import 'package:streak/features/focus/widgets/focus_session_edit_dialog.dart';
import 'package:streak/features/habits/state/habits_controller.dart';

Future<void> showPeriodSessionsDialog({
  required BuildContext context,
  required String title,
  DateTime? start,
  DateTime? end,
  bool Function(FocusSession session)? filter,
  void Function(FocusSession session)? onDelete,
}) {
  assert(start != null || filter != null);
  return showDialog<void>(
    context: context,
    builder: (dialogCtx) => _PeriodSessionsDialog(
      title: title,
      start: start,
      end: end,
      filter: filter,
      onDelete: onDelete,
    ),
  );
}

class _PeriodSessionsDialog extends StatelessWidget {
  const _PeriodSessionsDialog({
    required this.title,
    this.start,
    this.end,
    this.filter,
    this.onDelete,
  });

  final String title;
  final DateTime? start;
  final DateTime? end;
  final bool Function(FocusSession session)? filter;
  final void Function(FocusSession session)? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    context.select<FocusController, int>((f) => f.revision);
    final focus = context.read<FocusController>();
    final habits = context.watch<HabitsController>();

    final startDay = start?.atMidnight;
    final endDay = end?.atMidnight;
    final periodSessions = <({FocusSession slice, FocusSession parent})>[
      for (final s in focus.sessions)
        for (final slice in s.slices())
          if (filter != null
              ? filter!(slice)
              : (!slice.countedOn.isBefore(startDay!) &&
                  !slice.countedOn.isAfter(endDay!)))
            (slice: slice, parent: s),
    ]..sort((a, b) => b.slice.startedAt.compareTo(a.slice.startedAt));

    final totalSeconds =
        periodSessions.fold<int>(0, (sum, e) => sum + e.slice.seconds);

    return Dialog(
      backgroundColor: scheme.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 600,
          maxHeight: 700,
        ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(LucideIcons.calendar, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16.5,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              if (totalSeconds > 0)
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    formatHoursShort(totalSeconds),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 8),
            ],
            centerTitle: false,
          ),
          body: periodSessions.isEmpty
              ? Center(
                  child: AppEmptyState(
                    icon: LucideIcons.timer,
                    title: context.l10n.focus_no_sessions_title,
                    message: context.l10n.focus_no_sessions_body,
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                  itemCount: periodSessions.length,
                  itemBuilder: (context, index) {
                    final entry = periodSessions[index];
                    return FocusSessionCard(
                      session: entry.slice,
                      habit: entry.slice.habitId.isEmpty
                          ? null
                          : habits.byId(entry.slice.habitId),
                      onEdit: () => editFocusSession(context, entry.parent),
                      onDelete: onDelete == null
                          ? null
                          : () => onDelete!(entry.parent),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
