import 'package:flutter/material.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/utils/app_date.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../data/models/models.dart';
import '../pay_bill_sheet.dart';

/// "Due tomorrow", "In 5 days", "3 days late", "Next on 3 February".
String billDueText(Bill bill, DateTime today) {
  final due = bill.nextDue;
  return switch (AppDate.daysBetween(today, due)) {
    -1 => '1 day late',
    < 0 && final d => '${-d} days late',
    0 => 'Due today',
    1 => 'Due tomorrow',
    final d when due.year == today.year && due.month == today.month =>
      'In $d days',
    _ => 'Next on ${due.day} ${AppDate.month(due)}',
  };
}

/// A bill, led by the day it falls on. Tapping it opens the payment sheet.
class BillRow extends StatelessWidget {
  const BillRow({super.key, required this.bill, required this.today});

  final Bill bill;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final due = bill.nextDue;
    final late = due.isBefore(today);
    final soon = late || !due.isAfter(AppDate.endOfMonth(today));
    final onTile = soon ? Colors.white : p.ink;

    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: () => PayBillSheet.show(context, bill),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: soon ? p.accent : p.track,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${due.day}',
                        style: TextStyle(
                          fontSize: 20,
                          height: 1.05,
                          fontWeight: FontWeight.w600,
                          color: onTile,
                        ),
                      ),
                      Text(
                        AppDate.month(due).substring(0, 3),
                        style: TextStyle(fontSize: 12, color: onTile),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bill.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      billDueText(bill, today),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: late ? p.expense : p.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AmountText(
                bill.amount,
                showSymbol: false,
                showDecimals: bill.amount % 100 != 0,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
