import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/app_date.dart';
import '../data/db/app_database.dart';
import '../data/models/entry.dart';
import '../data/models/models.dart';
import '../data/models/month_outlook.dart';
import '../data/prefs/security_store.dart';
import '../data/prefs/settings_store.dart';
import '../data/repository/finance_repository.dart';

// ---------------------------------------------------------------- injection
// These three are overridden in main() once the async setup has finished.

final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('databaseProvider must be overridden in main()');
});

final settingsStoreProvider = Provider<SettingsStore>((ref) {
  throw UnimplementedError(
    'settingsStoreProvider must be overridden in main()',
  );
});

final securityStoreProvider = Provider<SecurityStore>((ref) => SecurityStore());

final repositoryProvider = Provider<FinanceRepository>(
  (ref) => FinanceRepository(ref.watch(databaseProvider)),
);

// ----------------------------------------------------------------- refresh
// sqflite has no change stream, so writes bump a revision counter and every
// derived read watches it. One place to invalidate, no stale screens.

class Revision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final revisionProvider = NotifierProvider<Revision, int>(Revision.new);

/// The repository, plus a guarantee that the UI refreshes after a write.
class FinanceActions {
  FinanceActions(this._ref);

  final Ref _ref;
  FinanceRepository get repo => _ref.read(repositoryProvider);

  Future<T> _write<T>(Future<T> Function(FinanceRepository r) op) async {
    final result = await op(repo);
    _ref.read(revisionProvider.notifier).bump();
    return result;
  }

  Future<String> addTransaction({
    required int amount,
    required TxType type,
    required String categoryId,
    required String accountId,
    required DateTime date,
    String note = '',
    List<String> tags = const [],
  }) => _write(
    (r) => r.addTransaction(
      amount: amount,
      type: type,
      categoryId: categoryId,
      accountId: accountId,
      date: date,
      note: note,
      tags: tags,
    ),
  );

  Future<void> updateTransaction(Txn t) =>
      _write((r) => r.updateTransaction(t));
  Future<void> deleteTransaction(String id) =>
      _write((r) => r.deleteTransaction(id));
  Future<void> restoreTransaction(Txn t) =>
      _write((r) => r.restoreTransaction(t));

  Future<void> upsertBill(Bill b) => _write((r) => r.upsertBill(b));
  Future<void> deleteBill(String id) => _write((r) => r.deleteBill(id));
  Future<String> payBill(
    Bill bill, {
    required int amount,
    required String accountId,
    required DateTime date,
  }) => _write(
    (r) => r.payBill(bill, amount: amount, accountId: accountId, date: date),
  );

  Future<String> addTransfer({
    required int amount,
    required String fromAccountId,
    required String toAccountId,
    required DateTime date,
    String note = '',
  }) => _write(
    (r) => r.addTransfer(
      amount: amount,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      date: date,
      note: note,
    ),
  );

  Future<void> restoreTransfer(Transfer t) =>
      _write((r) => r.restoreTransfer(t));
  Future<void> deleteTransfer(String id) => _write((r) => r.deleteTransfer(id));

  Future<void> upsertCategory(Category c) => _write((r) => r.upsertCategory(c));
  Future<bool> deleteCategory(String id) => _write((r) => r.deleteCategory(id));

  Future<void> upsertAccount(Account a) => _write((r) => r.upsertAccount(a));
  Future<void> deleteAccount(String id) => _write((r) => r.deleteAccount(id));

  Future<void> upsertBudget(Budget b) => _write((r) => r.upsertBudget(b));
  Future<void> deleteBudget(String id) => _write((r) => r.deleteBudget(id));

  Future<void> upsertGoal(Goal g) => _write((r) => r.upsertGoal(g));
  Future<void> deleteGoal(String id) => _write((r) => r.deleteGoal(id));
  Future<void> setPinnedGoal(String id, {required bool pinned}) =>
      _write((r) => r.setPinnedGoal(id, pinned: pinned));
  Future<String> addGoalMove({
    required String goalId,
    required String accountId,
    required int amount,
    required DateTime date,
  }) => _write(
    (r) => r.addGoalMove(
      goalId: goalId,
      accountId: accountId,
      amount: amount,
      date: date,
    ),
  );
  Future<void> restoreGoalMove(GoalMove m) =>
      _write((r) => r.restoreGoalMove(m));
  Future<void> deleteGoalMove(String id) => _write((r) => r.deleteGoalMove(id));

