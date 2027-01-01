import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/core/theme/app_theme.dart';
import 'package:kharcha/data/models/entry.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/models/month_outlook.dart';
import 'package:kharcha/data/prefs/settings_store.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:kharcha/features/home/home_screen.dart';
import 'package:kharcha/features/shell/bottom_nav.dart';
import 'package:kharcha/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fonts.dart';

/// These exercise Home and what opens from it, so the data providers are
/// stubbed rather than driven off sqflite: the widget binding's fake clock
/// cannot advance the database's real async I/O. Database behaviour is covered
/// in repository_test.dart.
class _FixedToday extends Today {
  @override
  DateTime build() => DateTime(2026, 1, 19);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const cash = Account(
    id: 'cash',
    name: 'Cash',
    iconName: 'cash',
    colorValue: 0xFF8B5CF6,
    openingBalance: 0,
  );
  const bank = Account(
    id: 'bank',
    name: 'Meezan Bank',
    iconName: 'bank',
    colorValue: 0xFF4A9BF0,
    openingBalance: 0,
  );
  const cafes = Category(
    id: 'cafe',
    name: 'Cafes',
    iconName: 'cafe',
    colorValue: 0xFF4CBF7F,
    type: TxType.expense,
  );

  TxnView txn(String id, int day, int amount, String note) => TxnView(
    txn: Txn(
      id: id,
      amount: amount,
      type: TxType.expense,
      categoryId: cafes.id,
      accountId: cash.id,
      date: DateTime(2026, 1, day, 13),
      note: note,
    ),
    category: cafes,
    account: cash,
    runningBalance: 0,
  );

  late SettingsStore settings;

  setUpAll(loadAppFonts);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await SettingsStore.create();
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    int? budget = 10000000,
    Size size = const Size(411, 914),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    List<BudgetStatus> alerts = const [],
    List<Bill> bills = const [],
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final spent = List.filled(31, 0);
    spent[2] = 6000000;
    spent[17] = 565000;
    spent[18] = 245000;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          todayProvider.overrideWith(_FixedToday.new),
          budgetAlertsProvider.overrideWith((ref) => alerts),
          accountsProvider.overrideWith((ref) => const [cash, bank]),
          categoriesProvider.overrideWith((ref, type) => const [cafes]),
          homeProvider.overrideWith(
            (ref) => HomeData(
              outlook: MonthOutlook(
                today: DateTime(2026, 1, 19),
                spentByDay: spent,
                budget: budget,
              ),
              dialByDay: spent,
              entries: [
                TxnEntry(txn('t1', 19, 245000, 'Lunch')),
                TxnEntry(txn('t2', 18, 565000, 'Fuel')),
                TransferEntry(
                  Transfer(
                    id: 'm1',
                    amount: 2000000,
                    fromAccountId: 'bank',
                    toAccountId: 'cash',
                    date: DateTime(2026, 1, 18, 9),
                  ),
                  from: bank,
                  to: cash,
                ),
              ],
              bills: bills,
              accounts: const [cash, bank],
              balances: const {'cash': 1252000, 'bank': 38860000},
            ),
          ),
        ],
        child: MaterialApp(
          theme: brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            extendBody: true,
            body: const HomeScreen(),
            bottomNavigationBar: KharchaBottomNav(
              index: 0,
              onSelect: (_) {},
              onAdd: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  testWidgets('leads with what is safe to spend today', (t) async {
    await pumpHome(t);
    expect(find.text('Safe to spend'), findsOneWidget);
    // (1,00,000 - 68,100 + 2,450) / 13 - 2,450, rounded down.
    expect(rich('192'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Fuel'), findsNothing);
    expect(rich('3,88,600'), findsOneWidget);
  });

  testWidgets('the arrows step through days, moves included', (t) async {
    await pumpHome(t);
    await t.tap(find.byTooltip('Previous day'));
    await t.pumpAndSettle();

    expect(find.text('You spent'), findsOneWidget);
    expect(find.text('once'), findsOneWidget);
    expect(find.text('Fuel'), findsOneWidget);
    expect(find.text('Moved money'), findsOneWidget);
    expect(find.text('Meezan Bank to Cash'), findsOneWidget);
  });

  testWidgets('a bill shows today while it is late, and on its day', (t) async {
    Bill bill(String name, int day) => Bill(
      id: name,
      name: name,
      amount: 450000,
      categoryId: cafes.id,
      nextDue: DateTime(2026, 1, day),
      dueDay: day,
    );
    await pumpHome(t, bills: [bill('Internet', 17), bill('Phone', 20)]);
    expect(find.text('Internet'), findsOneWidget);
    expect(find.text('2 days late'), findsOneWidget);
    expect(find.text('Phone'), findsNothing);

    await t.tap(find.byTooltip('Next day'));
    await t.pumpAndSettle();
    expect(find.text('Planned'), findsOneWidget);
    expect(find.text('Due tomorrow'), findsOneWidget);
  });

  testWidgets('without a budget it offers to set one', (t) async {
    await pumpHome(t, budget: null);
    expect(find.text('Safe to spend'), findsNothing);
    expect(find.text('Set a monthly budget'), findsOneWidget);
  });

  testWidgets('hiding amounts masks every figure', (t) async {
    await settings.setHideAmounts(true);
    await pumpHome(t);
    expect(rich('3,88,600'), findsNothing);
    expect(rich('2,450'), findsNothing);
    expect(rich('••••'), findsWidgets);
  });

  testWidgets('affordability gives a plain answer', (t) async {
    await pumpHome(t);
    await t.tap(find.text('Can I afford it?'));
    await t.pumpAndSettle();
    expect(find.text('Type a price'), findsOneWidget);

    await t.enterText(find.byType(TextField), '5000');
    await t.pumpAndSettle();
    expect(find.text('5,000'), findsWidgets);
    expect(find.text('Yes, if you slow down a little'), findsOneWidget);

    await t.enterText(find.byType(TextField), '900000');
    await t.pumpAndSettle();
    expect(find.text('Not this month'), findsOneWidget);
  });

  testWidgets('the add sheet says what the amount would leave', (t) async {
    await pumpHome(t);
    await t.tap(find.text('Spent'));
    await t.pumpAndSettle();
    expect(find.text('Enter an amount'), findsOneWidget);

    await t.tap(find.text('7'));
    await t.tap(find.text('0'));
    await t.pumpAndSettle();
    expect(find.text('Save Rs\u00A070'), findsOneWidget);
    // The entry is dated by the real clock, so it only counts as today's
    // when the two agree; either way the sheet says where it goes.
    expect(find.textContaining('Set aside for'), findsOneWidget);
  });

  // Overflow throws in a test, so simply laying these out is the check.
  for (final brightness in Brightness.values) {
    testWidgets('fits a small phone with large text, ${brightness.name}', (
      t,
    ) async {
      const small = Size(320, 568);
      await pumpHome(t, size: small, textScale: 1.2, brightness: brightness);
      await t.tap(find.text('Move'));
      await t.pumpAndSettle();
      expect(find.text('Moving money isn’t spending'), findsOneWidget);
      expect(find.text('Enter an amount'), findsOneWidget);
    });
  }
}
