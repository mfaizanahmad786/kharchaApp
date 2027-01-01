import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../transaction/widgets/account_picker.dart';
import 'edit_bill_sheet.dart';
import 'widgets/bill_row.dart';

/// Records a bill as paid today: how much it came to, and from which account.
class PayBillSheet extends ConsumerStatefulWidget {
  const PayBillSheet({super.key, required this.bill});

  final Bill bill;

  static Future<void> show(BuildContext context, Bill bill) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => PayBillSheet(bill: bill),
      );

  @override
  ConsumerState<PayBillSheet> createState() => _PayBillSheetState();
}

class _PayBillSheetState extends ConsumerState<PayBillSheet> {
  late final _amount = TextEditingController(
    text: Money.format(
      widget.bill.amount,
      symbol: false,
      decimals: widget.bill.amount % 100 != 0,
    ),
  );
  late String? _accountId = widget.bill.accountId;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pay(String? accountId) async {
    if (_saving) return;
    final amount = Money.parse(_amount.text) ?? 0;
    if (amount <= 0 || accountId == null) {
      setState(
        () => _error = accountId == null
            ? 'Add an account in Settings first.'
            : 'Enter how much it came to.',
      );
      return;
    }
    _saving = true;
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    Navigator.of(context).pop();
    final id = await actions.payBill(
      widget.bill,
      amount: amount,
      accountId: accountId,
      date: DateTime.now(),
    );
    UndoToast.show(
      overlay,
      '${widget.bill.name} paid',
      onUndo: () => actions.deleteTransaction(id),
    );
  }

  void _edit() {
    final navigator = Navigator.of(context)..pop();
    EditBillSheet.show(navigator.context, existing: widget.bill);
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account =
        accounts.where((a) => a.id == _accountId).firstOrNull ??
        accounts.firstOrNull;

    return EditorSheetShell(
      title: widget.bill.name,
      onSave: () => _pay(account?.id),
      saveLabel: 'Mark as paid',
      error: _error,
      children: [
        Text(
          billDueText(widget.bill, ref.watch(todayProvider)),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 18),
        EditorField(
          label: 'Amount',
          controller: _amount,
          prefix: kCurrencySymbol,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const EditorLabel('Paid with'),
        PickerChip(
          label: 'Account',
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
        const SizedBox(height: 8),
        Center(
          child: TextButton(onPressed: _edit, child: const Text('Edit bill')),
        ),
      ],
    );
  }
}
