import '../models/entry.dart';

/// All activity as a spreadsheet, newest first, with one column for money
/// going out and one for money coming in, like a bank statement.
String csvExport(List<Entry> entries) {
  final rows = <List<String>>[
    [
      'Date',
      'Time',
      'Type',
      'Out',
      'In',
      'Category',
      'Account',
      'To or from',
      'Note',
      'Tags',
    ],
    for (final e in entries) _row(e),
  ];
  // The mark at the start is what makes Excel read the file as UTF-8.
  return '\uFEFF${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';
}

List<String> _row(Entry e) {
  final when = e.date.toIso8601String();
  List<String> row(
    String type, {
    int? out,
    int? into,
    String category = '',
    String account = '',
    String other = '',
    String note = '',
    String tags = '',
  }) => [
    when.substring(0, 10),
    when.substring(11, 16),
    type,
    _amount(out),
    _amount(into),
    _text(category),
    _text(account),
    _text(other),
    _text(note),
    _text(tags),
  ];

  switch (e) {
    case TxnEntry(:final view):
      final txn = view.txn;
      return row(
        txn.type.isIncome ? 'Received' : 'Spent',
        out: txn.type.isIncome ? null : txn.amount,
        into: txn.type.isIncome ? txn.amount : null,
        category: view.category.name,
        account: view.account.name,
        note: txn.note,
        tags: txn.tags.join(' '),
      );
    case final TransferEntry t:
      return row(
        'Moved',
        out: t.transfer.amount,
        into: t.transfer.amount,
        account: t.from.name,
        other: t.to.name,
        note: t.transfer.note,
      );
    case final GoalEntry g:
      final amount = g.move.amount;
      return row(
        'Goal',
        out: amount > 0 ? amount : null,
        into: amount < 0 ? -amount : null,
        account: g.account.name,
        other: g.goal.name,
      );
    case final LoanEntry l:
      final amount = l.loan.amount;
      return row(
        'Udhaar',
        out: amount > 0 ? amount : null,
        into: amount < 0 ? -amount : null,
        account: l.account?.name ?? '',
        other: l.person.name,
        note: l.loan.note,
      );
  }
}

String _amount(int? paisa) =>
    paisa == null ? '' : (paisa / 100).toStringAsFixed(2);

/// A spreadsheet runs a cell that starts like a formula; the quote mark in
/// front keeps it as text.
String _text(String s) => s.startsWith(RegExp(r'[=+\-@\t\r]')) ? "'$s" : s;

String _cell(String s) =>
    s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
