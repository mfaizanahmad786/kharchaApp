import 'package:flutter/material.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_palette.dart';

enum TxType {
  expense,
  income;

  static TxType fromDb(String v) =>
      v == 'income' ? TxType.income : TxType.expense;
  String get db => name;
  bool get isExpense => this == TxType.expense;
  bool get isIncome => this == TxType.income;
}

@immutable
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    required this.type,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String iconName;
  final int colorValue;
  final TxType type;
  final int sortOrder;

  IconData get icon => AppIcons.byName(iconName);
  Color get color => Color(colorValue);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'icon_name': iconName,
    'color_value': colorValue,
    'type': type.db,
    'sort_order': sortOrder,
  };

  factory Category.fromMap(Map<String, Object?> m) => Category(
    id: m['id']! as String,
    name: m['name']! as String,
    iconName: m['icon_name']! as String,
    colorValue: m['color_value']! as int,
    type: TxType.fromDb(m['type']! as String),
    sortOrder: (m['sort_order'] as int?) ?? 0,
  );

  Category copyWith({
    String? name,
    String? iconName,
    int? colorValue,
    TxType? type,
  }) => Category(
    id: id,
    name: name ?? this.name,
    iconName: iconName ?? this.iconName,
    colorValue: colorValue ?? this.colorValue,
    type: type ?? this.type,
    sortOrder: sortOrder,
  );
}

@immutable
class Account {
  const Account({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    required this.openingBalance,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String iconName;
  final int colorValue;

  /// In paisa.
  final int openingBalance;
  final int sortOrder;

  IconData get icon => AppIcons.byName(iconName);
  Color get color => Color(colorValue);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'icon_name': iconName,
    'color_value': colorValue,
    'opening_balance': openingBalance,
    'sort_order': sortOrder,
  };

  factory Account.fromMap(Map<String, Object?> m) => Account(
    id: m['id']! as String,
    name: m['name']! as String,
    iconName: m['icon_name']! as String,
    colorValue: m['color_value']! as int,
    openingBalance: (m['opening_balance'] as int?) ?? 0,
    sortOrder: (m['sort_order'] as int?) ?? 0,
  );

  Account copyWith({
    String? name,
    String? iconName,
    int? colorValue,
    int? openingBalance,
  }) => Account(
    id: id,
    name: name ?? this.name,
    iconName: iconName ?? this.iconName,
    colorValue: colorValue ?? this.colorValue,
    openingBalance: openingBalance ?? this.openingBalance,
    sortOrder: sortOrder,
  );
}

@immutable
class Txn {
  const Txn({
    required this.id,
    required this.amount,
    required this.type,
    required this.categoryId,
    required this.accountId,
    required this.date,
    this.note = '',
    this.tags = const [],
    this.billId,
    this.billDue,
  });

  final String id;

  /// Always a positive magnitude, in paisa. [type] carries the direction.
  final int amount;
  final TxType type;
  final String categoryId;
  final String accountId;
  final DateTime date;
  final String note;
  final List<String> tags;

  /// The bill this paid, and which due date of it, or both null. Keeping the
  /// due date is what lets a deleted payment make the bill due again.
  final String? billId;
  final DateTime? billDue;

  /// Signed value for summing into a balance.
  int get signed => type.isIncome ? amount : -amount;

  Map<String, Object?> toMap() => {
    'id': id,
    'amount': amount,
    'type': type.db,
    'category_id': categoryId,
    'account_id': accountId,
    'date': date.millisecondsSinceEpoch,
    'note': note,
    'tags': tags.join('|'),
    'bill_id': billId,
    'bill_due': billDue?.millisecondsSinceEpoch,
  };

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
    id: m['id']! as String,
    amount: m['amount']! as int,
    type: TxType.fromDb(m['type']! as String),
    categoryId: m['category_id']! as String,
    accountId: m['account_id']! as String,
    date: DateTime.fromMillisecondsSinceEpoch(m['date']! as int),
    note: (m['note'] as String?) ?? '',
    tags: ((m['tags'] as String?) ?? '')
        .split('|')
        .where((t) => t.trim().isNotEmpty)
        .toList(growable: false),
    billId: m['bill_id'] as String?,
    billDue: _dateOrNull(m['bill_due']),
  );

