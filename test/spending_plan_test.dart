import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/core/theme/app_theme.dart';
import 'package:kharcha/data/models/entry.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/models/month_outlook.dart';
import 'package:kharcha/data/prefs/settings_store.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:kharcha/features/plan/plan_screen.dart';
import 'package:kharcha/features/plan/widgets/budget_row.dart';
import 'package:kharcha/features/spending/spending_screen.dart';
import 'package:kharcha/providers/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fonts.dart';

/// Spending and Plan over stubbed providers, for the reason given in
/// home_screen_test.dart.
final _today = DateTime(2026, 1, 19);

class _FixedToday extends Today {
  @override
  DateTime build() => _today;
}

const _bank = Account(
  id: 'bank',
  name: 'Meezan Bank',
  iconName: 'bank',
  colorValue: 0xFF4A9BF0,
  openingBalance: 0,
);

Category _category(String id, String name) => Category(
  id: id,
  name: name,
  iconName: id,
  colorValue: 0xFF4CBF7F,
  type: TxType.expense,
);

final _cafe = _category('cafe', 'Cafes');
final _fuel = _category('fuel', 'Fuel');

Entry _spent(Category category, DateTime date, int amount, String note) =>
    TxnEntry(
      TxnView(
        txn: Txn(
          id: '$note$date',
          amount: amount,
          type: TxType.expense,
          categoryId: category.id,
          accountId: _bank.id,
          date: date,
          note: note,
        ),
        category: category,
        account: _bank,
        runningBalance: 0,
      ),
    );

final _goal = Goal(
  id: 'car',
  name: 'A car for the family',
  iconName: 'car',
  colorValue: 0xFF000000,
  target: 75000000,
  opening: 41250000,
  createdAt: DateTime(2025, 8),
  deadline: DateTime(2026, 7),
);

