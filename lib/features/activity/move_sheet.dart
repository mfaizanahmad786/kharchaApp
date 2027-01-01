import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/entry.dart';
import '../../providers/providers.dart';

/// Shows money that moved without being earned or spent, between accounts, in
/// and out of a goal, or to and from a person, and lets the move be deleted.
class MoveSheet extends ConsumerWidget {
  const MoveSheet({super.key, required this.entry});

  /// Anything but a [TxnEntry].
  final Entry entry;

  static Future<void> show(BuildContext context, Entry entry) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        backgroundColor: Colors.transparent,
        builder: (_) => MoveSheet(entry: entry),
      );

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref, {
    required int amount,
    required Future<void> Function(FinanceActions) delete,
    required Future<void> Function(FinanceActions) restore,
  }) async {
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    Navigator.of(context).pop();
    await delete(actions);
    UndoToast.show(
      overlay,
      'Deleted ${Money.tidy(amount)}',
      onUndo: () => restore(actions),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final (title, amount, route, delete, restore) = switch (entry) {
      final TransferEntry e => (
        e.title,
        e.transfer.amount,
        '${e.from.name} to ${e.to.name}',
        (FinanceActions a) => a.deleteTransfer(e.transfer.id),
        (FinanceActions a) => a.restoreTransfer(e.transfer),
      ),
      final GoalEntry e => (
        e.title,
        e.move.amount.abs(),
        e.route,
        (FinanceActions a) => a.deleteGoalMove(e.move.id),
        (FinanceActions a) => a.restoreGoalMove(e.move),
      ),
      final LoanEntry e => (
        e.title,
        e.loan.amount.abs(),
        e.route,
        (FinanceActions a) => a.deleteLoan(e.loan.id),
        (FinanceActions a) => a.restoreLoan(e.loan),
      ),
      TxnEntry() => throw ArgumentError('Transactions have their own screen'),
    };
    return Container(
      decoration: BoxDecoration(
        color: p.scaffold,
        borderRadius: AppRadii.sheetTop,
      ),
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: TextStyle(fontSize: 16, color: p.inkSoft)),
            AmountText(
              amount,
              showDecimals: amount % 100 != 0,
              style: Theme.of(context).textTheme.displayLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '$route, ${AppDate.shortDay(entry.date)}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _delete(
                context,
                ref,
                amount: amount,
                delete: delete,
                restore: restore,
              ),
              style: FilledButton.styleFrom(
                backgroundColor: p.surface,
                foregroundColor: p.expense,
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                textStyle: Theme.of(context).textTheme.titleMedium,
              ),
              child: const Text('Delete this move'),
            ),
          ],
        ),
      ),
    );
  }
}
