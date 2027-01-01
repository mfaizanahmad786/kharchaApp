import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/core/theme/app_theme.dart';
import 'package:kharcha/core/widgets/undo_toast.dart';
import 'package:kharcha/data/backup/backup.dart';
import 'package:kharcha/data/backup/csv_export.dart';
import 'package:kharcha/data/backup/phone_files.dart';
import 'package:kharcha/data/db/app_database.dart';
import 'package:kharcha/data/models/entry.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/prefs/settings_store.dart';
import 'package:kharcha/data/reminders/bill_reminders.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:kharcha/features/lock/lock_gate_view.dart';
import 'package:kharcha/features/lock/lock_screen.dart';
import 'package:kharcha/features/settings/settings_screen.dart';
import 'package:kharcha/features/udhaar/person_screen.dart';
import 'package:kharcha/features/udhaar/udhaar_screen.dart';
import 'package:kharcha/providers/providers.dart';
import 'package:kharcha/providers/security_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_reminders.dart';
import 'test_fonts.dart';

final _bilal = Person(
  id: 'bilal',
  name: 'Bilal',
  createdAt: DateTime(2026, 1, 8),
);

Loan _loan(int amount, int day, {String person = 'bilal'}) => Loan(
  id: '$person$amount$day',
  personId: person,
  amount: amount,
  date: DateTime(2026, 1, day),
);

Future<FinanceRepository> _open() async {
  final app = await AppDatabase.open(
    firstRows: FirstRows.sample,
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
  );
  addTearDown(app.close);
  return FinanceRepository(app);
}

class _FakeRepository extends Fake implements FinanceRepository {
  TableRows rows = {'accounts': []};
  bool fail = false;

  @override
  Future<TableRows> snapshot() async => rows;

  @override
  Future<void> replaceAll(TableRows r) async {
    if (fail) throw const FormatException('damaged');
    rows = r;
  }
}

class _FakeFiles extends PhoneFiles {
  String? toOpen;
  String? saved;
  bool refuse = false;

  @override
  Future<String?> open() async => toOpen;

  @override
  Future<bool> save({
    required String name,
    required String mimeType,
    required String text,
  }) async {
    if (refuse) throw PlatformException(code: 'save_failed');
    saved = text;
    return true;
  }
}

class _Locked extends SecurityController {
  @override
  Future<SecurityState> build() async => const SecurityState(
    hasPin: true,
    lockEnabled: true,
    biometricEnabled: false,
    biometricAvailable: false,
  );

  @override
  Future<bool> verifyPin(String pin) async => pin == '1111';
}

