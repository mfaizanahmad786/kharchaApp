import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../db/app_database.dart';
import '../models/entry.dart';
import '../models/models.dart';

/// One slice of a breakdown: a category and what it adds up to over a window.
class CategoryTotal {
  const CategoryTotal({
    required this.category,
    required this.total,
    required this.count,
    required this.previousTotal,
  });

  final Category category;
  final int total;
  final int count;

  /// Same category over the previous window, for the "vs last month" badge.
  final int previousTotal;

  /// Signed percentage change against [previousTotal]; null when there is no
  /// baseline to compare against.
  double? get changePercent {
    if (previousTotal == 0) return null;
    return (total - previousTotal) / previousTotal * 100;
  }
}

/// A budget paired with what has actually been spent against it this period.
class BudgetStatus {
  const BudgetStatus({required this.budget, required this.spent});

  final Budget budget;
  final int spent;

  int get remaining => budget.limit - spent;
  double get progress =>
      budget.limit == 0 ? 0 : (spent / budget.limit).clamp(0.0, 1.0);
  double get rawProgress => budget.limit == 0 ? 0 : spent / budget.limit;
  bool get isOver => spent > budget.limit;
  bool get isNearLimit =>
      budget.alertsEnabled && !isOver && rawProgress >= budget.alertThreshold;
  bool get needsAttention => budget.alertsEnabled && (isOver || isNearLimit);
}

class Totals {
  const Totals({required this.income, required this.expense});
  final int income;
  final int expense;
  int get net => income - expense;

  static const zero = Totals(income: 0, expense: 0);
}

/// Every read and write in the app goes through here.
class FinanceRepository {
  FinanceRepository(this._app);

  final AppDatabase _app;
  static const _uuid = Uuid();

  Database get _db => _app.db;

  /// Arguments for `date BETWEEN ? AND ?`, either end of which may be open.
  static List<int> _window(DateTime? from, DateTime? to) => [
    from?.millisecondsSinceEpoch ?? 0,
    to?.millisecondsSinceEpoch ?? 1 << 52,
  ];

