import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/data/db/app_database.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late AppDatabase db;
  late FinanceRepository repo;

  // A fixed month so the windows in these tests never depend on "now".
  final june = DateTime(2026, 6);
  final juneEnd = DateTime(2026, 7).subtract(const Duration(milliseconds: 1));
  final may = DateTime(2026, 5);

  setUp(() async {
    db = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      firstRows: FirstRows.none,
    );
    repo = FinanceRepository(db);

    await repo.upsertAccount(
      const Account(
        id: 'acc',
        name: 'Cash',
        iconName: 'cash',
        colorValue: 0xFF000000,
        openingBalance: 100000, // Rs\u00A01,000
      ),
    );
    await repo.upsertCategory(
      const Category(
        id: 'food',
        name: 'Food',
        iconName: 'cafe',
        colorValue: 0xFF000000,
        type: TxType.expense,
      ),
    );
    await repo.upsertCategory(
      const Category(
        id: 'travel',
        name: 'Travel',
        iconName: 'travel',
        colorValue: 0xFF000000,
        type: TxType.expense,
      ),
    );
    await repo.upsertCategory(
      const Category(
        id: 'pay',
        name: 'Salary',
        iconName: 'salary',
        colorValue: 0xFF000000,
        type: TxType.income,
      ),
    );
  });

  tearDown(() => db.close());

  Future<void> add(int amount, TxType type, String cat, DateTime date) =>
      repo.addTransaction(
        amount: amount,
        type: type,
        categoryId: cat,
        accountId: 'acc',
        date: date,
      );

  group('balance', () {
    test('is the opening balance plus the signed transaction total', () async {
      await add(50000, TxType.income, 'pay', DateTime(2026, 6, 2));
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 3));

      expect(await repo.currentBalance(), 100000 + 50000 - 20000);
    });

    test(
      'an amount is stored as a magnitude whatever sign is passed',
      () async {
        await repo.addTransaction(
          amount: -7500,
          type: TxType.expense,
          categoryId: 'food',
          accountId: 'acc',
          date: DateTime(2026, 6, 4),
        );
        final txns = await repo.transactions();
        expect(txns.single.amount, 7500);
        expect(txns.single.signed, -7500);
      },
    );
  });

  group('totals', () {
    test('separates income from expense inside the window', () async {
      await add(50000, TxType.income, 'pay', DateTime(2026, 6, 2));
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 3));
      await add(99999, TxType.expense, 'food', DateTime(2026, 5, 3)); // outside

      final t = await repo.totals(june, juneEnd);
      expect(t.income, 50000);
      expect(t.expense, 20000);
      expect(t.net, 30000);
    });

    test('includes transactions sitting exactly on the window edges', () async {
      await add(1000, TxType.expense, 'food', june);
      await add(2000, TxType.expense, 'food', juneEnd);

      expect((await repo.totals(june, juneEnd)).expense, 3000);
    });
  });

  group('hydrate', () {
    test('threads a running balance and returns newest first', () async {
      await add(50000, TxType.income, 'pay', DateTime(2026, 6, 1));
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 2));
      await add(5000, TxType.expense, 'travel', DateTime(2026, 6, 3));

      final views = await repo.hydrate(await repo.transactions());

      expect(views.map((v) => v.category.name), ['Travel', 'Food', 'Salary']);
      // Newest first: 125000, then 130000, then 150000.
      expect(views[0].runningBalance, 125000);
      expect(views[1].runningBalance, 130000);
      expect(views[2].runningBalance, 150000);
      // The newest row must agree with the headline balance.
      expect(views.first.runningBalance, await repo.currentBalance());
    });

    test('offsets a partial page by everything that came before it', () async {
      await add(50000, TxType.income, 'pay', DateTime(2026, 6, 1));
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 2));

      final page = await repo.transactions(limit: 1); // newest only
      final views = await repo.hydrate(page);
      expect(views.single.runningBalance, 130000);
    });

    test('returns nothing for an empty page', () async {
      expect(await repo.hydrate([]), isEmpty);
    });
  });

  group('breakdown', () {
    test('ranks categories and compares with the previous window', () async {
      await add(30000, TxType.expense, 'food', DateTime(2026, 6, 5));
      await add(10000, TxType.expense, 'travel', DateTime(2026, 6, 6));
      await add(20000, TxType.expense, 'food', may); // previous window

      final rows = await repo.breakdown(
        from: june,
        to: juneEnd,
        type: TxType.expense,
        previousFrom: may,
        previousTo: june.subtract(const Duration(milliseconds: 1)),
      );

      expect(rows.map((r) => r.category.id), ['food', 'travel']);
      expect(rows.first.total, 30000);
      expect(rows.first.previousTotal, 20000);
      expect(rows.first.changePercent, closeTo(50, 0.001));
      // No baseline last month, so there is nothing to compare against.
      expect(rows.last.previousTotal, 0);
      expect(rows.last.changePercent, isNull);
    });

    test('ignores the other direction', () async {
      await add(30000, TxType.expense, 'food', DateTime(2026, 6, 5));
      await add(80000, TxType.income, 'pay', DateTime(2026, 6, 5));

      final rows = await repo.breakdown(
        from: june,
        to: juneEnd,
        type: TxType.expense,
      );
      expect(rows.single.category.id, 'food');
    });
  });

  group('daily series', () {
    test('zero-fills every day of the window, oldest first', () async {
      await add(1000, TxType.expense, 'food', DateTime(2026, 6, 2, 9));
      await add(2000, TxType.expense, 'food', DateTime(2026, 6, 2, 18));

      final series = await repo.dailySeries(
        from: june,
        to: juneEnd,
        type: TxType.expense,
      );

      expect(series.length, 30);
      expect(series.first.day, DateTime(2026, 6, 1));
      expect(series[0].total, 0);
      expect(series[1].total, 3000); // both of the 2nd's rows, summed
    });
  });

  group('budgets', () {
    setUp(() async {
      await repo.upsertBudget(
        const Budget(
          id: 'b_food',
          name: 'Food',
          iconName: 'cafe',
          colorValue: 0xFF000000,
          limit: 10000,
          categoryId: 'food',
          alertThreshold: 0.8,
        ),
      );
    });

    test('counts only its own category', () async {
      await add(4000, TxType.expense, 'food', DateTime(2026, 6, 5));
      await add(9000, TxType.expense, 'travel', DateTime(2026, 6, 5));

      final s = (await repo.budgetStatuses(june)).single;
      expect(s.spent, 4000);
      expect(s.remaining, 6000);
      expect(s.needsAttention, isFalse);
    });

    test('warns once past the threshold but under the limit', () async {
      await add(8500, TxType.expense, 'food', DateTime(2026, 6, 5));

      final s = (await repo.budgetStatuses(june)).single;
      expect(s.isNearLimit, isTrue);
      expect(s.isOver, isFalse);
      expect(s.needsAttention, isTrue);
    });

    test(
      'reports going over, and clamps the bar while rawProgress does not',
      () async {
        await add(15000, TxType.expense, 'food', DateTime(2026, 6, 5));

        final s = (await repo.budgetStatuses(june)).single;
        expect(s.isOver, isTrue);
        expect(s.remaining, -5000);
        expect(s.progress, 1.0);
        expect(s.rawProgress, closeTo(1.5, 0.001));
      },
    );

    test('stays silent when alerts are switched off', () async {
      await repo.upsertBudget(
        const Budget(
          id: 'b_food',
          name: 'Food',
          iconName: 'cafe',
          colorValue: 0xFF000000,
          limit: 10000,
          categoryId: 'food',
          alertsEnabled: false,
        ),
      );
      await add(15000, TxType.expense, 'food', DateTime(2026, 6, 5));

      expect((await repo.budgetStatuses(june)).single.needsAttention, isFalse);
    });

    test('a budget with no category covers all spending', () async {
      await repo.deleteBudget('b_food');
      await repo.upsertBudget(
        const Budget(
          id: 'b_all',
          name: 'Everything',
          iconName: 'wallet',
          colorValue: 0xFF000000,
          limit: 100000,
        ),
      );
      await add(4000, TxType.expense, 'food', DateTime(2026, 6, 5));
      await add(9000, TxType.expense, 'travel', DateTime(2026, 6, 5));

      expect((await repo.budgetStatuses(june)).single.spent, 13000);
    });
  });

  group('categories', () {
    test('refuses to delete one that still has transactions', () async {
      await add(1000, TxType.expense, 'food', DateTime(2026, 6, 5));

      expect(await repo.deleteCategory('food'), isFalse);
      expect((await repo.categories()).map((c) => c.id), contains('food'));
    });

    test('deletes an unused one', () async {
      expect(await repo.deleteCategory('travel'), isTrue);
      expect(
        (await repo.categories()).map((c) => c.id),
        isNot(contains('travel')),
      );
    });
  });

  group('goals', () {
    Future<void> seedGoal(String id, {bool pinned = false}) => repo.upsertGoal(
      Goal(
        id: id,
        name: id,
        iconName: 'savings',
        colorValue: 0xFF000000,
        target: 100000,
        // Every seeded goal shares a creation time, which is what made the
        // ordering fragile in the first place.
        createdAt: DateTime(2026, 1, 1),
        pinned: pinned,
      ),
    );

    test('ordering does not depend on which row was written last', () async {
      await seedGoal('a');
      await seedGoal('b');
      await seedGoal('c');
      expect((await repo.goals()).map((g) => g.id), ['a', 'b', 'c']);

      // upsert replaces the row, which gives it a new rowid. The Plan screen
      // features goals.first, so a tie broken by rowid moved the pinned goal
      // every time one was edited.
      await seedGoal('a');
      expect((await repo.goals()).map((g) => g.id), ['a', 'b', 'c']);
    });

    test('the pinned goal sorts first whatever its age', () async {
      await seedGoal('a');
      await seedGoal('b');
      await repo.setPinnedGoal('c', pinned: true);
      await seedGoal('c', pinned: true);
      await repo.setPinnedGoal('c', pinned: true);
      expect((await repo.goals()).first.id, 'c');
    });

    test('pinning one goal unpins the rest', () async {
      await seedGoal('a', pinned: true);
      await seedGoal('b');
      await repo.setPinnedGoal('b', pinned: true);

      final goals = await repo.goals();
      expect(goals.where((g) => g.pinned).map((g) => g.id), ['b']);
      expect(goals.first.id, 'b');
    });

    test('unpinning leaves nothing pinned', () async {
      await seedGoal('a', pinned: true);
      await repo.setPinnedGoal('a', pinned: false);
      expect((await repo.goals()).any((g) => g.pinned), isFalse);
    });

    test('money moves between an account and a goal', () async {
      await seedGoal('car');
      final when = DateTime(2026, 6, 5);
      await repo.addGoalMove(
        goalId: 'car',
        accountId: 'acc',
        amount: 30000,
        date: when,
      );
      final out = await repo.addGoalMove(
        goalId: 'car',
        accountId: 'acc',
        amount: -10000,
        date: when,
      );
      expect((await repo.goals()).single.saved, 20000);
      expect(await repo.accountBalances(), {'acc': 80000});
      expect(await repo.currentBalance(), 80000);
      expect((await repo.totals(june, juneEnd)).expense, 0);

      await repo.deleteGoalMove(out);
      expect((await repo.goals()).single.saved, 30000);

      // Editing the goal must not count the moved money twice.
      await repo.upsertGoal((await repo.goals()).single);
      expect((await repo.goals()).single.saved, 30000);

      await repo.deleteGoal('car');
      expect(await repo.currentBalance(), 100000);
    });

    test('a goal keeps its money when the account or history goes', () async {
      await seedGoal('car');
      Future<void> put(String account) => repo.addGoalMove(
        goalId: 'car',
        accountId: account,
        amount: 30000,
        date: DateTime(2026, 6, 5),
      );
      await repo.upsertAccount(
        const Account(
          id: 'bank',
          name: 'Bank',
          iconName: 'bank',
          colorValue: 0xFF000000,
          openingBalance: 50000,
        ),
      );
      await put('bank');
      await put('acc');
      await repo.deleteAccount('bank');
      expect((await repo.goals()).single.saved, 60000);

      await repo.clearTransactions();
      expect((await repo.goals()).single.saved, 60000);
    });

    test('the balance after a transaction leaves out money in goals', () async {
      await seedGoal('car');
      await repo.addGoalMove(
        goalId: 'car',
        accountId: 'acc',
        amount: 30000,
        date: DateTime(2026, 6, 5),
      );
      await add(1000, TxType.expense, 'food', DateTime(2026, 6, 4));
      await add(1000, TxType.expense, 'food', DateTime(2026, 6, 6));
      final views = await repo.hydrate(await repo.transactions());
      expect(views.map((v) => v.runningBalance), [68000, 99000]);
    });

    test('says what to save each month', () {
      Goal goal({DateTime? by, int saved = 0}) => Goal(
        id: 'g',
        name: 'Car',
        iconName: 'car',
        colorValue: 0,
        target: 100000,
        opening: saved,
        createdAt: may,
        deadline: by,
      );
      final today = DateTime(2026, 6, 20);
      expect(goal(by: DateTime(2026, 10)).monthlyNeeded(today), 25000);
      expect(goal(by: DateTime(2026, 6, 30)).monthlyNeeded(today), 100000);
      expect(goal().monthlyNeeded(today), isNull);
      expect(goal(by: may).monthlyNeeded(today), isNull);
      expect(
        goal(by: DateTime(2026, 10), saved: 100000).monthlyNeeded(today),
        isNull,
      );
    });
  });

  group('bills', () {
    Future<Bill> seedBill({int every = 1}) async {
      final bill = Bill(
        id: 'rent',
        name: 'Rent',
        amount: 50000,
        categoryId: 'food',
        accountId: 'acc',
        nextDue: DateTime(2026, 1, 31),
        dueDay: 31,
        everyMonths: every,
      );
      await repo.upsertBill(bill);
      return bill;
    }

    Future<DateTime> due() async => (await repo.bills()).single.nextDue;
    Future<String> pay() async => repo.payBill(
      (await repo.bills()).single,
      amount: 48000,
      accountId: 'acc',
      date: DateTime(2026, 6, 2),
    );

    test('paying records spending and moves the due date on', () async {
      await seedBill();
      await pay();
      expect(await due(), DateTime(2026, 2, 28));
      await pay();
      // Back to the 31st after the short month.
      expect(await due(), DateTime(2026, 3, 31));
      expect((await repo.totals(june, juneEnd)).expense, 96000);
      expect((await repo.transactions()).first.note, 'Rent');
    });

    test('longer repeats cross the year', () async {
      final bill = await seedBill(every: 12);
      expect(bill.dueAfter(bill.nextDue), DateTime(2027, 1, 31));
    });

    test('deleting a payment makes the bill due again, and back', () async {
      await seedBill();
      await pay();
      final txn = (await repo.transactions()).single;
      await repo.deleteTransaction(txn.id);
      expect(await due(), DateTime(2026, 1, 31));
      await repo.restoreTransaction(txn);
      expect(await due(), DateTime(2026, 2, 28));
    });

    test('deleting an older payment leaves the due date alone', () async {
      await seedBill();
      final first = await pay();
      await pay();
      await repo.deleteTransaction(first);
      expect(await due(), DateTime(2026, 3, 31));
    });

    test('editing a payment keeps it tied to its bill', () async {
      await seedBill();
      final id = await pay();
      final txn = (await repo.transactionById(id))!;
      await repo.updateTransaction(txn.copyWith(amount: 47000));
      await repo.deleteTransaction(id);
      expect(await due(), DateTime(2026, 1, 31));
    });

    test('deleting a bill keeps its payments', () async {
      await seedBill();
      await pay();
      await repo.deleteBill('rent');
      expect((await repo.transactions()).single.billId, isNull);
    });

    test('a category a bill uses cannot be deleted', () async {
      await seedBill();
      expect(await repo.deleteCategory('food'), isFalse);
    });
  });

  group('editing in place', () {
    test('renaming an account keeps its transactions', () async {
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 3));
      final account = (await repo.accounts()).single;

      await repo.upsertAccount(account.copyWith(name: 'Wallet'));

      expect((await repo.accounts()).single.name, 'Wallet');
      expect(await repo.transactions(accountId: 'acc'), hasLength(1));
    });

    test('a category in use can be renamed', () async {
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 3));
      final food = (await repo.categories()).firstWhere((c) => c.id == 'food');

      await repo.upsertCategory(food.copyWith(name: 'Eating out'));

      final after = (await repo.categories()).firstWhere((c) => c.id == 'food');
      expect(after.name, 'Eating out');
      expect(await repo.transactions(categoryId: 'food'), hasLength(1));
    });
  });

  group('transfers', () {
    setUp(
      () => repo.upsertAccount(
        const Account(
          id: 'bank',
          name: 'Bank',
          iconName: 'bank',
          colorValue: 0xFF000000,
          openingBalance: 500000,
        ),
      ),
    );

    test('move money between accounts without changing the total', () async {
      await add(20000, TxType.expense, 'food', DateTime(2026, 6, 3));
      await add(70000, TxType.income, 'pay', DateTime(2026, 6, 3));
      final before = await repo.currentBalance();

      final id = await repo.addTransfer(
        amount: 30000,
        fromAccountId: 'bank',
        toAccountId: 'acc',
        date: DateTime(2026, 6, 4),
      );

      expect(await repo.accountBalances(), {'acc': 180000, 'bank': 470000});
      expect(await repo.currentBalance(), before);
      expect((await repo.totals(june, juneEnd)).expense, 20000);

      await repo.deleteTransfer(id);
      expect(await repo.accountBalances(), {'acc': 150000, 'bank': 500000});
    });

    test('deleting one account leaves the other’s balance alone', () async {
      await repo.addTransfer(
        amount: 30000,
        fromAccountId: 'bank',
        toAccountId: 'acc',
        date: DateTime(2026, 6, 4),
      );
      await repo.addTransfer(
        amount: 5000,
        fromAccountId: 'acc',
        toAccountId: 'bank',
        date: DateTime(2026, 6, 5),
      );

      await repo.deleteAccount('bank');

      expect(await repo.accountBalances(), {'acc': 125000});
      expect(await repo.transfers(from: june, to: juneEnd), isEmpty);
      expect(await repo.currentBalance(), 125000);
    });

    test('are cleared along with transactions', () async {
      await repo.addTransfer(
        amount: 30000,
        fromAccountId: 'bank',
        toAccountId: 'acc',
        date: DateTime(2026, 6, 4),
      );
      await repo.clearTransactions();
      expect(await repo.accountBalances(), {'acc': 100000, 'bank': 500000});
    });
  });
}
