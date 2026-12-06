import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:streak/app/theme/app_tokens.dart';
import 'package:streak/core/i18n/l10n.dart';
import 'package:streak/core/widgets/app_confirm_dialog.dart';
import 'package:streak/features/focus/data/focus_label.dart';
import 'package:streak/features/focus/state/focus_controller.dart';
import 'package:streak/features/focus/widgets/focus_duration_fields.dart';

class FocusLabelPicker extends StatefulWidget {
  const FocusLabelPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  static const maxLength = 30;

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  State<FocusLabelPicker> createState() => _FocusLabelPickerState();
}

class _FocusLabelPickerState extends State<FocusLabelPicker> {
  String? _activeParentId;

  @override
  void initState() {
    super.initState();
    final focus = context.read<FocusController>();
    for (final id in widget.selected) {
      final label = focus.labelById(id);
      if (label != null && !label.archived && label.parentId != null) {
        final parent = focus.labelById(label.parentId!);
        if (parent != null &&
            !parent.archived &&
            !parent.isChild &&
            focus.childrenOf(parent.id).isNotEmpty) {
          _activeParentId = parent.id;
          break;
        }
      }
    }
  }

  Future<void> _add(BuildContext context) async {
    final label = await showCreateOrEditLabelDialog(context);
    if (label == null || !context.mounted) return;
    final updated = Set<String>.from(widget.selected)..add(label.id);
    if (label.parentId != null) {
      updated.remove(label.parentId);
      setState(() => _activeParentId = label.parentId);
    }
    widget.onChanged(updated);
  }

  Future<void> _manageLabel(BuildContext context, FocusLabel label) async {
    final focus = context.read<FocusController>();
    final childIds = focus.childrenOf(label.id).map((child) => child.id).toSet();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: label.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      focus.labelDisplayName(label.id),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(LucideIcons.pencil),
              title: Text(context.l10n.focus_label_edit),
              onTap: () => Navigator.of(sheet).pop('edit'),
            ),
            ListTile(
              leading: const Icon(LucideIcons.archive),
              title: Text(context.l10n.focus_label_archive),
              onTap: () => Navigator.of(sheet).pop('archive'),
            ),
            ListTile(
              leading: Icon(LucideIcons.trash2, color: context.tokens.danger),
              title: Text(
                context.l10n.focus_label_delete,
                style: TextStyle(color: context.tokens.danger),
              ),
              onTap: () => Navigator.of(sheet).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!context.mounted || action == null) return;

