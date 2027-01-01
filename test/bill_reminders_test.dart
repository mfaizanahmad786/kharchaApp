import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/core/theme/app_theme.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/prefs/settings_store.dart';
import 'package:kharcha/data/reminders/bill_reminders.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:kharcha/features/settings/settings_screen.dart';
import 'package:kharcha/providers/providers.dart';
import 'package:kharcha/providers/reminders_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_reminders.dart';
import 'test_fonts.dart';

Bill _bill(String name, DateTime due) => Bill(
  id: name,
  name: name,
  amount: 1420000,
  categoryId: 'bills',
  nextDue: due,
  dueDay: due.day,
);

class _Bills extends Fake implements FinanceRepository {
  List<Bill> list = [];

  @override
  Future<List<Bill>> bills() async => list;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  group('when reminders come', () {
    List<(String, DateTime)> at(DateTime now, DateTime due) => [
      for (final r in remindersFor(
        [_bill('Rent', due)],
        now: now,
        hideAmounts: false,
      ))
        (r.title, r.at),
    ];

    test('the morning before and the morning of, across a month end', () {
      expect(at(DateTime(2026, 2, 10), DateTime(2026, 3, 1)), [
        ('Rent is due tomorrow', DateTime(2026, 2, 28, 9)),
        ('Rent is due today', DateTime(2026, 3, 1, 9)),
      ]);
    });

    test('nothing for a morning that has gone, or a late bill', () {
      final due = DateTime(2026, 3, 5);
      expect(at(DateTime(2026, 3, 4, 9), due).single.$1, contains('today'));
      expect(at(DateTime(2026, 3, 5, 9, 1), due), isEmpty);
      expect(at(DateTime(2026, 3, 9), due), isEmpty);
    });

    test('a phone that was off does not say "tomorrow" a day late', () {
      final r = remindersFor(
        [_bill('Rent', DateTime(2026, 3, 1))],
        now: DateTime(2026, 2, 1),
        hideAmounts: false,
      ).first;
      expect(r.until, DateTime(2026, 3, 1));
    });

    test('the amount stays out of it when amounts are hidden', () {
      String body(bool hide) => remindersFor(
        [_bill('Rent', DateTime(2026, 3, 1))],
        now: DateTime(2026, 2, 1),
        hideAmounts: hide,
      ).first.body;
      expect(body(false), contains('14,200'));
      expect(body(true), isNot(contains('14,200')));
    });
  });

  group('turning them on', () {
    late FakeReminders phone;
    late _Bills repo;
    late ProviderContainer container;

    Future<void> start({required bool willAllow}) async {
      SharedPreferences.setMockInitialValues({});
      phone = FakeReminders(willAllow: willAllow);
      final now = DateTime.now();
      repo = _Bills()
        ..list = [_bill('Rent', DateTime(now.year, now.month, now.day + 5))];
      container = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(await SettingsStore.create()),
          repositoryProvider.overrideWithValue(repo),
          phoneRemindersProvider.overrideWithValue(phone),
        ],
      );
      addTearDown(container.dispose);
      container.listen(reminderSyncProvider, (_, _) {});
      await pumpEventQueue();
    }

    test('sets alarms, follows the bills, and clears them again', () async {
      await start(willAllow: true);
      expect(phone.scheduled, isEmpty);

      final reminders = container.read(remindersProvider.notifier);
      await reminders.turn(on: true);
      await pumpEventQueue();
      expect(phone.scheduled, hasLength(2));

      repo.list = [];
      container.read(revisionProvider.notifier).bump();
      await pumpEventQueue();
      expect(phone.scheduled, isEmpty);

      repo.list = [_bill('Rent', DateTime(DateTime.now().year + 1))];
      container.read(revisionProvider.notifier).bump();
      await pumpEventQueue();
      expect(phone.scheduled, hasLength(2));
      await reminders.turn(on: false);
      await pumpEventQueue();
      expect(phone.scheduled, isEmpty);
    });

    test('a refusal is blocked, and allowing later is enough', () async {
      await start(willAllow: false);
      await container.read(remindersProvider.notifier).turn(on: true);
      await pumpEventQueue();
      expect(container.read(remindersProvider).value!.blocked, isTrue);
      expect(phone.scheduled, isEmpty);

      phone.isAllowed = true;
      container.invalidate(remindersProvider);
      await pumpEventQueue();
      expect(phone.scheduled, hasLength(2));
    });

    testWidgets('a blocked switch leads to the phone’s settings', (t) async {
      await t.runAsync(() => start(willAllow: false));
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      final row = find.text('Bill reminders');
      await t.scrollUntilVisible(row, 200);
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.textContaining('Blocked'), findsOneWidget);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(phone.openedSettings, isTrue);
    });
  });
}
