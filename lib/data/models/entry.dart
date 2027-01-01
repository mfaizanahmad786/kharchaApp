import 'models.dart';

/// Anything that appears in a list of activity, joined with the names it
/// needs to describe itself.
sealed class Entry {
  const Entry();

  DateTime get date;

  /// Everything a search should match, in lower case.
  String get searchText;
}

class TxnEntry extends Entry {
  const TxnEntry(this.view);

  final TxnView view;

  @override
  DateTime get date => view.txn.date;

  @override
  String get searchText => [
    view.txn.note,
    view.category.name,
    view.account.name,
    for (final t in view.txn.tags) '#$t',
    _digits(view.txn.amount),
  ].join(' ').toLowerCase();
}

class TransferEntry extends Entry {
  const TransferEntry(this.transfer, {required this.from, required this.to});

  final Transfer transfer;
  final Account from;
  final Account to;

  String get title => transfer.note.isEmpty ? 'Moved money' : transfer.note;

  @override
  DateTime get date => transfer.date;

  @override
  String get searchText =>
      'moved ${transfer.note} ${from.name} ${to.name} '
              '${_digits(transfer.amount)}'
          .toLowerCase();
}

class GoalEntry extends Entry {
  const GoalEntry(this.move, {required this.goal, required this.account});

  final GoalMove move;
  final Goal goal;
  final Account account;

  String get title =>
      move.amount < 0 ? 'Taken from ${goal.name}' : 'Added to ${goal.name}';
  String get route =>
      move.amount < 0 ? 'Into ${account.name}' : 'From ${account.name}';

  @override
  DateTime get date => move.date;

  @override
  String get searchText =>
      'saved goal ${goal.name} ${account.name} ${_digits(move.amount)}'
          .toLowerCase();
}

class LoanEntry extends Entry {
  const LoanEntry(this.loan, {required this.person, required this.account});

  final Loan loan;
  final Person person;
  final Account? account;

  bool get given => loan.amount > 0;
  String get title => given ? 'Gave ${person.name}' : 'Got from ${person.name}';
  String get route => switch (account) {
    null => 'No account',
    final a => given ? 'From ${a.name}' : 'Into ${a.name}',
  };

  @override
  DateTime get date => loan.date;

  @override
  String get searchText =>
      'udhaar $title ${loan.note} ${account?.name ?? ''} '
              '${_digits(loan.amount)}'
          .toLowerCase();
}

String _digits(int paisa) => '${paisa.abs() ~/ 100}';