    if (action == 'edit') {
      await showCreateOrEditLabelDialog(context, labelToEdit: label);
    } else if (action == 'archive') {
      await focus.archiveLabel(label.id);
      final ids = {label.id, ...childIds};
      if (_activeParentId == label.id ||
          (_activeParentId != null &&
              focus.childrenOf(_activeParentId!).isEmpty)) {
        setState(() => _activeParentId = null);
      }
      widget.onChanged(
        Set<String>.from(widget.selected)..removeWhere(ids.contains),
      );
    } else if (action == 'delete') {
      final confirmed = await showAppConfirmDialog(
        context,
        title: context.l10n.focus_label_delete,
        message: context.l10n.focus_label_delete_body(
          focus.labelDisplayName(label.id),
        ),
        confirmLabel: context.l10n.delete,
      );
      if (confirmed != true || !context.mounted) return;
      final ids = {label.id, ...childIds};
      await focus.deleteLabelPermanently(label.id);
      if (_activeParentId == label.id ||
          (_activeParentId != null &&
              focus.childrenOf(_activeParentId!).isEmpty)) {
        setState(() => _activeParentId = null);
      }
      widget.onChanged(
        Set<String>.from(widget.selected)..removeWhere(ids.contains),
      );
    }
  }

  void _toggle(FocusController focus, FocusLabel label) {
    final updated = Set<String>.from(widget.selected);
    if (updated.contains(label.id)) {
      updated.remove(label.id);
    } else {
      if (label.parentId != null) {
        updated.remove(label.parentId);
        setState(() => _activeParentId = label.parentId);
      } else {
        for (final child in focus.childrenOf(label.id)) {
          updated.remove(child.id);
        }
      }
      updated.add(label.id);
    }
    widget.onChanged(updated);
  }

  Widget _buildParentChip(
    BuildContext context,
    FocusController focus,
    FocusLabel parent,
  ) {
    final children = focus.childrenOf(parent.id);
    final hasChildren = children.isNotEmpty;
    final selectedChildCount = children
        .where((child) => widget.selected.contains(child.id))
        .length;
    final isSelected =
        widget.selected.contains(parent.id) || selectedChildCount > 0;
    final chip = FocusChip(
      label: parent.name,
      selected: isSelected,
      color: parent.color,
      icon: hasChildren
          ? (_activeParentId == parent.id
              ? LucideIcons.chevronDown
              : LucideIcons.chevronRight)
          : null,
      onTap: () {
        if (!hasChildren) {
          _toggle(focus, parent);
        } else {
          setState(() {
            _activeParentId = _activeParentId == parent.id ? null : parent.id;
          });
        }
      },
      onLongPress: () => _manageLabel(context, parent),
    );
    if (selectedChildCount == 0) return chip;
    final badgeTextColor =
        ThemeData.estimateBrightnessForColor(parent.color) == Brightness.dark
            ? Colors.white
            : Colors.black;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        chip,
        Positioned(
          top: -5,
          right: -5,
          child: IgnorePointer(
            child: Container(
              key: ValueKey('focus-label-badge-${parent.id}'),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: parent.color,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: context.colors.surface,
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                '$selectedChildCount',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: badgeTextColor,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubPanel(
    BuildContext context,
    FocusController focus,
    FocusLabel activeParent,
    List<FocusLabel> children,
  ) {
    final accent = activeParent.color;
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Container(
        key: ValueKey('focus-sublabel-panel-${activeParent.id}'),
        width: double.infinity,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.24)),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 10,
              bottom: 10,
              width: 3,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          activeParent.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: context.colors.onSurface,
                          ),
                        ),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _activeParentId = null),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              LucideIcons.chevronUp,
                              size: 16,
                              color: context.tokens.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FocusChip(
                        key: ValueKey('focus-sublabel-parent-${activeParent.id}'),
                        label: activeParent.name,
                        icon: LucideIcons.tag,
                        selected: widget.selected.contains(activeParent.id),
                        color: activeParent.color,
                        onTap: () => _toggle(focus, activeParent),
                        onLongPress: () => _manageLabel(context, activeParent),
                      ),
                      for (final child in children)
                        FocusChip(
                          label: child.name,
                          selected: widget.selected.contains(child.id),
                          color: child.color,
                          onTap: () => _toggle(focus, child),
                          onLongPress: () => _manageLabel(context, child),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final focus = context.watch<FocusController>();
    final labels = focus.labels;
    final parents = labels.where((label) => !label.isChild).toList();
    final parentIds = parents.map((label) => label.id).toSet();
    final orphans = labels
        .where((label) => label.isChild && !parentIds.contains(label.parentId))
        .toList();
    final activeParent = _activeParentId == null
        ? null
        : parents.where((parent) => parent.id == _activeParentId).firstOrNull;
    final activeChildren = activeParent == null
        ? const <FocusLabel>[]
        : focus.childrenOf(activeParent.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FocusChip(
              label: context.l10n.focus_label_none,
              selected: widget.selected.isEmpty,
              onTap: () {
                setState(() => _activeParentId = null);
                widget.onChanged(const {});
              },
            ),
            for (final parent in parents)
              _buildParentChip(context, focus, parent),
            for (final orphan in orphans)
              FocusChip(
                label: orphan.name,
                selected: widget.selected.contains(orphan.id),
                color: orphan.color,
                onTap: () => _toggle(focus, orphan),
                onLongPress: () => _manageLabel(context, orphan),
              ),
            FocusChip(
              label: context.l10n.focus_label_new,
              icon: LucideIcons.plus,
              selected: false,
              onTap: () => _add(context),
            ),
          ],
        ),
        if (activeParent != null && activeChildren.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildSubPanel(context, focus, activeParent, activeChildren),
        ],
      ],
    );
  }
}

class _LabelDraft {
  const _LabelDraft(this.name, this.color, this.parentId);

  final String name;
  final Color color;
  final String? parentId;
}