  Txn copyWith({
    int? amount,
    TxType? type,
    String? categoryId,
    String? accountId,
    DateTime? date,
    String? note,
    List<String>? tags,
  }) => Txn(
    id: id,
    amount: amount ?? this.amount,
    type: type ?? this.type,
    categoryId: categoryId ?? this.categoryId,
    accountId: accountId ?? this.accountId,
    date: date ?? this.date,
    note: note ?? this.note,
    tags: tags ?? this.tags,
    billId: billId,
    billDue: billDue,
  );
}

/// Money moved between two of the person's own accounts.
@immutable
class Transfer {
  const Transfer({
    required this.id,
    required this.amount,
    required this.fromAccountId,
    required this.toAccountId,
    required this.date,
    this.note = '',
  });

  final String id;

  /// Always positive, in paisa.
  final int amount;
  final String fromAccountId;
  final String toAccountId;
  final DateTime date;
  final String note;

  Map<String, Object?> toMap() => {
    'id': id,
    'amount': amount,
    'from_account_id': fromAccountId,
    'to_account_id': toAccountId,
    'date': date.millisecondsSinceEpoch,
    'note': note,
  };

  factory Transfer.fromMap(Map<String, Object?> m) => Transfer(
    id: m['id']! as String,
    amount: m['amount']! as int,
    fromAccountId: m['from_account_id']! as String,
    toAccountId: m['to_account_id']! as String,
    date: DateTime.fromMillisecondsSinceEpoch(m['date']! as int),
    note: (m['note'] as String?) ?? '',
  );
}

/// A monthly spending ceiling, optionally scoped to one category.
@immutable
class Budget {
  const Budget({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    required this.limit,
    this.categoryId,
    this.alertsEnabled = true,
    this.alertThreshold = 0.8,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String iconName;
  final int colorValue;

  /// Monthly ceiling, in paisa.
  final int limit;
  final String? categoryId;
  final bool alertsEnabled;

  /// Fraction of [limit] at which a warning is raised (0.0–1.0).
  final double alertThreshold;
  final int sortOrder;

  IconData get icon => AppIcons.byName(iconName);
  Color get color => Color(colorValue);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'icon_name': iconName,
    'color_value': colorValue,
    'limit_amount': limit,
    'category_id': categoryId,
    'alerts_enabled': alertsEnabled ? 1 : 0,
    'alert_threshold': alertThreshold,
    'sort_order': sortOrder,
  };

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
    id: m['id']! as String,
    name: m['name']! as String,
    iconName: m['icon_name']! as String,
    colorValue: m['color_value']! as int,
    limit: m['limit_amount']! as int,
    categoryId: m['category_id'] as String?,
    alertsEnabled: ((m['alerts_enabled'] as int?) ?? 1) == 1,
    alertThreshold: ((m['alert_threshold'] as num?) ?? 0.8).toDouble(),
    sortOrder: (m['sort_order'] as int?) ?? 0,
  );

  Budget copyWith({
    String? name,
    String? iconName,
    int? colorValue,
    int? limit,
    String? categoryId,
    bool clearCategory = false,
    bool? alertsEnabled,
    double? alertThreshold,
  }) => Budget(
    id: id,
    name: name ?? this.name,
    iconName: iconName ?? this.iconName,
    colorValue: colorValue ?? this.colorValue,
    limit: limit ?? this.limit,
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    alertsEnabled: alertsEnabled ?? this.alertsEnabled,
    alertThreshold: alertThreshold ?? this.alertThreshold,
    sortOrder: sortOrder,
  );
}

