import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/features/focus/data/focus_session.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_pill.dart';
import 'package:streak/features/settings/state/settings_controller.dart';

class MiniTimerChip extends StatelessWidget {
  const MiniTimerChip({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!context.watch<SettingsController>().focusEnabled) {
      return const SizedBox.shrink();
    }

    final focus = context.watch<FocusController>();
    if (!focus.isActive) return const SizedBox.shrink();

    final accent = context.colors.primary;
    final Color ink;
    final Color bg;
    final Color borderColor;
    final IconData icon;
    final String statusLabel;

    if (focus.isCompleted) {
      ink = context.tokens.success;
      bg = context.tokens.success.withValues(alpha: 0.16);
      borderColor = context.tokens.success.withValues(alpha: 0.55);
      icon = LucideIcons.circleCheck;
      statusLabel = context.l10n.note_kind_completed;
    } else if (!focus.isRunning) {
      ink = context.tokens.warning;
      bg = context.tokens.warning.withValues(alpha: 0.16);
      borderColor = context.tokens.warning.withValues(alpha: 0.55);
      icon = LucideIcons.pause;
      statusLabel = context.l10n.focus_paused;
    } else if (focus.isBreak) {
      ink = accent;
      bg = accent.withValues(alpha: 0.16);
      borderColor = accent.withValues(alpha: 0.55);
      icon = LucideIcons.coffee;
      statusLabel = context.l10n.focus_break;
    } else {
      ink = accent;
      bg = accent.withValues(alpha: 0.16);
      borderColor = accent.withValues(alpha: 0.55);
      icon = focus.isFlow ? LucideIcons.flame : LucideIcons.timer;
      statusLabel = focus.isFlow ? 'Flow' : context.l10n.focus_notif_running;
    }

    final isTimed = focus.targetSeconds > 0;
    final progress = focus.progress.clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        button: true,
        label: context.l10n.focus_timer,
        child: GestureDetector(
          onTap: () => openFocus(context),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: compact
                ? _buildCompact(
                    context: context,
                    focus: focus,
                    ink: ink,
                    bg: bg,
                    borderColor: borderColor,
                    icon: icon,
                    statusLabel: statusLabel,
                    isTimed: isTimed,
                    progress: progress,
                  )
                : _buildExpanded(
                    context: context,
                    focus: focus,
                    ink: ink,
                    bg: bg,
                    borderColor: borderColor,
                    icon: icon,
                    statusLabel: statusLabel,
                    isTimed: isTimed,
                    progress: progress,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompact({
    required BuildContext context,
    required FocusController focus,
    required Color ink,
    required Color bg,
    required Color borderColor,
    required IconData icon,
    required String statusLabel,
    required bool isTimed,
    required double progress,
  }) {
    return Tooltip(
      message: '$statusLabel • ${formatDuration(focus.displaySeconds)}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: 1.5,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isTimed)
                SizedBox(
                  width: 24,
                  height: 24,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 2.5,
                        backgroundColor: ink.withValues(alpha: 0.18),
                        valueColor: AlwaysStoppedAnimation<Color>(ink),
                      ),
                      Icon(icon, size: 12, color: ink),
                    ],
                  ),
                )
              else
                Icon(icon, size: 18, color: ink),
              const SizedBox(height: 5),
              Text(
                formatDuration(focus.displaySeconds),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded({
    required BuildContext context,
    required FocusController focus,
    required Color ink,
    required Color bg,
    required Color borderColor,
    required IconData icon,
    required String statusLabel,
    required bool isTimed,
    required double progress,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: 1.5,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: ink),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatDuration(focus.displaySeconds),
                      style: TextStyle(
                        fontSize: 15.0,
                        fontWeight: FontWeight.w800,
                        color: ink,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      statusLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.0,
                        fontWeight: FontWeight.w600,
                        color: ink.withValues(alpha: 0.85),
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isTimed) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: ink.withValues(alpha: 0.18),
                valueColor: AlwaysStoppedAnimation<Color>(ink),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