  Future<void> upsertPerson(Person p) => _write((r) => r.upsertPerson(p));
  Future<void> deletePerson(String id) => _write((r) => r.deletePerson(id));
  Future<String> addLoan({
    required Person person,
    required int amount,
    required DateTime date,
    String? accountId,
    String note = '',
  }) => _write(
    (r) => r.addLoan(
      person: person,
      amount: amount,
      date: date,
      accountId: accountId,
      note: note,
    ),
  );
  Future<void> restoreLoan(Loan l) => _write((r) => r.restoreLoan(l));
  Future<void> deleteLoan(String id) => _write((r) => r.deleteLoan(id));

  Future<void> replaceAll(TableRows rows) => _write((r) => r.replaceAll(rows));
  Future<void> loadSample() => _write((r) => r.loadSample());
  Future<void> startOver() => _write((r) => r.startOver());
  Future<void> setUp({
    required int cash,
    required int? bank,
    required int monthlyBudget,
  }) => _write(
    (r) => r.setUp(cash: cash, bank: bank, monthlyBudget: monthlyBudget),
  );
  Future<void> clearTransactions() => _write((r) => r.clearTransactions());
}

final actionsProvider = Provider<FinanceActions>(FinanceActions.new);

// ------------------------------------------------------------ period / month

/// The month Spending is showing. Home and Plan are always about this one.
class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() => AppDate.startOfMonth(ref.read(todayProvider));

  void set(DateTime month) => state = AppDate.startOfMonth(month);
  void next() => state = AppDate.addMonths(state, 1);
  void previous() => state = AppDate.addMonths(state, -1);

  bool get isCurrentMonth {
    final now = DateTime.now();
    return state.year == now.year && state.month == now.month;
  }
}

final selectedMonthProvider = NotifierProvider<SelectedMonth, DateTime>(
  SelectedMonth.new,
);

({DateTime from, DateTime to}) _monthRange(DateTime month) =>
    (from: AppDate.startOfMonth(month), to: AppDate.endOfMonth(month));

// -------------------------------------------------------------------- today

/// The current day. Re-read whenever the app comes back to the foreground, so
/// a phone that slept past midnight does not keep showing yesterday's budget.
class Today extends Notifier<DateTime> {
  @override
  DateTime build() {
    final listener = AppLifecycleListener(onResume: refresh);
    ref.onDispose(listener.dispose);
    return AppDate.startOfDay(DateTime.now());
  }

  void refresh() {
    final now = AppDate.startOfDay(DateTime.now());
    if (now != state) state = now;
  }
}

final todayProvider = NotifierProvider<Today, DateTime>(Today.new);

/// The day the dial on Home points at. Always inside the current month, and
/// back on today whenever the date changes.
class HomeDay extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(todayProvider);

  /// Ignores days outside the current month, which the dial cannot show.
  void select(DateTime day) {
    final today = ref.read(todayProvider);
    if (day.year == today.year && day.month == today.month) {
      state = AppDate.startOfDay(day);
    }
  }
}

final homeDayProvider = NotifierProvider<HomeDay, DateTime>(HomeDay.new);

// -------------------------------------------------------------- derived data

/// Everything Home shows, for the current month whatever month the other
/// screens are looking at.
@immutable
class HomeData {
  const HomeData({
    required this.outlook,
    required this.dialByDay,
    required this.entries,
    required this.bills,
    required this.accounts,
    required this.balances,
  });

  final MonthOutlook outlook;

  /// Spending per day with rent left out: one rent payment would flatten
  /// every other tick on the dial to nothing. Days ahead carry the bills
  /// that fall on them.
  final List<int> dialByDay;
  final List<Entry> entries;

