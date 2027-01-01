import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/app_date.dart';
import '../../data/models/entry.dart';
import '../transaction/transaction_detail_screen.dart';
import 'entry_row.dart';
import 'move_sheet.dart';

/// Any [Entry] as a list row that opens its own details.
class EntryTile extends StatelessWidget {
  const EntryTile(this.entry, {super.key, this.showDate = false});

  final Entry entry;

  /// For lists that run over more than one day.
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    String when(List<String> parts) =>
        [if (showDate) AppDate.shortRelative(entry.date), ...parts].join(', ');

    // "From Cash" on its own, but "Today, from Cash".
    String route(String s) =>
        showDate ? s.replaceRange(0, 1, s[0].toLowerCase()) : s;

    switch (entry) {
      case TxnEntry(:final view):
        final txn = view.txn;
        final hasNote = txn.note.isNotEmpty;
        return EntryRow(
          iconName: view.category.iconName,
          color: view.category.color,
          title: hasNote ? txn.note : view.category.name,
          subtitle: when([
            if (hasNote) view.category.name,
            view.account.name,
            for (final t in txn.tags) '#$t',
          ]),
          amount: txn.amount,
          isIncome: txn.type.isIncome,
          onTap: () => TransactionDetailScreen.open(context, txn.id),
        );
      case final TransferEntry e:
        return EntryRow(
          iconName: 'cash',
          color: AppColors.brand,
          title: e.title,
          subtitle: when(['${e.from.name} to ${e.to.name}']),
          amount: e.transfer.amount,
          onTap: () => MoveSheet.show(context, e),
        );
      case final GoalEntry e:
        return EntryRow(
          iconName: e.goal.iconName,
          color: e.goal.color,
          title: e.title,
          subtitle: when([route(e.route)]),
          amount: e.move.amount.abs(),
          onTap: () => MoveSheet.show(context, e),
        );
      case final LoanEntry e:
        return EntryRow(
          iconName: 'cash',
          color: AppColors.brand,
          title: e.title,
          subtitle: when([
            if (e.loan.note.isNotEmpty) e.loan.note,
            route(e.route),
          ]),
          amount: e.loan.amount.abs(),
          onTap: () => MoveSheet.show(context, e),
        );
    }
  }
}
