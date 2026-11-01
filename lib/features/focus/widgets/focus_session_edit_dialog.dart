import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/utils/app_snackbar.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_actions.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_label_picker.dart';
import 'package:streak/features/habits/state/habits_controller.dart';

class _SessionEdit {
  const _SessionEdit({
    required this.startedAt,
    required this.pauseSeconds,
    required this.labelIds,
  });

  final DateTime startedAt;
  final int pauseSeconds;
  final List<String> labelIds;
}

Future<void> editFocusSession(
  BuildContext context,
  FocusSession session,
) async {
  final focus = context.read<FocusController>();
  final habits = context.read<HabitsController>();
  if (!focus.canEditSession(session)) {
    AppSnackbar.info(context, context.l10n.focus_edit_expired);
    return;
  }

  final edit = await showDialog<_SessionEdit>(
    context: context,
    builder: (_) => _SessionEditDialog(session: session),
  );
  if (edit == null || !context.mounted) return;

  final updated = await focus.editSession(
    id: session.id,
    startedAt: edit.startedAt,
    pauseSeconds: edit.pauseSeconds,
    labelIds: edit.labelIds,
  );
  if (updated == null) {
    if (context.mounted) {
      AppSnackbar.error(context, context.l10n.focus_edit_expired);
    }
    return;
  }

  final habit = habits.byId(updated.habitId);
  if (habit != null &&
      habit.isTimeAmount &&
      updated.seconds != session.seconds) {
    await countFocusTime(habits, focus, session, undo: true);
    await countFocusTime(habits, focus, updated);
  }

  if (!context.mounted) return;
  AppSnackbar.success(context, context.l10n.focus_edit_saved);
}

class _SessionEditDialog extends StatefulWidget {
  const _SessionEditDialog({required this.session});

  final FocusSession session;

  @override
  State<_SessionEditDialog> createState() => _SessionEditDialogState();
}

class _SessionEditDialogState extends State<_SessionEditDialog> {
  late DateTime _startedAt;
  late final TextEditingController _pauseController;
  late Set<String> _labelIds;
  int? _pauseMinutes;

  @override
  void initState() {
    super.initState();
    _startedAt = widget.session.startedAt;
    _labelIds = widget.session.labelIds.toSet();
    final initialPause = (widget.session.pauseSeconds / 60).round();
    _pauseMinutes = initialPause;
    _pauseController = TextEditingController(text: '$initialPause');
  }

  @override
  void dispose() {
    _pauseController.dispose();
    super.dispose();
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_startedAt),
    );
    if (picked != null) {
      setState(() {
        _startedAt = DateTime(
          widget.session.startedAt.year,
          widget.session.startedAt.month,
          widget.session.startedAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  void _onPauseChanged(String value) {
    final parsed = int.tryParse(value.trim());
    setState(() {
      _pauseMinutes = parsed;
    });
  }

  void _save(bool isValid) {
    if (!isValid) return;
    final pauseSec = (_pauseMinutes ?? 0) * 60;
    Navigator.of(context).pop(
      _SessionEdit(
        startedAt: _startedAt,
        pauseSeconds: pauseSec,
        labelIds: _labelIds.toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final timeFormat = DateFormat.jm(locale);
    final endedAt = widget.session.endedAt;
    final now = DateTime.now();

    final isStartAfterEnd = !_startedAt.isBefore(endedAt);
    final isFutureStart = _startedAt.isAfter(now);
    final spanSeconds = endedAt.difference(_startedAt).inSeconds;

    final pauseMinutes = _pauseMinutes;
    final pauseSeconds = (pauseMinutes ?? 0) * 60;
    final isPauseValid = pauseMinutes != null &&
        pauseMinutes >= 0 &&
        spanSeconds > 0 &&
        pauseSeconds < spanSeconds;

    final focus = context.watch<FocusController>();
    final conflicting = (!isStartAfterEnd && !isFutureStart && spanSeconds > 0)
        ? focus.findConflictingSession(
            id: widget.session.id,
            startedAt: _startedAt,
            endedAt: endedAt,
          )
        : null;
    final hasConflict = conflicting != null;

    final isValid = !isStartAfterEnd && !isFutureStart && isPauseValid && !hasConflict;

    String? pauseErrorText;
    if (pauseMinutes == null) {
      pauseErrorText = context.l10n.focus_edit_invalid;
    } else if (pauseMinutes < 0) {
      pauseErrorText = 'Pause cannot be negative';
    } else if (spanSeconds > 0 && pauseSeconds >= spanSeconds) {
      pauseErrorText = 'Pause must be less than session span';
    }

    final showDerived = isPauseValid && !isStartAfterEnd && spanSeconds > 0;
    final derivedFocus = showDerived ? spanSeconds - pauseSeconds : 0;
    final derivedIntensity = (showDerived && spanSeconds > 0)
        ? ((derivedFocus / spanSeconds) * 100).round().clamp(0, 100)
        : 100;

    return AlertDialog(
      title: Text(context.l10n.focus_edit_session),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _pickStartTime,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Start time',
                        suffixIcon: Icon(Icons.access_time, size: 18),
                        border: OutlineInputBorder(),
                      ),
                      child: Text(
                        timeFormat.format(_startedAt),
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'End time (locked)',
                      suffixIcon: Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    child: Text(
                      timeFormat.format(endedAt),
                      style: TextStyle(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (isStartAfterEnd) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 14,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Start time must be before end time',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (isFutureStart) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 14,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Start time cannot be in the future',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (hasConflict) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 14,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Overlaps with another session',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _pauseController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: InputDecoration(
                labelText:
                    '${context.l10n.focus_pause} (${context.l10n.unit_minutes})',
                errorText: pauseErrorText,
                border: const OutlineInputBorder(),
              ),
              onChanged: _onPauseChanged,
              onSubmitted: (_) => _save(isValid),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        showDerived
                            ? 'Focus: ${formatDuration(derivedFocus)}'
                            : 'Focus: --',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bolt,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        showDerived
                            ? 'Intensity: $derivedIntensity%'
                            : 'Intensity: --',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              context.l10n.focus_label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            FocusLabelPicker(
              selected: _labelIds,
              onChanged: (value) => setState(() => _labelIds = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: isValid ? () => _save(isValid) : null,
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