  /// Every bill, soonest first, whichever month it next falls in.
  final List<Bill> bills;
  final List<Account> accounts;
  final Map<String, int> balances;
}

final homeProvider = FutureProvider<HomeData>((ref) async {
  ref.watch(revisionProvider);
  final repo = ref.watch(repositoryProvider);
  final today = ref.watch(todayProvider);
  final range = _monthRange(today);

  final entries = await repo.entries(from: range.from, to: range.to);
  final bills = await repo.bills();
  final rent = {
    for (final c in await repo.categories())
      if (c.iconName == 'rent') c.id,
  };
  final budgets = await repo.budgetStatuses(today);
  final overall = budgets.where((b) => b.budget.categoryId == null).firstOrNull;

  final days = range.to.day;
  final spent = List.filled(days, 0);
  final dial = List.filled(days, 0);
  var billsPaidToday = 0;
  for (final v in entries.whereType<TxnEntry>().map((e) => e.view)) {
    if (!v.txn.type.isExpense) continue;
    final i = v.txn.date.day - 1;
    spent[i] += v.txn.amount;
    if (!rent.contains(v.category.id)) dial[i] += v.txn.amount;
    if (v.txn.billId != null && AppDate.sameDay(v.txn.date, today)) {
      billsPaidToday += v.txn.amount;
    }
  }
  var billsDue = 0;
  for (final b in bills) {
    if (b.nextDue.isAfter(range.to)) continue;
    billsDue += b.amount;
    if (b.nextDue.isAfter(today) && !rent.contains(b.categoryId)) {
      dial[b.nextDue.day - 1] += b.amount;
    }
  }

  return HomeData(
    outlook: MonthOutlook(
      today: today,
      spentByDay: spent,
      billsDue: billsDue,
      billsPaidToday: billsPaidToday,
      budget: overall?.budget.limit,
    ),
    dialByDay: dial,
    entries: entries,
    bills: bills,
    accounts: await repo.accounts(),
    balances: await repo.accountBalances(),
  );
});

final accountsProvider = FutureProvider<List<Account>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).accounts();
});

final allCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).categories();
});

final categoriesProvider = FutureProvider.family<List<Category>, TxType>((
  ref,
  type,
) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).categories(type: type);
});

/// Activity in the selected month, newest first.
final monthEntriesProvider = FutureProvider<List<Entry>>((ref) {
  ref.watch(revisionProvider);
  final range = _monthRange(ref.watch(selectedMonthProvider));
  return ref.watch(repositoryProvider).entries(from: range.from, to: range.to);
});

/// Activity from every month, for search. Only read once someone searches.
final allEntriesProvider = FutureProvider.autoDispose<List<Entry>>((ref) {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).entries();
});

final breakdownProvider = FutureProvider.family<List<CategoryTotal>, TxType>((
  ref,
  type,
) async {
  ref.watch(revisionProvider);
  final month = ref.watch(selectedMonthProvider);
  final range = _monthRange(month);
  final previous = _monthRange(AppDate.addMonths(month, -1));
  return ref
      .watch(repositoryProvider)
      .breakdown(
        from: range.from,
        to: range.to,
        type: type,
        previousFrom: previous.from,
        previousTo: previous.to,
      );
});

/// Totals per day for the selected month, and for the whole month before it.
typedef MonthPair = ({List<int> current, List<int> previous});

final monthPairProvider = FutureProvider.family<MonthPair, TxType>((
  ref,
  type,
) async {
  ref.watch(revisionProvider);
  final repo = ref.watch(repositoryProvider);
  final month = ref.watch(selectedMonthProvider);

  Future<List<int>> days(DateTime m) async {
    final range = _monthRange(m);
    final series = await repo.dailySeries(
      from: range.from,
      to: range.to,
      type: type,
    );
    return [for (final d in series) d.total];
  }

  return (
    current: await days(month),
    previous: await days(AppDate.addMonths(month, -1)),
  );
});

/// Budgets against this month's spending, whatever month Spending is showing.
final budgetStatusesProvider = FutureProvider<List<BudgetStatus>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).budgetStatuses(ref.watch(todayProvider));
});

