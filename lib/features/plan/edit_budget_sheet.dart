import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../../core/theme/app_palette.dart';

class EditBudgetSheet extends ConsumerStatefulWidget {
  const EditBudgetSheet({super.key, this.existing});

  final Budget? existing;

  static Future<void> show(BuildContext context, {Budget? existing}) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => EditBudgetSheet(existing: existing),
      );

  @override
  ConsumerState<EditBudgetSheet> createState() => _EditBudgetSheetState();
}

class _EditBudgetSheetState extends ConsumerState<EditBudgetSheet> {
  late final TextEditingController _name;
  late final TextEditingController _limit;
  late String _icon;
  late final int _color;
  late bool _alerts;
  late double _threshold;
  String? _categoryId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    _name = TextEditingController(text: b?.name ?? '');
    _limit = TextEditingController(
      text: b == null ? '' : (b.limit / 100).toStringAsFixed(0),
    );
    _icon = b?.iconName ?? 'wallet';
    _color = b?.colorValue ?? AppColors.brand.toARGB32();
    _alerts = b?.alertsEnabled ?? true;
    _threshold = b?.alertThreshold ?? 0.8;
    _categoryId = b?.categoryId;
  }

  @override
  void dispose() {
    _name.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final limit = Money.parse(_limit.text) ?? 0;
    if (name.isEmpty || limit <= 0) {
      setState(() => _error = 'Give the budget a name and a limit above zero.');
      return;
    }

    final actions = ref.read(actionsProvider);
    final existing = widget.existing;
    await actions.upsertBudget(
      Budget(
        id: existing?.id ?? actions.repo.newId(),
        name: name,
        iconName: _icon,
        colorValue: _color,
        limit: limit,
        categoryId: _categoryId,
        alertsEnabled: _alerts,
        alertThreshold: _threshold,
        sortOrder: existing?.sortOrder ?? 99,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final b = widget.existing;
    if (b == null) return;
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    Navigator.of(context).pop();
    await actions.deleteBudget(b.id);
    UndoToast.show(
      overlay,
      'Deleted ${b.name}',
      onUndo: () => actions.upsertBudget(b),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final categories =
        ref.watch(categoriesProvider(TxType.expense)).value ??
        const <Category>[];

    return EditorSheetShell(
      title: widget.existing == null ? 'New budget' : 'Edit budget',
      onSave: _save,
      error: _error,
      onDelete: widget.existing == null ? null : _delete,
      saveLabel: widget.existing == null ? 'Create budget' : 'Save changes',
      children: [
        EditorField(label: 'Name', controller: _name, hint: 'Groceries'),
        const SizedBox(height: 18),
        EditorField(
          label: 'Monthly limit',
          controller: _limit,
          hint: '0',
          prefix: kCurrencySymbol,
          keyboardType: TextInputType.number,
        ),
        const EditorLabel('Applies to'),
        Wrap(
          spacing: 8,
          runSpacing: 0,
          children: [
            EditorChoice(
              label: 'All spending',
              selected: _categoryId == null,
              onTap: () => setState(() => _categoryId = null),
            ),
            for (final c in categories)
              EditorChoice(
                label: c.name,
                selected: _categoryId == c.id,
                onTap: () => setState(() => _categoryId = c.id),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 10, 10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: p.softShadow,
          ),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _alerts,
                activeTrackColor: p.accent,
                onChanged: (v) => setState(() => _alerts = v),
                title: const Text(
                  'Warn me before I hit the limit',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              if (_alerts) ...[
                Row(
                  children: [
                    Text(
                      'Warn at',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: p.inkSoft,
                      ),
                    ),
                    Expanded(
                      child: Slider.adaptive(
                        value: _threshold,
                        min: 0.5,
                        max: 0.95,
                        divisions: 9,
                        activeColor: p.accentText,
                        label: '${(_threshold * 100).round()}%',
                        onChanged: (v) => setState(() => _threshold = v),
                      ),
                    ),
                    Text(
                      '${(_threshold * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const EditorLabel('Icon'),
        IconPickerRow(
          selected: _icon,
          color: Color(_color),
          onSelect: (v) => setState(() => _icon = v),
        ),
      ],
    );
  }
}
