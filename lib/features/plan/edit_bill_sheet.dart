import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/app_date.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../transaction/widgets/account_picker.dart';

class EditBillSheet extends ConsumerStatefulWidget {
  const EditBillSheet({super.key, this.existing});

  final Bill? existing;

  static Future<void> show(BuildContext context, {Bill? existing}) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => EditBillSheet(existing: existing),
      );

  @override
  ConsumerState<EditBillSheet> createState() => _EditBillSheetState();
}

class _EditBillSheetState extends ConsumerState<EditBillSheet> {
  static const _repeats = {
    1: 'Every month',
    3: 'Every 3 months',
    6: 'Every 6 months',
    12: 'Every year',
  };

  late final TextEditingController _name;
  late final TextEditingController _amount;
  late DateTime _due;
  late int _dueDay;
  late int _everyMonths;
  String? _categoryId;
  String? _accountId;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    _name = TextEditingController(text: b?.name ?? '');
    _amount = TextEditingController(
      text: b == null
          ? ''
          : Money.format(
              b.amount,
              symbol: false,
              decimals: b.amount % 100 != 0,
            ),
    );
    _due = b?.nextDue ?? ref.read(todayProvider);
    _dueDay = b?.dueDay ?? _due.day;
    _everyMonths = b?.everyMonths ?? 1;
    _categoryId = b?.categoryId;
    _accountId = b?.accountId;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final today = ref.read(todayProvider);
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: true,
      initialDate: _due,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 5),
    );
    if (picked == null) return;
    setState(() {
      _due = picked;
      _dueDay = picked.day;
    });
  }

  Future<void> _save(String? categoryId, String? accountId) async {
    final name = _name.text.trim();
    final amount = Money.parse(_amount.text) ?? 0;
    if (name.isEmpty || amount <= 0 || categoryId == null) {
      setState(
        () => _error = categoryId == null
            ? 'Add a spending category in Settings first.'
            : 'Give the bill a name and an amount above zero.',
      );
      return;
    }
    final actions = ref.read(actionsProvider);
    await actions.upsertBill(
      Bill(
        id: widget.existing?.id ?? actions.repo.newId(),
        name: name,
        amount: amount,
        categoryId: categoryId,
        accountId: accountId,
        nextDue: _due,
        dueDay: _dueDay,
        everyMonths: _everyMonths,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final bill = widget.existing!;
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    Navigator.of(context).pop();
    await actions.deleteBill(bill.id);
    UndoToast.show(
      overlay,
      'Deleted ${bill.name}',
      onUndo: () => actions.upsertBill(bill),
    );
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(categoriesProvider(TxType.expense)).value ??
        const <Category>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account =
        accounts.where((a) => a.id == _accountId).firstOrNull ??
        accounts.firstOrNull;
    final categoryId =
        _categoryId ??
        (categories.where((c) => c.iconName == 'bills').firstOrNull ??
                categories.firstOrNull)
            ?.id;
    final isNew = widget.existing == null;

    return EditorSheetShell(
      title: isNew ? 'New bill' : 'Edit bill',
      onSave: () => _save(categoryId, account?.id),
      onDelete: isNew ? null : _delete,
      saveLabel: isNew ? 'Add bill' : 'Save changes',
      error: _error,
      children: [
        EditorField(label: 'Name', controller: _name, hint: 'Electricity'),
        const SizedBox(height: 18),
        EditorField(
          label: 'Usual amount',
          controller: _amount,
          hint: '0',
          prefix: kCurrencySymbol,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: PickerChip(
                label: 'Next due',
                value: AppDate.shortDay(_due),
                onTap: _pickDue,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PickerChip(
                label: 'Paid with',
                value: account?.name ?? 'None',
                onTap: () async {
                  final id = await AccountPicker.show(
                    context,
                    title: 'Paid with',
                    selectedId: account?.id,
                  );
                  if (id != null) setState(() => _accountId = id);
                },
              ),
            ),
          ],
        ),
        const EditorLabel('Repeats'),
        Wrap(
          spacing: 8,
          runSpacing: 0,
          children: [
            for (final MapEntry(key: months, value: label) in _repeats.entries)
              EditorChoice(
                label: label,
                selected: _everyMonths == months,
                onTap: () => setState(() => _everyMonths = months),
              ),
          ],
        ),
        const EditorLabel('Category'),
        Wrap(
          spacing: 8,
          runSpacing: 0,
          children: [
            for (final c in categories)
              EditorChoice(
                label: c.name,
                selected: categoryId == c.id,
                onTap: () => setState(() => _categoryId = c.id),
              ),
          ],
        ),
      ],
    );
  }
}