/// A savings target with a deadline.
@immutable
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorValue,
    required this.target,
    required this.createdAt,
    this.opening = 0,
    this.contributed = 0,
    this.deadline,
    this.pinned = false,
  });

  final String id;
  final String name;
  final String iconName;
  final int colorValue;

  /// In paisa.
  final int target;

  /// Put aside before the goal was made, outside any account here.
  final int opening;

  /// Moved into the goal from accounts since. Derived from [GoalMove]s, so it
  /// is never written back with the goal itself.
  final int contributed;
  final DateTime createdAt;
  final DateTime? deadline;

  /// Shown first on the Plan screen. At most one is pinned at a time.
  final bool pinned;

  IconData get icon => AppIcons.byName(iconName);
  Color get color => Color(colorValue);

  int get saved => opening + contributed;
  int get remaining => (target - saved).clamp(0, target);
  double get progress => target == 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  /// What to put in each month to reach the target by the deadline. Null with
  /// no deadline, once it has passed, or when there is nothing left to save.
  int? monthlyNeeded(DateTime today) {
    final end = deadline;
    if (end == null || remaining == 0 || end.isBefore(today)) return null;
    final months = (end.year - today.year) * 12 + end.month - today.month;
    return (remaining / (months < 1 ? 1 : months)).ceil();
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'icon_name': iconName,
    'color_value': colorValue,
    'target_amount': target,
    'saved_amount': opening,
    'created_at': createdAt.millisecondsSinceEpoch,
    'deadline': deadline?.millisecondsSinceEpoch,
    'pinned': pinned ? 1 : 0,
  };

  factory Goal.fromMap(Map<String, Object?> m) => Goal(
    id: m['id']! as String,
    name: m['name']! as String,
    iconName: m['icon_name']! as String,
    colorValue: m['color_value']! as int,
    target: m['target_amount']! as int,
    opening: m['saved_amount']! as int,
    contributed: (m['contributed'] as int?) ?? 0,
    createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at']! as int),
    deadline: _dateOrNull(m['deadline']),
    pinned: ((m['pinned'] as int?) ?? 0) == 1,
  );
}

/// Money put into a goal from an account, or taken back out when negative.
/// Like a [Transfer] it is neither income nor spending.
@immutable
class GoalMove {
  const GoalMove({
    required this.id,
    required this.goalId,
    required this.accountId,
    required this.amount,
    required this.date,
  });

  final String id;
  final String goalId;
  final String accountId;

  /// In paisa. Positive goes into the goal, negative comes back out.
  final int amount;
  final DateTime date;

  Map<String, Object?> toMap() => {
    'id': id,
    'goal_id': goalId,
    'account_id': accountId,
    'amount': amount,
    'date': date.millisecondsSinceEpoch,
  };

  factory GoalMove.fromMap(Map<String, Object?> m) => GoalMove(
    id: m['id']! as String,
    goalId: m['goal_id']! as String,
    accountId: m['account_id']! as String,
    amount: m['amount']! as int,
    date: DateTime.fromMillisecondsSinceEpoch(m['date']! as int),
  );
}

/// Someone money is lent to or borrowed from.
@immutable
class Person {
  const Person({required this.id, required this.name, required this.createdAt});

  final String id;
  final String name;
  final DateTime createdAt;

  String get initial =>
      name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory Person.fromMap(Map<String, Object?> m) => Person(
    id: m['id']! as String,
    name: m['name']! as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at']! as int),
  );
}

/// Money that passed between the user and a [Person], either way. It is
/// neither income nor spending: it is expected back.
@immutable
class Loan {
  const Loan({
    required this.id,
    required this.personId,
    required this.amount,
    required this.date,
    this.accountId,
    this.note = '',
  });

  final String id;
  final String personId;

  /// Null for a debt that moved no account, such as one from before the app.
  final String? accountId;

