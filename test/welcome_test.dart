import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/core/theme/app_theme.dart';
import 'package:kharcha/data/backup/backup.dart';
import 'package:kharcha/data/backup/phone_files.dart';
import 'package:kharcha/data/db/app_database.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/prefs/settings_store.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:kharcha/features/welcome/setup_form.dart';
import 'package:kharcha/features/welcome/welcome_screen.dart';
import 'package:kharcha/providers/providers.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_fonts.dart';

class _Repo extends Fake implements FinanceRepository {
  ({int cash, int? bank, int budget})? setUpWith;
  TableRows? restored;

  @override
  Future<void> setUp({
    required int cash,
    required int? bank,
    required int monthlyBudget,
  }) async => setUpWith = (cash: cash, bank: bank, budget: monthlyBudget);

  @override
  Future<TableRows> snapshot() async => {};

  @override
  Future<void> replaceAll(TableRows rows) async => restored = rows;
}

class _Files extends PhoneFiles {
  String? text;

  @override
  Future<String?> open() async => text;
}

void main() {
  sqfliteFfiInit();
  setUpAll(loadAppFonts);

  group('a new phone', () {
    Future<(AppDatabase, FinanceRepository)> open({
      String path = inMemoryDatabasePath,
    }) async {
      final app = await AppDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      addTearDown(app.close);
      return (app, FinanceRepository(app));
    }

    test(
      'starts with categories, an empty cash account and no history',
      () async {
        final (app, repo) = await open();
        expect(app.isNew, isTrue);
        expect(await repo.entries(), isEmpty);
        expect(await repo.bills(), isEmpty);
        expect(await repo.goals(), isEmpty);
        expect(await repo.people(), isEmpty);
        expect(await repo.categories(type: TxType.expense), isNotEmpty);
        expect(await repo.categories(type: TxType.income), isNotEmpty);
        expect((await repo.accounts()).single.name, 'Cash');
        expect(await repo.currentBalance(), 0);
      },
    );

    test('is only new once', () async {
      final dir = await Directory.systemTemp.createTemp('kharcha_new');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'kharcha.db');
      final first = await AppDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      expect(first.isNew, isTrue);
      await first.close();
      expect((await open(path: path)).$1.isNew, isFalse);
    });

    test('takes what was entered, and twice is the same as once', () async {
      final (_, repo) = await open();
      for (var i = 0; i < 2; i++) {
        await repo.setUp(cash: 500000, bank: 12000000, monthlyBudget: 6000000);
      }
      expect(await repo.accountBalances(), {
        'acc_cash': 500000,
        'acc_bank': 12000000,
      });
      final budget = (await repo.budgetStatuses(DateTime.now())).single.budget;
      expect((budget.categoryId, budget.limit), (null, 6000000));
    });

    test('skipping it all adds no bank and no budget', () async {
      final (_, repo) = await open();
      await repo.setUp(cash: 0, bank: null, monthlyBudget: 0);
      expect(await repo.accounts(), hasLength(1));
      expect(await repo.budgetStatuses(DateTime.now()), isEmpty);
    });

    test('is what starting fresh goes back to', () async {
      final (_, repo) = await open();
      final clean = await repo.snapshot();
      await repo.loadSample();
      expect(await repo.entries(), isNotEmpty);
      await repo.startOver();
      expect(await repo.snapshot(), clean);
    });
  });

  test('someone from before the welcome never sees it', () async {
    SharedPreferences.setMockInitialValues({'hide_amounts': true});
    expect((await SettingsStore.create()).onboarded, isTrue);
  });

  group('screens', () {
    late _Repo repo;
    late _Files files;
    late SettingsStore store;

    Future<void> pump(
      WidgetTester t, {
      Size size = const Size(320, 568),
      bool dark = false,
    }) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({
        'onboarded': false,
        'user_name': '',
      });
      store = await SettingsStore.create();
      repo = _Repo();
      files = _Files();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(store),
            repositoryProvider.overrideWithValue(repo),
            phoneFilesProvider.overrideWithValue(files),
          ],
          child: MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.2)),
              child: child!,
            ),
            home: const WelcomeScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    for (final size in const [
      Size(320, 568),
      Size(411, 914),
      Size(800, 1200),
    ]) {
      testWidgets('fit ${size.width.round()} wide', (t) async {
        await pump(t, size: size, dark: size.width == 320);
        expect(find.text('I have a backup').hitTestable(), findsOneWidget);
        await t.tap(find.text('Get started'));
        await t.pumpAndSettle();
        expect(find.text('Start using Kharcha').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('the form saves what was typed', (t) async {
      await pump(t, size: const Size(411, 914));
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
      final fields = find.byType(TextField);
      await t.enterText(fields.at(0), ' Ayesha ');
      await t.enterText(fields.at(1), '5,000');
      await t.enterText(fields.at(3), '60000');
      await t.tap(find.text('Start using Kharcha'));
      await t.pumpAndSettle();
      expect(repo.setUpWith, (cash: 500000, bank: null, budget: 6000000));
      expect(store.userName, 'Ayesha');
      expect(store.onboarded, isTrue);
    });

    testWidgets('back from the form returns to the cover', (t) async {
      await pump(t);
      await t.tap(find.text('Get started'));
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(SetupForm), findsNothing);
      expect(find.text('Get started'), findsOneWidget);
      expect(store.onboarded, isFalse);
    });

    testWidgets('a backup goes straight in, a wrong file does not', (t) async {
      await pump(t);
      files.text = 'holiday photo';
      await t.tap(find.text('I have a backup'));
      await t.pumpAndSettle();
      expect(find.textContaining('isn’t a Kharcha backup'), findsOneWidget);
      expect(store.onboarded, isFalse);

      files.text = Backup(
        created: DateTime(2026),
        userName: 'Ayesha',
        rows: {'txns': []},
      ).encode();
      await t.tap(find.text('I have a backup'));
      await t.pumpAndSettle();
      expect(repo.restored, {'txns': <Object>[]});
      expect(store.userName, 'Ayesha');
      expect(store.onboarded, isTrue);
      await t.pump(const Duration(seconds: 7));
    });
  });
}