void main() {
  sqfliteFfiInit();
  setUpAll(loadAppFonts);

  group('udhaar', () {
    test('a debt begins when the balance leaves zero or changes sides', () {
      PersonLedger of(List<Loan> oldestFirst) =>
          PersonLedger(_bilal, oldestFirst.reversed.toList());

      expect(of([]).since, isNull);
      expect(of([_loan(500, 1), _loan(200, 3)]).since, DateTime(2026, 1, 1));
      expect(of([_loan(500, 1), _loan(-500, 3)]).since, isNull);
      expect(
        of([_loan(500, 1), _loan(-500, 3), _loan(100, 9)]).since,
        DateTime(2026, 1, 9),
      );
      expect(of([_loan(500, 1), _loan(-800, 3)]).since, DateTime(2026, 1, 3));
      expect(of([_loan(500, 1), _loan(-800, 3)]).balance, -300);
    });

    test('lending leaves the account but is not spending', () async {
      final repo = await _open();
      final cash = (await repo.accounts()).first.id;
      final before = (await repo.accountBalances())[cash]!;
      final now = DateTime.now();
      final month = (DateTime(now.year, now.month), DateTime(now.year + 1));
      final spent = (await repo.totals(month.$1, month.$2)).expense;

      final id = await repo.addLoan(
        person: _bilal,
        amount: 50000,
        accountId: cash,
        date: now,
      );
      await repo.addLoan(person: _bilal, amount: 9900, date: now);

      expect((await repo.accountBalances())[cash], before - 50000);
      expect((await repo.totals(month.$1, month.$2)).expense, spent);
      Future<PersonLedger> bilal() async =>
          (await repo.people()).firstWhere((l) => l.person.id == 'bilal');
      expect((await bilal()).balance, 59900);
      // Only the one that moved money is activity.
      expect(
        (await repo.entries()).whereType<LoanEntry>().where(
          (e) => e.person.id == 'bilal',
        ),
        hasLength(1),
      );

      await repo.deleteLoan(id);
      expect((await repo.accountBalances())[cash], before);
      expect((await bilal()).balance, 9900);
    });

    test('deleting a person leaves every account as it was', () async {
      final repo = await _open();
      final before = await repo.accountBalances();
      for (final l in await repo.people()) {
        await repo.deletePerson(l.person.id);
      }
      expect(await repo.people(), isEmpty);
      expect(await repo.accountBalances(), before);
    });

    test('a debt outlives its account and the transactions', () async {
      final repo = await _open();
      Future<List<int>> owed() async => [
        for (final l in await repo.people()) l.balance,
      ];
      final before = await owed();
      await repo.deleteAccount('acc_cash');
      expect(await owed(), before);
      await repo.clearTransactions();
      expect(await owed(), before);
    });

    test('the newest running balance is what the accounts hold', () async {
      final repo = await _open();
      final latest = (await repo.hydrate(await repo.transactions())).first;
      // Seeded loans are older than the newest transaction or equal to it.
      final later = (await repo.entries())
          .where((e) => e.date.isAfter(latest.txn.date))
          .whereType<LoanEntry>()
          .fold(0, (sum, e) => sum + e.loan.amount);
      expect(latest.runningBalance - later, await repo.currentBalance());
    });
  });

  group('backup', () {
    Future<Backup> of(FinanceRepository repo) async => Backup(
      created: DateTime(2026, 1, 19, 9),
      userName: 'Faizan',
      rows: await repo.snapshot(),
    );

    test('brings back every row on another phone', () async {
      final old = await _open();
      final accounts = await old.accounts();
      await old.addTransfer(
        amount: 1234,
        fromAccountId: accounts[0].id,
        toAccountId: accounts[1].id,
        date: DateTime.now(),
        note: 'عید "quotes", and 🙂',
      );
      await old.addGoalMove(
        goalId: 'goal_car',
        accountId: accounts[2].id,
        amount: 777,
        date: DateTime.now(),
      );
      await old.payBill(
        (await old.bills()).first,
        amount: 5500000,
        accountId: accounts[2].id,
        date: DateTime.now(),
      );
      final backup = await of(old);
      final read = Backup.decode(backup.encode());
      expect(read.created, backup.created);
      expect(read.userName, 'Faizan');
      expect(read.entryCount, (await old.entries()).length);

      final phone = await _open();
      await phone.clearTransactions();
      await phone.replaceAll(read.rows);
      expect(await phone.snapshot(), await old.snapshot());
      expect(await phone.accountBalances(), await old.accountBalances());
    });

    test('a damaged backup changes nothing', () async {
      final repo = await _open();
      final before = await repo.snapshot();
      Map<String, dynamic> copy() =>
          jsonDecode(jsonEncode(before)) as Map<String, dynamic>;
      TableRows rows(Map<String, dynamic> m) => {
        for (final e in m.entries)
          e.key: (e.value as List).cast<Map<String, Object?>>(),
      };

      for (final damage in <void Function(Map<String, dynamic>)>[
        (m) => m.remove('loans'),
        (m) => (m['accounts'] as List).clear(),
        (m) => ((m['txns'] as List).first as Map)['amount'] = 'lots',
        (m) => ((m['txns'] as List).first as Map).remove('date'),
        (m) => ((m['goals'] as List).first as Map)['sneaky'] = 1,
        (m) => (m['txns'] as List).add((m['txns'] as List).first),
      ]) {
        final bad = copy();
        damage(bad);
        await expectLater(
          repo.replaceAll(rows(bad)),
          throwsA(isA<FormatException>()),
        );
        expect(await repo.snapshot(), before);
      }
    });

    test('says what is wrong with a file it cannot use', () async {
      Matcher says(String part) => throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains(part),
        ),
      );
      for (final text in ['', 'hello', '[]', '{}', '{"app":"other"}']) {
        expect(() => Backup.decode(text), says('isn’t a Kharcha backup'));
      }
      expect(
        () => Backup.decode('{"app":"kharcha","schema":99}'),
        says('newer Kharcha'),
      );
    });

    test('exports a spreadsheet that is safe to open', () {
      Entry spent(String note) => TxnEntry(
        TxnView(
          txn: Txn(
            id: note,
            amount: 125050,
            type: TxType.expense,
            categoryId: 'c',
            accountId: 'a',
            date: DateTime(2026, 1, 19, 8, 5),
            note: note,
          ),
          category: const Category(
            id: 'c',
            name: 'Cafes',
            iconName: 'cafe',
            colorValue: 0,
            type: TxType.expense,
          ),
          account: const Account(
            id: 'a',
            name: 'Cash',
            iconName: 'cash',
            colorValue: 0,
            openingBalance: 0,
          ),
          runningBalance: 0,
        ),
      );
      final lines = csvExport([
        spent('chai, "large"'),
        spent('=HYPERLINK(1)'),
        LoanEntry(_loan(-500000, 3), person: _bilal, account: null),
      ]).split('\r\n');
      expect(
        lines[1],
        '2026-01-19,08:05,Spent,1250.50,,Cafes,Cash,,"chai, ""large""",',
      );
      expect(lines[2], contains(",'=HYPERLINK(1),"));
      expect(lines[3], '2026-01-03,00:00,Udhaar,,5000.00,,,Bilal,,');
    });
  });

  group('screens', () {
    late _FakeFiles files;
    late _FakeRepository repo;

    Future<void> pump(
      WidgetTester tester,
      Widget home, {
      bool dark = false,
      bool locked = false,
      List<PersonLedger>? people,
    }) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = await SettingsStore.create();
      files = _FakeFiles();
      repo = _FakeRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(store),
            repositoryProvider.overrideWithValue(repo),
            phoneFilesProvider.overrideWithValue(files),
            phoneRemindersProvider.overrideWithValue(FakeReminders()),
            accountsProvider.overrideWith((ref) async => const <Account>[]),
            peopleProvider.overrideWith(
              (ref) async =>
                  people ??
                  [
                    PersonLedger(_bilal, [_loan(123456700, 8)]),
                    PersonLedger(
                      Person(
                        id: 'h',
                        name: 'Muhammad Hamza Abdul Rehman Siddiqui',
                        createdAt: DateTime(2026),
                      ),
                      [_loan(-350050, 15, person: 'h')],
                    ),
                    PersonLedger(
                      Person(id: 's', name: 'Sana', createdAt: DateTime(2026)),
                      const [],
                    ),
                  ],
            ),
            if (locked) securityProvider.overrideWith(_Locked.new),
          ],
          child: MaterialApp(
            theme: dark ? AppTheme.dark() : AppTheme.light(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.2)),
              child: child!,
            ),
            home: home,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final dark in [false, true]) {
      testWidgets('fit a small phone, ${dark ? 'dark' : 'light'}', (t) async {
        await pump(t, const UdhaarScreen(), dark: dark);
        expect(find.text('Bilal paid me back'), findsOneWidget);
        await t.drag(find.byType(ListView), const Offset(0, -900));
        await t.pumpAndSettle();
        expect(find.text('Sana'), findsOneWidget);

        await pump(t, const PersonScreen(personId: 'h'), dark: dark);
        expect(find.textContaining('You owe Muhammad'), findsOneWidget);

        await pump(t, const SettingsScreen(), dark: dark);
        await t.drag(find.byType(ListView), const Offset(0, -1500));
        await t.pumpAndSettle();
        expect(find.text('Delete all transactions'), findsOneWidget);
      });
    }

    testWidgets('settling starts from the whole amount', (t) async {
      await pump(t, const UdhaarScreen());
      await t.ensureVisible(find.text('Bilal paid me back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Bilal paid me back'));
      await t.pumpAndSettle();
      expect(find.text('12,34,567'), findsWidgets);
    });

    testWidgets('an empty list says what it is for', (t) async {
      await pump(t, const UdhaarScreen(), people: []);
      expect(find.text('Lent or borrowed?'), findsOneWidget);
    });

    testWidgets('backing up remembers when, unless it failed', (t) async {
      await pump(t, const SettingsScreen());
      files.refuse = true;
      await t.tap(find.text('Back up now'));
      await t.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(find.textContaining('Last backup'), findsNothing);

      files.refuse = false;
      await t.tap(find.text('Back up now'));
      await t.pumpAndSettle();
      expect(Backup.decode(files.saved!).rows, {'accounts': <Object>[]});
      expect(find.textContaining('Last backup'), findsOneWidget);
      await t.pump(const Duration(seconds: 7));
    });

    testWidgets('restoring asks first and can be undone', (t) async {
      await pump(t, const SettingsScreen());
      final before = repo.rows;
      files.toOpen = Backup(
        created: DateTime(2026, 1, 19),
        userName: 'Ayesha',
        rows: {'txns': []},
      ).encode();
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      expect(find.textContaining('19 Jan 2026'), findsOneWidget);
      expect(repo.rows, same(before));

      await t.tap(find.text('Restore'));
      await t.pumpAndSettle();
      expect(repo.rows, {'txns': <Object>[]});
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(repo.rows, before);
    });

    testWidgets('a wrong file is turned away', (t) async {
      await pump(t, const SettingsScreen());
      files.toOpen = 'holiday photo';
      await t.tap(find.text('Restore a backup'));
      await t.pumpAndSettle();
      expect(find.textContaining('isn’t a Kharcha backup'), findsOneWidget);
      await t.pump(const Duration(seconds: 7));
    });

    testWidgets('the lock covers an open sheet, and gives it back', (t) async {
      Future<void> enterPin() async {
        for (var i = 0; i < 4; i++) {
          await t.tap(find.text('1'));
          await t.pump();
        }
        await t.pumpAndSettle();
      }

      await pump(t, const LockGateView(child: UdhaarScreen()), locked: true);
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.text('Bilal'), findsNothing);
      await enterPin();
      expect(find.byType(LockScreen), findsNothing);

      await t.tap(find.byTooltip('Add udhaar'));
      await t.pumpAndSettle();
      expect(find.text('New udhaar').hitTestable(), findsOneWidget);

      // A message from just before must not sit on the lock screen.
      UndoToast.show(
        t.state<NavigatorState>(find.byType(Navigator).first).overlay!,
        'Gave Bilal',
        onUndo: () async {},
      );
      await t.pumpAndSettle();
      expect(find.text('Gave Bilal'), findsOneWidget);

      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pumpAndSettle();
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.text('New udhaar').hitTestable(), findsNothing);
      expect(find.text('Gave Bilal'), findsNothing);
      await enterPin();
      expect(find.text('New udhaar').hitTestable(), findsOneWidget);
    });
  });
}