  /// In paisa. Positive was given to them, negative was received from them.
  final int amount;
  final DateTime date;
  final String note;

  Map<String, Object?> toMap() => {
    'id': id,
    'person_id': personId,
    'account_id': accountId,
    'amount': amount,
    'date': date.millisecondsSinceEpoch,
    'note': note,
  };

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
    id: m['id']! as String,
    personId: m['person_id']! as String,
    accountId: m['account_id'] as String?,
    amount: m['amount']! as int,
    date: DateTime.fromMillisecondsSinceEpoch(m['date']! as int),
    note: m['note']! as String,
  );
}

/// A person with everything that has passed between you.
@immutable
class PersonLedger {
  const PersonLedger(this.person, this.loans);

  final Person person;

  /// Newest first.
  final List<Loan> loans;

  /// Positive when they owe the user, negative when the user owes them.
  int get balance => loans.fold(0, (sum, l) => sum + l.amount);

  /// When the present debt began: the last time the balance left zero, or
  /// crossed it. Null when nothing is owed.
  DateTime? get since {
    DateTime? start;
    var running = 0;
    for (final l in loans.reversed) {
      final before = running;
      running += l.amount;
      if (running == 0) {
        start = null;
      } else if (before.sign != running.sign) {
        start = l.date;
      }
    }
    return start;
  }
}

/// Something that comes due again and again: rent, electricity, internet.
/// Paying it records an ordinary transaction and moves [nextDue] along.
@immutable
class Bill {
  const Bill({
    required this.id,
    required this.name,
    required this.amount,
    required this.categoryId,
    required this.nextDue,
    required this.dueDay,
    this.accountId,
    this.everyMonths = 1,
  });

  final String id;
  final String name;

  /// What it usually costs, in paisa. The real amount is entered on paying.
  final int amount;
  final String categoryId;

  /// The account it is usually paid from, if that account still exists.
  final String? accountId;
  final DateTime nextDue;

  /// Day of the month it falls on, kept apart from [nextDue] so a bill due on
  /// the 31st returns to the 31st after passing through February.
  final int dueDay;
  final int everyMonths;

  DateTime dueAfter(DateTime due) {
    final lastDay = DateTime(due.year, due.month + everyMonths + 1, 0).day;
    return DateTime(
      due.year,
      due.month + everyMonths,
      dueDay > lastDay ? lastDay : dueDay,
    );
  }

  Bill withNextDue(DateTime due) => Bill(
    id: id,
    name: name,
    amount: amount,
    categoryId: categoryId,
    accountId: accountId,
    nextDue: due,
    dueDay: dueDay,
    everyMonths: everyMonths,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'amount': amount,
    'category_id': categoryId,
    'account_id': accountId,
    'next_due': nextDue.millisecondsSinceEpoch,
    'due_day': dueDay,
    'every_months': everyMonths,
  };

  factory Bill.fromMap(Map<String, Object?> m) => Bill(
    id: m['id']! as String,
    name: m['name']! as String,
    amount: m['amount']! as int,
    categoryId: m['category_id']! as String,
    accountId: m['account_id'] as String?,
    nextDue: DateTime.fromMillisecondsSinceEpoch(m['next_due']! as int),
    dueDay: m['due_day']! as int,
    everyMonths: m['every_months']! as int,
  );
}

DateTime? _dateOrNull(Object? ms) =>
    ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms as int);

/// A transaction joined with the rows it points at — what the UI actually needs.
@immutable
class TxnView {
  const TxnView({
    required this.txn,
    required this.category,
    required this.account,
    required this.runningBalance,
  });

  final Txn txn;
  final Category category;
  final Account account;

  /// Balance across all accounts immediately after this transaction.
  final int runningBalance;

  Color get accent => category.color;

  /// The palette comes from the caller: a model has no BuildContext, and
  /// the positive and negative hues differ between appearances.
  Color amountColor(AppPalette p) => txn.type.isIncome ? p.income : p.expense;
}
