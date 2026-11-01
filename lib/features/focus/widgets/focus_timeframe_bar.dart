import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/extensions/date_extensions.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/features/focus/data/focus_timeframe.dart';

class FocusTimeframeBar extends StatefulWidget {
  const FocusTimeframeBar({
    super.key,
    required this.selection,
    required this.onChanged,
    this.timeframes = FocusTimeframe.values,
    this.accent,
    this.oldestSession,
    this.weekStart = 1,
    this.savedOffsets,
  });

  final FocusTimeframeSelection selection;
  final ValueChanged<FocusTimeframeSelection> onChanged;
  final List<FocusTimeframe> timeframes;
  final Color? accent;
  final DateTime? oldestSession;
  final int weekStart;
  final Map<FocusTimeframe, int>? savedOffsets;

  @override
  State<FocusTimeframeBar> createState() => _FocusTimeframeBarState();
}

class _FocusTimeframeBarState extends State<FocusTimeframeBar> {
  late final Map<FocusTimeframe, int> _offsets;

  @override
  void initState() {
    super.initState();
    _offsets = {
      for (final t in FocusTimeframe.values)
        t: widget.savedOffsets?[t] ?? (t == widget.selection.timeframe ? widget.selection.offset : 0),
    };
  }

  @override
  void didUpdateWidget(covariant FocusTimeframeBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _offsets[widget.selection.timeframe] = widget.selection.offset;
  }

  void _onTabChanged(FocusTimeframe target) {
    if (target == widget.selection.timeframe) return;
    final preserved = _offsets[target] ?? 0;
    widget.onChanged(FocusTimeframeSelection(timeframe: target, offset: preserved));
  }

  void _onOffsetChanged(int newOffset) {
    final clamped = newOffset > 0 ? 0 : newOffset;
    _offsets[widget.selection.timeframe] = clamped;
    widget.onChanged(widget.selection.copyWith(offset: clamped));
  }

  String _tabLabel(BuildContext context, FocusTimeframe t) {
    switch (t) {
      case FocusTimeframe.last30Days:
        return context.l10n.last_30_days;
      case FocusTimeframe.week:
        return context.l10n.week;
      case FocusTimeframe.month:
        return context.l10n.month;
      case FocusTimeframe.year:
        return context.l10n.year;
      case FocusTimeframe.allTime:
        return context.l10n.period_all_time;
    }
  }

  Widget _buildTabs(BuildContext context) {
    final scheme = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.6 : 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tf in widget.timeframes)
              Semantics(
                button: true,
                selected: tf == widget.selection.timeframe,
                child: GestureDetector(
                  onTap: () => _onTabChanged(tf),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: tf == widget.selection.timeframe
                          ? scheme.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                      boxShadow: tf == widget.selection.timeframe
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      _tabLabel(context, tf),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: tf == widget.selection.timeframe
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: tf == widget.selection.timeframe
                            ? scheme.onSurface
                            : context.tokens.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final tint = widget.accent ?? scheme.primary;
    final now = AppClock.now();
    final locale = Localizations.localeOf(context);

    final options = widget.selection.availableOptions(
      now: now,
      weekStart: widget.weekStart,
      oldestSession: widget.oldestSession,
      locale: locale.toString(),
    );
    final hasMultipleOptions = options.length > 1;

    final canGoPrevious = widget.selection.canGoPrevious(
      now: now,
      oldestSession: widget.oldestSession,
      weekStart: widget.weekStart,
    );
    final canGoNext = widget.selection.canGoNext;

    final periodLabel = widget.selection.formatPeriod(
      now: now,
      weekStart: widget.weekStart,
      oldestSession: widget.oldestSession,
      locale: locale.toString(),
    );

    final periodPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            periodLabel,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: tint,
            ),
          ),
          if (hasMultipleOptions) ...[
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown, size: 14, color: context.tokens.muted),
          ],
        ],
      ),
    );

    final dropdown = hasMultipleOptions
        ? PopupMenuButton<int>(
            initialValue: widget.selection.offset,
            tooltip: '',
            elevation: 6,
            constraints: const BoxConstraints(maxHeight: 360, maxWidth: 300),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.2),
              ),
            ),
            color: scheme.surface,
            onSelected: _onOffsetChanged,
            itemBuilder: (ctx) => [
              for (final opt in options)
                PopupMenuItem<int>(
                  value: opt.offset,
                  height: 38,
                  child: Row(
                    children: [
                      if (opt.offset == widget.selection.offset) ...[
                        Icon(LucideIcons.check, size: 14, color: tint),
                        const SizedBox(width: 8),
                      ] else ...[
                        const SizedBox(width: 22),
                      ],
                      Expanded(
                        child: Text(
                          opt.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: opt.offset == widget.selection.offset
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: opt.offset == widget.selection.offset
                                ? tint
                                : scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            child: periodPill,
          )
        : periodPill;

    final navigator = widget.selection.canNavigate
        ? (hasMultipleOptions
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _NavArrow(
                    icon: LucideIcons.chevronLeft,
                    tooltip: context.l10n.a11y_previous_week,
                    enabled: canGoPrevious,
                    onTap: canGoPrevious
                        ? () => _onOffsetChanged(widget.selection.offset - 1)
                        : null,
                  ),
                  const SizedBox(width: 6),
                  dropdown,
                  const SizedBox(width: 6),
                  _NavArrow(
                    icon: LucideIcons.chevronRight,
                    tooltip: context.l10n.a11y_next_week,
                    enabled: canGoNext,
                    onTap: canGoNext
                        ? () => _onOffsetChanged(widget.selection.offset + 1)
                        : null,
                  ),
                ],
              )
            : periodPill)
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 560) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildTabs(context),
              if (navigator != null) ...[
                const SizedBox(width: 8),
                navigator,
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTabs(context),
            if (navigator != null) ...[
              const SizedBox(height: 8),
              navigator,
            ],
          ],
        );
      },
    );
  }
}

class _NavArrow extends StatelessWidget {
  const _NavArrow({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final muted = context.tokens.muted;

    return Semantics(
      button: true,
      enabled: enabled,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: enabled ? 1.0 : 0.25,
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: muted),
          ),
        ),
      ),
    );
  }
}
