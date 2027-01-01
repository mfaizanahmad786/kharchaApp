import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha/data/db/app_database.dart';
import 'package:kharcha/data/models/models.dart';
import 'package:kharcha/data/repository/finance_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  for (final version in [2, 3, 4]) {
    test('updating from version $version keeps every row', () async {
      final dir = await Directory.systemTemp.createTemp('kharcha_migration');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'kharcha.db');

      // An older file is a current one without what was added since.
      final made = await AppDatabase.open(
        firstRows: FirstRows.sample,
        path: path,
        factory: databaseFactoryFfi,
      );
      await made.db.delete('people');
      if (version < 3) await made.db.delete('transfers');
      final before = FinanceRepository(made);
      final count = (await before.transactions()).length;
      final balance = await before.currentBalance();
      final saved = [for (final g in await before.goals()) g.saved];
      await made.db.execute('PRAGMA foreign_keys = OFF');
      await made.db.execute('DROP TABLE loans');
      await made.db.execute('DROP TABLE people');
      if (version < 4) {
        await made.db.execute('ALTER TABLE txns DROP COLUMN bill_due');
        await made.db.execute('ALTER TABLE txns DROP COLUMN bill_id');
        await made.db.execute('DROP TABLE bills');
        await made.db.execute('DROP TABLE goal_moves');
      }
      if (version < 3) await made.db.execute('DROP TABLE transfers');
      await made.db.setVersion(version);
      await made.close();

      final opened = await AppDatabase.open(
        path: path,
        factory: databaseFactoryFfi,
      );
      addTearDown(opened.close);
      final repo = FinanceRepository(opened);

      expect(count, greaterThan(0));
      expect(await repo.transactions(), hasLength(count));
      expect(await repo.currentBalance(), balance);

      final accounts = await repo.accounts();
      await repo.addTransfer(
        amount: 100,
        fromAccountId: accounts[0].id,
        toAccountId: accounts[1].id,
        date: DateTime.now(),
      );
      expect(await repo.currentBalance(), balance);

      expect([for (final g in await repo.goals()) g.saved], saved);
      expect(await repo.bills(), version < 4 ? isEmpty : isNotEmpty);
      expect(await repo.people(), isEmpty);
      final goal = (await repo.goals()).first;
      await repo.addGoalMove(
        goalId: goal.id,
        accountId: accounts[0].id,
        amount: 500,
        date: DateTime.now(),
      );
      expect(await repo.currentBalance(), balance - 500);
      await repo.addLoan(
        person: Person(id: 'p', name: 'Bilal', createdAt: DateTime.now()),
        amount: 300,
        accountId: accounts[0].id,
        date: DateTime.now(),
      );
      expect(await repo.currentBalance(), balance - 800);
    });
  }
}