/// Budgets that have tripped their alert threshold, worst first.
final budgetAlertsProvider = FutureProvider<List<BudgetStatus>>((ref) async {
  final all = await ref.watch(budgetStatusesProvider.future);
  final alerts = all.where((s) => s.needsAttention).toList()
    ..sort((a, b) => b.rawProgress.compareTo(a.rawProgress));
  return alerts;
});

final goalsProvider = FutureProvider<List<Goal>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).goals();
});

final peopleProvider = FutureProvider<List<PersonLedger>>((ref) async {
  ref.watch(revisionProvider);
  return ref.watch(repositoryProvider).people();
});

// ---------------------------------------------------------------- settings

@immutable
class SettingsState {
  const SettingsState({
    required this.userName,
    required this.hideAmounts,
    required this.budgetAlerts,
    required this.themeMode,
    this.onboarded = true,
    this.billReminders,
    this.lastBackup,
  });

  final String userName;
  final bool hideAmounts;
  final bool budgetAlerts;
  final ThemeMode themeMode;

  /// Whether the welcome is behind them.
  final bool onboarded;

  /// Null until the user has said either way.
  final bool? billReminders;

  /// Null until the first backup.
  final DateTime? lastBackup;

  SettingsState copyWith({
    String? userName,
    bool? hideAmounts,
    bool? budgetAlerts,
    ThemeMode? themeMode,
    bool? onboarded,
    bool? billReminders,
    DateTime? lastBackup,
  }) => SettingsState(
    userName: userName ?? this.userName,
    hideAmounts: hideAmounts ?? this.hideAmounts,
    budgetAlerts: budgetAlerts ?? this.budgetAlerts,
    themeMode: themeMode ?? this.themeMode,
    onboarded: onboarded ?? this.onboarded,
    billReminders: billReminders ?? this.billReminders,
    lastBackup: lastBackup ?? this.lastBackup,
  );
}

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final s = ref.watch(settingsStoreProvider);
    return SettingsState(
      userName: s.userName,
      hideAmounts: s.hideAmounts,
      budgetAlerts: s.budgetAlerts,
      themeMode: s.themeMode,
      onboarded: s.onboarded,
      billReminders: s.billReminders,
      lastBackup: s.lastBackup,
    );
  }

  Future<void> setUserName(String v) async {
    await ref.read(settingsStoreProvider).setUserName(v);
    state = state.copyWith(userName: v);
  }

  Future<void> setHideAmounts(bool v) async {
    await ref.read(settingsStoreProvider).setHideAmounts(v);
    state = state.copyWith(hideAmounts: v);
  }

  Future<void> setBudgetAlerts(bool v) async {
    await ref.read(settingsStoreProvider).setBudgetAlerts(v);
    state = state.copyWith(budgetAlerts: v);
  }

  Future<void> setOnboarded(bool v) async {
    await ref.read(settingsStoreProvider).setOnboarded(v);
    state = state.copyWith(onboarded: v);
  }

  Future<void> setBillReminders(bool v) async {
    await ref.read(settingsStoreProvider).setBillReminders(v);
    state = state.copyWith(billReminders: v);
  }

  Future<void> setLastBackup(DateTime v) async {
    await ref.read(settingsStoreProvider).setLastBackup(v);
    state = state.copyWith(lastBackup: v);
  }

  Future<void> setThemeMode(ThemeMode v) async {
    await ref.read(settingsStoreProvider).setThemeMode(v);
    state = state.copyWith(themeMode: v);
  }
}

final settingsProvider = NotifierProvider<SettingsController, SettingsState>(
  SettingsController.new,
);

// ---------------------------------------------------------------- security

@immutable
class SecurityState {
  const SecurityState({
    required this.hasPin,
    required this.lockEnabled,
    required this.biometricEnabled,
    required this.biometricAvailable,
  });

  final bool hasPin;
  final bool lockEnabled;
  final bool biometricEnabled;
  final bool biometricAvailable;

  static const unknown = SecurityState(
    hasPin: false,
    lockEnabled: false,
    biometricEnabled: false,
    biometricAvailable: false,
  );
}