BudgetStatus _budget(String id, int limit, int spent, {String? category}) =>
    BudgetStatus(
      spent: spent,
      budget: Budget(
        id: id,
        name: id,
        iconName: 'groceries',
        colorValue: 0xFF000000,
        limit: limit,
        categoryId: category,
        alertsEnabled: true,
        alertThreshold: 0.8,
        sortOrder: 0,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SettingsStore settings;

  setUpAll(loadAppFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await SettingsStore.create();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(411, 914),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool empty = false,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final january = [
      _spent(_cafe, DateTime(2026, 1, 18), 300000, 'Chai'),
      _spent(_fuel, DateTime(2026, 1, 10), 700000, 'Shell'),
    ];
    final december = _spent(_cafe, DateTime(2025, 12, 4), 90000, 'Old chai');
    List<int> days(Map<int, int> spent) => [
      for (var d = 1; d <= 31; d++) spent[d] ?? 0,
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          todayProvider.overrideWith(_FixedToday.new),
          accountsProvider.overrideWith((ref) => const [_bank]),
          categoriesProvider.overrideWith((ref, type) => [_cafe, _fuel]),
          goalsProvider.overrideWith((ref) => empty ? [] : [_goal]),
          budgetStatusesProvider.overrideWith(
            (ref) => empty
                ? []
                : [
                    _budget('Groceries', 4500000, 4000000, category: 'x'),
                    _budget('Everything', 22000000, 1000000),
                  ],
          ),
          monthEntriesProvider.overrideWith((ref) => empty ? [] : january),
          allEntriesProvider.overrideWith((ref) => [...january, december]),
          breakdownProvider.overrideWith(
            (ref, type) => empty || type.isIncome
                ? const []
                : [
                    CategoryTotal(
                      category: _fuel,
                      total: 700000,
                      count: 1,
                      previousTotal: 1200000,
                    ),
                    CategoryTotal(
                      category: _cafe,
                      total: 300000,
                      count: 1,
                      previousTotal: 90000,
                    ),
                  ],
          ),
          monthPairProvider.overrideWith(
            (ref, type) => empty || type.isIncome
                ? (current: days({}), previous: days({}))
                : (
                    current: days({10: 700000, 18: 300000}),
                    // The second falls after the 19th, so it is not compared.
                    previous: days({4: 1290000, 28: 5000000}),
                  ),
          ),
          homeProvider.overrideWith(
            (ref) => HomeData(
              outlook: MonthOutlook(
                today: _today,
                spentByDay: days({10: 700000, 18: 300000}),
                budget: empty ? null : 22000000,
                billsDue: empty ? 0 : 450000,
              ),
              dialByDay: days({}),
              entries: const [],
              bills: [
                if (!empty)
                  Bill(
                    id: 'net',
                    name: 'Internet',
                    amount: 450000,
                    categoryId: 'cafe',
                    nextDue: DateTime(2026, 1, 25),
                    dueDay: 25,
                  ),
              ],
              accounts: const [_bank],
              balances: const {'bank': 38860000},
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
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  testWidgets('compares with the same point last month', (t) async {
    await pump(t, const SpendingScreen());
    expect(find.text('Spent in January'), findsOneWidget);
    expect(rich('10,000'), findsWidgets);
    expect(
      find.text('Rs\u00A02,900 less than this time in December'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a category filters the list, and again clears it', (
    t,
  ) async {
    await pump(t, const SpendingScreen(), size: const Size(411, 1400));
    expect(find.text('Chai'), findsOneWidget);
    expect(find.text('Shell'), findsOneWidget);

    await t.tap(find.text('Fuel').first);
    await t.pumpAndSettle();
    expect(find.text('Chai'), findsNothing);
    expect(find.text('Once. December came to Rs\u00A012,000.'), findsOneWidget);

    await t.tap(find.text('Show all'));
    await t.pumpAndSettle();
    expect(find.text('Chai'), findsOneWidget);
  });

  testWidgets('picking a category brings its list into view', (t) async {
    await pump(t, const SpendingScreen(), size: const Size(320, 568));
    await t.scrollUntilVisible(
      find.text('Cafes'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text('Cafes'));
    await t.pumpAndSettle();
    expect(find.text('Show all').hitTestable(), findsOneWidget);
  });

  testWidgets('search finds things in other months', (t) async {
    await pump(t, const SpendingScreen(), size: const Size(411, 1400));
    await t.enterText(find.byType(TextField), 'chai');
    await t.pumpAndSettle();
    expect(find.text('Chai'), findsOneWidget);
    expect(find.text('Old chai'), findsOneWidget);
    expect(find.text('Shell'), findsNothing);
    expect(find.text('Spent in January'), findsNothing);

    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Spent in January'), findsOneWidget);
    expect(find.text('Old chai'), findsNothing);
  });

  testWidgets('plan leads with what is left after bills', (t) async {
    await pump(t, const PlanScreen(), size: const Size(411, 1400));
    expect(find.text('Left for January'), findsOneWidget);
    // 2,20,000 less 10,000 spent and 4,500 for the internet.
    expect(rich('2,05,500'), findsOneWidget);
    expect(find.text('5,000 left'), findsOneWidget);
    expect(find.text('Almost at your limit'), findsOneWidget);
    expect(find.text('Everything'), findsNothing);
    expect(find.text('In 6 days'), findsOneWidget);
  });

  testWidgets('a goal says what it needs and where it comes from', (t) async {
    await pump(t, const PlanScreen());
    await t.tap(find.text('A car for the family'));
    await t.pumpAndSettle();
    // 3,37,500 over the six months to July.
    expect(find.text('Rs\u00A056,250 a month'), findsOneWidget);
    expect(find.text('Add Rs\u00A05,000'), findsOneWidget);
    expect(
      find.text('Comes out of Meezan Bank, which has Rs\u00A03,88,600'),
      findsOneWidget,
    );

    await t.tap(find.byTooltip('Goal options'));
    await t.pumpAndSettle();
    await t.tap(find.text('Take money out'));
    await t.pumpAndSettle();
    expect(find.text('Take out Rs\u00A05,000'), findsOneWidget);
  });

  testWidgets('a bill opens ready to be paid', (t) async {
    await pump(t, const PlanScreen(), size: const Size(411, 1400));
    await t.tap(find.text('Internet'));
    await t.pumpAndSettle();
    expect(find.text('4,500'), findsWidgets);
    await t.enterText(find.byType(TextField), '');
    await t.tap(find.text('Mark as paid'));
    await t.pumpAndSettle();
    expect(find.text('Enter how much it came to.'), findsOneWidget);
  });

  testWidgets('with nothing set up, both screens say what to do', (t) async {
    await pump(t, const PlanScreen(), empty: true);
    expect(find.text('Set a monthly budget'), findsOneWidget);
    expect(find.text('Add a goal'), findsWidgets);
    await pump(t, const SpendingScreen(), empty: true);
  });

  test('budget pace', () {
    BudgetPace on(int day, int spent) => BudgetPace.of(
      _budget('b', 100, spent, category: 'x'),
      DateTime(2026, 1, day),
    );
    expect(on(1, 20), BudgetPace.onTrack);
    expect(on(5, 40), BudgetPace.fast);
    expect(on(19, 60), BudgetPace.onTrack);
    expect(on(5, 80), BudgetPace.nearLimit);
    expect(on(30, 101), BudgetPace.over);
  });

  // Overflow throws in a test, so simply laying these out is the check.
  for (final brightness in Brightness.values) {
    testWidgets('fits a small phone with large text, ${brightness.name}', (
      t,
    ) async {
      const small = Size(320, 568);
      Future<void> show(Widget screen) =>
          pump(t, screen, size: small, textScale: 1.2, brightness: brightness);
      await show(const SpendingScreen());
      await t.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await t.pumpAndSettle();

      await show(const PlanScreen());
      await t.tap(find.byTooltip('Add a goal'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      await t.tap(find.text('A car for the family'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView), const Offset(0, -900));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Add a bill'));
      await t.pumpAndSettle();
      expect(find.text('New bill'), findsOneWidget);
    });
  }
}