  /// Updates the row in place, or inserts it when it is new.
  ///
  /// Never `ConflictAlgorithm.replace`: SQLite carries that out as a delete
  /// and an insert, and the delete cascades. Renaming an account that way
  /// erased every transaction in it.
  Future<void> _upsert(String table, Map<String, Object?> row) =>
      _db.transaction((t) async {
        final updated = await t.update(
          table,
          row,
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        if (updated == 0) await t.insert(table, row);
      });

  // ---------------------------------------------------------------- accounts

  Future<List<Account>> accounts() async {
    final rows = await _db.query(
      'accounts',
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(Account.fromMap).toList(growable: false);
  }

  Future<void> upsertAccount(Account a) => _upsert('accounts', a.toMap());

  /// Deletes an account and, by cascade, its transactions and transfers.
  ///
  /// Money it had sent to (or taken from) another account or a goal really
  /// moved, so that is folded into the other side's opening amount first.
  /// Otherwise deleting one account would quietly change the rest.
  Future<void> deleteAccount(String id) => _db.transaction((t) async {
    await t.rawUpdate(
      '''UPDATE accounts SET opening_balance = opening_balance
           + (SELECT COALESCE(SUM(amount), 0) FROM transfers
              WHERE from_account_id = ?1 AND to_account_id = accounts.id)
           - (SELECT COALESCE(SUM(amount), 0) FROM transfers
              WHERE to_account_id = ?1 AND from_account_id = accounts.id)
         WHERE id <> ?1''',
      [id],
    );
    await t.rawUpdate(
      '''UPDATE goals SET saved_amount = saved_amount
           + (SELECT COALESCE(SUM(amount), 0) FROM goal_moves
              WHERE account_id = ?1 AND goal_id = goals.id)''',
      [id],
    );
    await t.delete('accounts', where: 'id = ?', whereArgs: [id]);
  });

  /// What each account holds now: its opening balance, plus income, minus
  /// spending, plus or minus transfers, minus what went into goals or is out on loan. These add
  /// up to [currentBalance].
  Future<Map<String, int>> accountBalances() async {
    final rows = await _db.rawQuery('''
      SELECT a.id, a.opening_balance
        + (SELECT COALESCE(SUM(CASE WHEN type = 'income' THEN amount
                                    ELSE -amount END), 0)
           FROM txns WHERE account_id = a.id)
        + (SELECT COALESCE(SUM(amount), 0) FROM transfers
           WHERE to_account_id = a.id)
        - (SELECT COALESCE(SUM(amount), 0) FROM transfers
           WHERE from_account_id = a.id)
        - (SELECT COALESCE(SUM(amount), 0) FROM goal_moves
           WHERE account_id = a.id)
        - (SELECT COALESCE(SUM(amount), 0) FROM loans
           WHERE account_id = a.id) AS balance
      FROM accounts a''');
    return {for (final r in rows) r['id']! as String: r['balance']! as int};
  }

  // --------------------------------------------------------------- transfers

  /// Newest first.
  Future<List<Transfer>> transfers({DateTime? from, DateTime? to}) async {
    final rows = await _db.query(
      'transfers',
      where: 'date BETWEEN ? AND ?',
      whereArgs: _window(from, to),
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Transfer.fromMap).toList(growable: false);
  }

  Future<String> addTransfer({
    required int amount,
    required String fromAccountId,
    required String toAccountId,
    required DateTime date,
    String note = '',
  }) async {
    final transfer = Transfer(
      id: _uuid.v4(),
      amount: amount.abs(),
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      date: date,
      note: note,
    );
    await restoreTransfer(transfer);
    return transfer.id;
  }

  /// Puts back a transfer exactly as it was, for undoing a delete.
  Future<void> restoreTransfer(Transfer t) =>
      _db.insert('transfers', t.toMap());

  Future<void> deleteTransfer(String id) =>
      _db.delete('transfers', where: 'id = ?', whereArgs: [id]);

  // -------------------------------------------------------------- categories

  Future<List<Category>> categories({TxType? type}) async {
    final rows = await _db.query(
      'categories',
      where: type == null ? null : 'type = ?',
      whereArgs: type == null ? null : [type.db],
      orderBy: 'sort_order ASC, name ASC',
    );
    return rows.map(Category.fromMap).toList(growable: false);
  }

  Future<void> upsertCategory(Category c) => _upsert('categories', c.toMap());

  /// Refuses to delete a category that transactions or bills still point at.
  Future<bool> deleteCategory(String id) async {
    final used = Sqflite.firstIntValue(
      await _db.rawQuery(
        '''SELECT (SELECT COUNT(*) FROM txns WHERE category_id = ?1)
                + (SELECT COUNT(*) FROM bills WHERE category_id = ?1)''',
        [id],
      ),
    );
    if ((used ?? 0) > 0) return false;
    await _db.delete('categories', where: 'id = ?', whereArgs: [id]);
    return true;
  }

  // ------------------------------------------------------------ transactions

  Future<List<Txn>> transactions({
    DateTime? from,
    DateTime? to,
    TxType? type,
    String? categoryId,
    String? accountId,
    int? limit,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) {
      where.add('date >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.add('date <= ?');
      args.add(to.millisecondsSinceEpoch);
    }
    if (type != null) {
      where.add('type = ?');
      args.add(type.db);
    }
    if (categoryId != null) {
      where.add('category_id = ?');
      args.add(categoryId);
    }
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    final rows = await _db.query(
      'txns',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'date DESC, id DESC',
      limit: limit,
    );
    return rows.map(Txn.fromMap).toList(growable: false);
  }

  Future<Txn?> transactionById(String id) async {
    final rows = await _db.query(
      'txns',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Txn.fromMap(rows.first);
  }

  Future<String> addTransaction({
    required int amount,
    required TxType type,
    required String categoryId,
    required String accountId,
    required DateTime date,
    String note = '',
    List<String> tags = const [],
  }) async {
    final txn = Txn(
      id: _uuid.v4(),
      amount: amount.abs(),
      type: type,
      categoryId: categoryId,
      accountId: accountId,
      date: date,
      note: note,
      tags: tags,
    );
    await _db.insert('txns', txn.toMap());
    return txn.id;
  }

  Future<void> updateTransaction(Txn t) =>
      _db.update('txns', t.toMap(), where: 'id = ?', whereArgs: [t.id]);

  /// Deletes a transaction. If it was the latest payment of a bill, the bill
  /// is due again on the date that payment had covered.
  Future<void> deleteTransaction(String id) => _db.transaction((t) async {
    final rows = await t.query('txns', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    final txn = Txn.fromMap(rows.first);
    await t.delete('txns', where: 'id = ?', whereArgs: [id]);
    if (txn.billId == null) return;

    final later = Sqflite.firstIntValue(
      await t.rawQuery(
        'SELECT COUNT(*) FROM txns WHERE bill_id = ? AND bill_due > ?',
        [txn.billId, txn.billDue!.millisecondsSinceEpoch],
      ),
    );
    if (later == 0) await _setNextDue(t, txn.billId!, txn.billDue!);
  });

  /// Puts back a deleted transaction exactly as it was, bill and all.
  Future<void> restoreTransaction(Txn txn) => _db.transaction((t) async {
    await t.insert('txns', txn.toMap());
    if (txn.billId == null) return;
    final rows = await t.query(
      'bills',
      where: 'id = ?',
      whereArgs: [txn.billId],
    );
    final bill = Bill.fromMap(rows.single);
    if (bill.nextDue == txn.billDue) {
      await _setNextDue(t, bill.id, bill.dueAfter(txn.billDue!));
    }
  });

  /// Joins transactions to their category/account and threads a running
  /// all-accounts balance through them, newest first.
  Future<List<TxnView>> hydrate(List<Txn> txns) async {
    if (txns.isEmpty) return const [];
    final cats = {for (final c in await categories()) c.id: c};
    final accs = {for (final a in await accounts()) a.id: a};

    // Balance at the moment just before the oldest row in this list.
    final oldest = txns.last;
    final opening =
        Sqflite.firstIntValue(
          await _db.rawQuery(
            'SELECT COALESCE(SUM(opening_balance), 0) FROM accounts',
          ),
        ) ??
        0;
    final priorNet =
        Sqflite.firstIntValue(
          await _db.rawQuery(
            '''SELECT COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE -amount END), 0)
             FROM txns WHERE date < ? OR (date = ? AND id < ?)''',
            [
              oldest.date.millisecondsSinceEpoch,
              oldest.date.millisecondsSinceEpoch,
              oldest.id,
            ],
          ),
        ) ??
        0;

    // Money that left the accounts for a goal or a person, oldest first, to
    // be taken off the running balance as the walk passes each date.
    final moves = [
      for (final m in await _goalMoves()) (date: m.date, amount: m.amount),
      for (final l in await _loans())
        if (l.accountId != null) (date: l.date, amount: l.amount),
    ]..sort((a, b) => a.date.compareTo(b.date));
    var nextMove = 0;

    // Walk oldest -> newest accumulating, then flip back to newest-first.
    var running = opening + priorNet;
    final ascending = txns.reversed.toList(growable: false);
    final out = <TxnView>[];
    final fallbackCat = Category(
      id: '_missing',
      name: 'Uncategorised',
      iconName: 'other',
      colorValue: 0xFF9A9AA6,
      type: TxType.expense,
    );
    const fallbackAcc = Account(
      id: '_missing',
      name: 'Account',
      iconName: 'wallet',
      colorValue: 0xFF9A9AA6,
      openingBalance: 0,
    );
    for (final t in ascending) {
      while (nextMove < moves.length && !moves[nextMove].date.isAfter(t.date)) {
        running -= moves[nextMove++].amount;
      }
      running += t.signed;
      out.add(
        TxnView(
          txn: t,
          category: cats[t.categoryId] ?? fallbackCat,
          account: accs[t.accountId] ?? fallbackAcc,
          runningBalance: running,
        ),
      );
    }
    return out.reversed.toList(growable: false);
  }

  // ------------------------------------------------------------------ totals

  /// What all the accounts hold together. Money in goals is not in them.
  Future<int> currentBalance() async =>
      (await accountBalances()).values.fold<int>(0, (a, b) => a + b);

  Future<Totals> totals(DateTime from, DateTime to) async {
    final rows = await _db.rawQuery(
      'SELECT type, COALESCE(SUM(amount), 0) AS total FROM txns '
      'WHERE date BETWEEN ? AND ? GROUP BY type',
      [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
    );
    var income = 0;
    var expense = 0;
    for (final r in rows) {
      final total = (r['total'] as num?)?.toInt() ?? 0;
      if (r['type'] == 'income') {
        income = total;
      } else {
        expense = total;
      }
    }
    return Totals(income: income, expense: expense);
  }

  Future<int> sumFor({
    required DateTime from,
    required DateTime to,
    required TxType type,
    String? categoryId,
  }) async {
    final where = StringBuffer('date BETWEEN ? AND ? AND type = ?');
    final args = <Object?>[
      from.millisecondsSinceEpoch,
      to.millisecondsSinceEpoch,
      type.db,
    ];
    if (categoryId != null) {
      where.write(' AND category_id = ?');
      args.add(categoryId);
    }
    return Sqflite.firstIntValue(
          await _db.rawQuery(
            'SELECT COALESCE(SUM(amount), 0) FROM txns WHERE $where',
            args,
          ),
        ) ??
        0;
  }

  /// Per-category totals for a window, each carrying the same category's total
  /// over a baseline window.
  ///
  /// Callers comparing calendar months must pass [previousFrom]/[previousTo]
  /// explicitly: months differ in length, so a same-length window ending where
  /// this one starts would silently clip a day off the shorter neighbour.
  Future<List<CategoryTotal>> breakdown({
    required DateTime from,
    required DateTime to,
    required TxType type,
    DateTime? previousFrom,
    DateTime? previousTo,
  }) async {
    final prevTo = previousTo ?? from.subtract(const Duration(milliseconds: 1));
    final prevFrom = previousFrom ?? prevTo.subtract(to.difference(from));

    Future<Map<String, (int, int)>> agg(DateTime a, DateTime b) async {
      final rows = await _db.rawQuery(
        'SELECT category_id, COALESCE(SUM(amount), 0) AS total, COUNT(*) AS n '
        'FROM txns WHERE date BETWEEN ? AND ? AND type = ? GROUP BY category_id',
        [a.millisecondsSinceEpoch, b.millisecondsSinceEpoch, type.db],
      );
      return {
        for (final r in rows)
          r['category_id']! as String: (
            (r['total'] as num).toInt(),
            (r['n'] as num).toInt(),
          ),
      };
    }

    final current = await agg(from, to);
    final previous = await agg(prevFrom, prevTo);
    final cats = {for (final c in await categories(type: type)) c.id: c};

    final out = <CategoryTotal>[];
    for (final entry in current.entries) {
      final cat = cats[entry.key];
      if (cat == null) continue;
      out.add(
        CategoryTotal(
          category: cat,
          total: entry.value.$1,
          count: entry.value.$2,
          previousTotal: previous[entry.key]?.$1 ?? 0,
        ),
      );
    }
    out.sort((a, b) => b.total.compareTo(a.total));
    return out;
  }

  /// Daily sums across a window, zero-filled, oldest first. Drives the bar chart.
  Future<List<({DateTime day, int total})>> dailySeries({
    required DateTime from,
    required DateTime to,
    required TxType type,
  }) async {
    final rows = await _db.rawQuery(
      'SELECT date, amount FROM txns WHERE date BETWEEN ? AND ? AND type = ?',
      [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch, type.db],
    );
    final buckets = <int, int>{};
    for (final r in rows) {
      final d = DateTime.fromMillisecondsSinceEpoch(r['date']! as int);
      final key = DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
      buckets[key] = (buckets[key] ?? 0) + (r['amount']! as int);
    }
    final out = <({DateTime day, int total})>[];
    var cursor = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day);
    while (!cursor.isAfter(end)) {
      out.add((
        day: cursor,
        total: buckets[cursor.millisecondsSinceEpoch] ?? 0,
      ));
      cursor = cursor.add(const Duration(days: 1));
    }
    return out;
  }

  // ----------------------------------------------------------------- budgets

  Future<List<BudgetStatus>> budgetStatuses(DateTime month) async {
    final from = DateTime(month.year, month.month);
    final to = DateTime(
      month.year,
      month.month + 1,
    ).subtract(const Duration(milliseconds: 1));
    final rows = await _db.query(
      'budgets',
      orderBy: 'sort_order ASC, name ASC',
    );
    final out = <BudgetStatus>[];
    for (final r in rows) {
      final b = Budget.fromMap(r);
      final spent = await sumFor(
        from: from,
        to: to,
        type: TxType.expense,
        categoryId: b.categoryId,
      );
      out.add(BudgetStatus(budget: b, spent: spent));
    }
    return out;
  }

  Future<void> upsertBudget(Budget b) => _upsert('budgets', b.toMap());

  Future<void> deleteBudget(String id) =>
      _db.delete('budgets', where: 'id = ?', whereArgs: [id]);

  String newId() => _uuid.v4();

  // ---------------------------------------------------------------- activity

  /// Everything that happened in a window, newest first.
  Future<List<Entry>> entries({DateTime? from, DateTime? to}) async {
    final accs = {for (final a in await accounts()) a.id: a};
    final byGoal = {for (final g in await goals()) g.id: g};
    final byPerson = {for (final l in await people()) l.person.id: l.person};
    return <Entry>[
      for (final v in await hydrate(await transactions(from: from, to: to)))
        TxnEntry(v),
      for (final t in await transfers(from: from, to: to))
        TransferEntry(
          t,
          from: accs[t.fromAccountId]!,
          to: accs[t.toAccountId]!,
        ),
      for (final m in await _goalMoves(from: from, to: to))
        GoalEntry(m, goal: byGoal[m.goalId]!, account: accs[m.accountId]!),
      // A loan without an account moved nothing, so it is not activity.
      for (final l in await _loans(from: from, to: to))
        if (l.accountId != null)
          LoanEntry(
            l,
            person: byPerson[l.personId]!,
            account: accs[l.accountId]!,
          ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  // ------------------------------------------------------------------- bills

  /// Soonest first.
  Future<List<Bill>> bills() async {
    final rows = await _db.query('bills', orderBy: 'next_due ASC, name ASC');
    return rows.map(Bill.fromMap).toList(growable: false);
  }

  Future<void> upsertBill(Bill b) => _upsert('bills', b.toMap());

  /// The payments already made stay, as ordinary transactions.
  Future<void> deleteBill(String id) =>
      _db.delete('bills', where: 'id = ?', whereArgs: [id]);

  static Future<void> _setNextDue(
    DatabaseExecutor t,
    String billId,
    DateTime due,
  ) => t.update(
    'bills',
    {'next_due': due.millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [billId],
  );

  /// Records a payment of the bill's next due date and moves it along.
  /// Undone by deleting the transaction whose id this returns.
  Future<String> payBill(
    Bill bill, {
    required int amount,
    required String accountId,
    required DateTime date,
  }) async {
    final txn = Txn(
      id: _uuid.v4(),
      amount: amount,
      type: TxType.expense,
      categoryId: bill.categoryId,
      accountId: accountId,
      date: date,
      note: bill.name,
      billId: bill.id,
      billDue: bill.nextDue,
    );
    await _db.transaction((t) async {
      await t.insert('txns', txn.toMap());
      await _setNextDue(t, bill.id, bill.dueAfter(bill.nextDue));
    });
    return txn.id;
  }

  // ------------------------------------------------------------------- goals

  /// Newest first.
  Future<List<GoalMove>> _goalMoves({DateTime? from, DateTime? to}) async {
    final rows = await _db.query(
      'goal_moves',
      where: 'date BETWEEN ? AND ?',
      whereArgs: _window(from, to),
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(GoalMove.fromMap).toList(growable: false);
  }

  /// Moves money from an account into a goal, or back when [amount] is
  /// negative.
  Future<String> addGoalMove({
    required String goalId,
    required String accountId,
    required int amount,
    required DateTime date,
  }) async {
    final move = GoalMove(
      id: _uuid.v4(),
      goalId: goalId,
      accountId: accountId,
      amount: amount,
      date: date,
    );
    await restoreGoalMove(move);
    return move.id;
  }

  Future<void> restoreGoalMove(GoalMove m) =>
      _db.insert('goal_moves', m.toMap());

  Future<void> deleteGoalMove(String id) =>
      _db.delete('goal_moves', where: 'id = ?', whereArgs: [id]);

  /// Pinned first, then newest. `id` breaks the tie so the order never
  /// depends on rowid: the seeded goals share a creation time, and a
  /// `ConflictAlgorithm.replace` rewrites the row, which used to reshuffle
  /// which goal the Plan screen featured.
  Future<List<Goal>> goals() async {
    final rows = await _db.rawQuery('''
      SELECT g.*, (SELECT COALESCE(SUM(amount), 0) FROM goal_moves
                   WHERE goal_id = g.id) AS contributed
      FROM goals g ORDER BY pinned DESC, created_at DESC, id ASC''');
    return rows.map(Goal.fromMap).toList(growable: false);
  }

  /// Puts one goal first on the Plan screen. At most one is pinned, so this
  /// clears the others in the same transaction.
  Future<void> setPinnedGoal(String id, {required bool pinned}) async {
    await _db.transaction((t) async {
      if (pinned) {
        await t.update('goals', {'pinned': 0}, where: 'pinned = 1');
      }
      await t.update(
        'goals',
        {'pinned': pinned ? 1 : 0},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> upsertGoal(Goal g) => _upsert('goals', g.toMap());

  Future<void> deleteGoal(String id) =>
      _db.delete('goals', where: 'id = ?', whereArgs: [id]);

  // ------------------------------------------------------------------ udhaar

  /// Newest first.
  Future<List<Loan>> _loans({DateTime? from, DateTime? to}) async {
    final rows = await _db.query(
      'loans',
      where: 'date BETWEEN ? AND ?',
      whereArgs: _window(from, to),
      orderBy: 'date DESC, id DESC',
    );
    return rows.map(Loan.fromMap).toList(growable: false);
  }

  /// Everyone, by name, each with their loans.
  Future<List<PersonLedger>> people() async {
    final loans = <String, List<Loan>>{};
    for (final l in await _loans()) {
      (loans[l.personId] ??= []).add(l);
    }
    final rows = await _db.query('people', orderBy: 'name COLLATE NOCASE, id');
    return [
      for (final p in rows.map(Person.fromMap))
        PersonLedger(p, loans[p.id] ?? const []),
    ];
  }

  Future<void> upsertPerson(Person p) => _upsert('people', p.toMap());

  /// Records money passing to (positive) or from (negative) a person, adding
  /// them first if they are new.
  Future<String> addLoan({
    required Person person,
    required int amount,
    required DateTime date,
    String? accountId,
    String note = '',
  }) async {
    final loan = Loan(
      id: _uuid.v4(),
      personId: person.id,
      accountId: accountId,
      amount: amount,
      date: date,
      note: note,
    );
    await _db.transaction((t) async {
      await t.insert(
        'people',
        person.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await t.insert('loans', loan.toMap());
    });
    return loan.id;
  }

  Future<void> restoreLoan(Loan l) => _db.insert('loans', l.toMap());

  Future<void> deleteLoan(String id) =>
      _db.delete('loans', where: 'id = ?', whereArgs: [id]);

  /// Forgets a person and their loans. The money did change hands, so what
  /// each account holds stays as it is.
  Future<void> deletePerson(String id) => _db.transaction((t) async {
    await t.rawUpdate(
      '''UPDATE accounts SET opening_balance = opening_balance
           - (SELECT COALESCE(SUM(amount), 0) FROM loans
              WHERE person_id = ?1 AND account_id = accounts.id)''',
      [id],
    );
    await t.delete('people', where: 'id = ?', whereArgs: [id]);
  });

  // ------------------------------------------------------------- maintenance

  Future<TableRows> snapshot() => _app.snapshot();
  Future<void> replaceAll(TableRows rows) => _app.replaceAll(rows);

  Future<void> loadSample() => _app.loadSample();
  Future<void> startOver() => _app.startOver();

  /// What a new user said they have, and mean to spend in a month. The bank
  /// account is only made when there is something to say about it.
  Future<void> setUp({
    required int cash,
    required int? bank,
    required int monthlyBudget,
  }) async {
    Account account(String id, String name, String icon, int color, int has) =>
        Account(
          id: id,
          name: name,
          iconName: icon,
          colorValue: color,
          openingBalance: has,
          sortOrder: id == 'acc_cash' ? 0 : 1,
        );
    await upsertAccount(account('acc_cash', 'Cash', 'cash', 0xFF8B5CF6, cash));
    if (bank != null) {
      await upsertAccount(
        account('acc_bank', 'Bank', 'bank', 0xFF4A9BF0, bank),
      );
    }
    if (monthlyBudget > 0) {
      await upsertBudget(
        Budget(
          id: 'bud_all',
          name: 'Everything this month',
          iconName: 'wallet',
          colorValue: 0xFF8B5CF6,
          limit: monthlyBudget,
          categoryId: null,
          alertsEnabled: true,
          alertThreshold: 0.9,
          sortOrder: 0,
        ),
      );
    }
  }

  Future<void> clearTransactions() => _app.clearTransactions();
}