Future<FocusLabel?> showCreateOrEditLabelDialog(
  BuildContext context, {
  FocusLabel? labelToEdit,
  String? preselectedParentId,
}) async {
  final focus = context.read<FocusController>();
  final isEditing = labelToEdit != null;
  final hasChildren = isEditing && focus.childrenOf(labelToEdit.id).isNotEmpty;
  final parents = focus.labels
      .where((p) => !p.isChild && (!isEditing || p.id != labelToEdit.id))
      .toList();

  final picked = await showDialog<_LabelDraft>(
    context: context,
    builder: (_) => _NewLabelDialog(
      title: isEditing
          ? context.l10n.focus_label_edit
          : context.l10n.focus_label_new,
      initialName: labelToEdit?.name,
      initialColor: labelToEdit?.color,
      initialParentId: labelToEdit?.parentId ?? preselectedParentId,
      parents: hasChildren ? const [] : parents,
    ),
  );
  if (picked == null || !context.mounted) return null;

  if (isEditing) {
    final ok = await focus.renameLabel(
      labelToEdit.id,
      picked.name,
      color: picked.color,
      parentId: picked.parentId,
      updateParent: true,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.focus_label_exists)),
      );
      return null;
    }
    return focus.labelById(labelToEdit.id);
  } else {
    return await focus.createLabel(
      name: picked.name,
      color: picked.color,
      parentId: picked.parentId,
    );
  }
}

class _NewLabelDialog extends StatefulWidget {
  const _NewLabelDialog({
    this.title,
    this.initialName,
    this.initialColor,
    this.initialParentId,
    this.parents = const [],
  });

  final String? title;
  final String? initialName;
  final Color? initialColor;
  final String? initialParentId;
  final List<FocusLabel> parents;

  @override
  State<_NewLabelDialog> createState() => _NewLabelDialogState();
}

class _NewLabelDialogState extends State<_NewLabelDialog> {
  late final TextEditingController _field;
  late final TextEditingController _hexField;
  late Color _color;
  String? _parentId;
  bool _colorCustomized = false;

  String _hexFor(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  Color _defaultColorForParent(String? parentId) {
    if (parentId != null) {
      for (final parent in widget.parents) {
        if (parent.id == parentId) return parent.color;
      }
    }
    return FocusController.defaultTagColors[0];
  }

  void _applyAutoColor(Color c) {
    _color = c;
    _hexField.text = _hexFor(c);
  }

  @override
  void initState() {
    super.initState();
    _field = TextEditingController(text: widget.initialName ?? '');
    _colorCustomized = widget.initialColor != null;
    final initialParent = widget.initialParentId;
    _parentId = initialParent != null &&
            widget.parents.any((parent) => parent.id == initialParent)
        ? initialParent
        : null;
    _color = widget.initialColor ?? _defaultColorForParent(_parentId);
    _hexField = TextEditingController(text: _hexFor(_color));
  }

  @override
  void dispose() {
    _field.dispose();
    _hexField.dispose();
    super.dispose();
  }

  void _onHexChanged(String value) {
    final clean = value.replaceAll('#', '').trim();
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) {
        setState(() {
          _color = Color(parsed);
          _colorCustomized = true;
        });
      }
    }
  }

  void _selectColor(Color c) {
    setState(() {
      _colorCustomized = true;
      _applyAutoColor(c);
    });
  }

  void _done() {
    final text = _field.text.trim();
    if (text.isEmpty) return;
    Navigator.of(context).pop(_LabelDraft(text, _color, _parentId));
  }

  @override
  Widget build(BuildContext context) {
    final canChooseParent = widget.parents.isNotEmpty;
    return AlertDialog(
      title: Text(widget.title ?? context.l10n.focus_label_new),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _field,
              autofocus: true,
              maxLength: FocusLabelPicker.maxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: context.l10n.focus_label_hint,
                prefixIcon: Icon(LucideIcons.tag, color: _color, size: 20),
              ),
              onSubmitted: (_) => _done(),
            ),
            if (canChooseParent) ...[
              const SizedBox(height: 6),
              DropdownButtonFormField<String?>(
                value: _parentId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.l10n.focus_label_parent,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(context.l10n.focus_label_no_parent),
                  ),
                  for (final parent in widget.parents)
                    DropdownMenuItem<String?>(
                      value: parent.id,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: parent.color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              parent.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) {
                  setState(() {
                    _parentId = value;
                    if (widget.initialColor == null && !_colorCustomized) {
                      _applyAutoColor(_defaultColorForParent(value));
                    }
                  });
                },
              ),
            ],
            const SizedBox(height: 14),
            Text(
              context.l10n.color,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final color in FocusController.defaultTagColors)
                  GestureDetector(
                    onTap: () => _selectColor(color),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: _color == color
                            ? Border.all(
                                color: context.colors.onSurface,
                                width: 2.2,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: _color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: context.colors.outlineVariant,
                      width: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _hexField,
                    maxLength: 7,
                    decoration: InputDecoration(
                      labelText: context.l10n.focus_label_hex,
                      hintText: '#10B981',
                      counterText: '',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    onChanged: _onHexChanged,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(context.l10n.save)),
      ],
    );
  }
}
