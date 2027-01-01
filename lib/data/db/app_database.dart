import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'seed.dart';

/// What a new database file starts with.
enum FirstRows { none, starter, sample }

/// Rows by table name.
typedef TableRows = Map<String, List<Map<String, Object?>>>;

/// Opens and migrates the on-device SQLite file. Nothing in this app ever
/// leaves the handset — there is no network permission in the manifest.
class AppDatabase {
  AppDatabase._(this.db, {required this.isNew});

  final Database db;

  /// Whether this opening made the file, so there is nothing of anyone's in it.
  final bool isNew;

  static const _fileName = 'kharcha.db';
  static const _version = 5;

  /// The schema this build reads and writes, recorded in every backup.
  static int get schemaVersion => _version;

  /// Every table, parents before the rows that point at them.
  static const _tables = [
    'accounts',
    'categories',
    'bills',
    'txns',
    'budgets',
    'goals',
    'transfers',
    'goal_moves',
    'people',
    'loans',
  ];

  /// [factory] and [path] exist so tests can open an in-memory database
  /// through sqflite_common_ffi; the app passes neither.
  static Future<AppDatabase> open({
    String? path,
    DatabaseFactory? factory,
    FirstRows firstRows = FirstRows.starter,
  }) async {
    final f = factory ?? databaseFactory;
    final target = path ?? p.join(await f.getDatabasesPath(), _fileName);
    var isNew = false;
    final db = await f.openDatabase(
      target,
      options: OpenDatabaseOptions(
        version: _version,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, v) async {
          await _createSchema(d);
          isNew = true;
          switch (firstRows) {
            case FirstRows.none:
              break;
            case FirstRows.starter:
              await Seed.starter(d);
            case FirstRows.sample:
              await Seed.sample(d);
          }
        },
        onUpgrade: _migrate,
      ),
    );
    return AppDatabase._(db, isNew: isNew);
  }

  /// Used by tests and by "reset all data" in Settings.
  static Future<void> _createSchema(Database d) async {
    final batch = d.batch();
    batch.execute('''
      CREATE TABLE accounts (
        id              TEXT PRIMARY KEY,
        name            TEXT NOT NULL,
        icon_name       TEXT NOT NULL,
        color_value     INTEGER NOT NULL,
        opening_balance INTEGER NOT NULL DEFAULT 0,
        sort_order      INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('''
      CREATE TABLE categories (
        id          TEXT PRIMARY KEY,
        name        TEXT NOT NULL,
        icon_name   TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        type        TEXT NOT NULL,
        sort_order  INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute(_createBills);
    batch.execute('''
      CREATE TABLE txns (
        id          TEXT PRIMARY KEY,
        amount      INTEGER NOT NULL,
        type        TEXT NOT NULL,
        category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
        account_id  TEXT NOT NULL REFERENCES accounts(id)   ON DELETE CASCADE,
        date        INTEGER NOT NULL,
        note        TEXT NOT NULL DEFAULT '',
        tags        TEXT NOT NULL DEFAULT '',
        bill_id     TEXT REFERENCES bills(id) ON DELETE SET NULL,
        bill_due    INTEGER
      )
    ''');
    batch.execute('CREATE INDEX idx_txns_date ON txns(date DESC)');
    batch.execute('CREATE INDEX idx_txns_category ON txns(category_id)');
    batch.execute('CREATE INDEX idx_txns_account ON txns(account_id)');
    batch.execute('''
      CREATE TABLE budgets (
        id              TEXT PRIMARY KEY,
        name            TEXT NOT NULL,
        icon_name       TEXT NOT NULL,
        color_value     INTEGER NOT NULL,
        limit_amount    INTEGER NOT NULL,
        category_id     TEXT REFERENCES categories(id) ON DELETE SET NULL,
        alerts_enabled  INTEGER NOT NULL DEFAULT 1,
        alert_threshold REAL NOT NULL DEFAULT 0.8,
        sort_order      INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute('''
      CREATE TABLE goals (
        id            TEXT PRIMARY KEY,
        name          TEXT NOT NULL,
        icon_name     TEXT NOT NULL,
        color_value   INTEGER NOT NULL,
        target_amount INTEGER NOT NULL,
        saved_amount  INTEGER NOT NULL DEFAULT 0,
        created_at    INTEGER NOT NULL,
        deadline      INTEGER,
        pinned        INTEGER NOT NULL DEFAULT 0
      )
    ''');
    batch.execute(_createTransfers);
    batch.execute(_createGoalMoves);
    batch.execute(_createPeople);
    batch.execute(_createLoans);
    await batch.commit(noResult: true);
  }

  /// Money moved between two of the person's own accounts. Kept apart from
  /// `txns` because it is neither income nor spending, and no total that sums
  /// that table should have to remember to leave it out.
  static const _createTransfers = '''
    CREATE TABLE transfers (
      id              TEXT PRIMARY KEY,
      amount          INTEGER NOT NULL,
      from_account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      to_account_id   TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      date            INTEGER NOT NULL,
      note            TEXT NOT NULL DEFAULT ''
    )
  ''';

  /// An account can go while its bills stay; a category in use cannot.
  static const _createBills = '''
    CREATE TABLE bills (
      id           TEXT PRIMARY KEY,
      name         TEXT NOT NULL,
      amount       INTEGER NOT NULL,
      category_id  TEXT NOT NULL REFERENCES categories(id) ON DELETE RESTRICT,
      account_id   TEXT REFERENCES accounts(id) ON DELETE SET NULL,
      next_due     INTEGER NOT NULL,
      due_day      INTEGER NOT NULL,
      every_months INTEGER NOT NULL DEFAULT 1
    )
  ''';

  /// Deleting a goal drops these, and with them goes the deduction from each
  /// account: the money is back where it came from.
  static const _createGoalMoves = '''
    CREATE TABLE goal_moves (
      id         TEXT PRIMARY KEY,
      goal_id    TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
      account_id TEXT NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
      amount     INTEGER NOT NULL,
      date       INTEGER NOT NULL
    )
  ''';

  static const _createPeople = '''
    CREATE TABLE people (
      id         TEXT PRIMARY KEY,
      name       TEXT NOT NULL,
      created_at INTEGER NOT NULL
    )
  ''';

  /// Udhaar. Without an account the row is a debt and nothing more, which is
  /// also what it becomes when its account is deleted: the person still owes.
  static const _createLoans = '''
    CREATE TABLE loans (
      id         TEXT PRIMARY KEY,
      person_id  TEXT NOT NULL REFERENCES people(id) ON DELETE CASCADE,
      account_id TEXT REFERENCES accounts(id) ON DELETE SET NULL,
      amount     INTEGER NOT NULL,
      date       INTEGER NOT NULL,
      note       TEXT NOT NULL DEFAULT ''
    )
  ''';

  static Future<void> _migrate(Database d, int from, int to) async {
    // v1 is the first shipped schema; future versions append their steps here.
    if (from < 2) {
      // The Plan screen used to feature whichever goal sorted first, which
      // moved whenever a row was rewritten. It is now an explicit choice.
      await d.execute(
        'ALTER TABLE goals ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0',
      );
      await d.execute(
        'UPDATE goals SET pinned = 1 WHERE id = ('
        'SELECT id FROM goals ORDER BY created_at DESC, id ASC LIMIT 1)',
      );
    }
    if (from < 3) await d.execute(_createTransfers);
    if (from < 4) {
      await d.execute(_createBills);
      await d.execute(_createGoalMoves);
      await d.execute(
        'ALTER TABLE txns ADD COLUMN bill_id TEXT '
        'REFERENCES bills(id) ON DELETE SET NULL',
      );
      await d.execute('ALTER TABLE txns ADD COLUMN bill_due INTEGER');
    }
    if (from < 5) {
      await d.execute(_createPeople);
      await d.execute(_createLoans);
    }
  }

  /// Erases everything, back to what a new phone starts with.
  Future<void> startOver() => db.transaction((t) async {
    await _deleteAll(t);
    await Seed.starter(t);
  });

  /// Replaces everything with the made-up history.
  Future<void> loadSample() async {
    await db.transaction((t) async {
      await _deleteAll(t);
      await Seed.sample(t);
    });
  }

  static Future<void> _deleteAll(Transaction t) async {
    for (final table in _tables.reversed) {
      await t.delete(table);
    }
  }

  /// Every row of every table, as it is stored.
  Future<TableRows> snapshot() => db.transaction(
    (t) async => {for (final table in _tables) table: await t.query(table)},
  );

  static const _damaged = 'That backup is damaged. Nothing was changed.';

  /// Replaces everything with [rows], or changes nothing and throws a
  /// [FormatException] when they do not fit this schema.
  Future<void> replaceAll(TableRows rows) async {
    try {
      await db.transaction((t) async {
        await _deleteAll(t);
        for (final table in _tables) {
          final types = {
            for (final c in await t.rawQuery('PRAGMA table_info($table)'))
              c['name']! as String: c['type']! as String,
          };
          final batch = t.batch();
          for (final row in rows[table] ?? (throw const _Mismatch())) {
            row.forEach((column, value) => _check(types[column], value));
            batch.insert(table, row);
          }
          await batch.commit(noResult: true);
        }
      });
    } on _Mismatch {
      throw const FormatException(_damaged);
    } on DatabaseException {
      throw const FormatException(_damaged);
    }
  }

  /// SQLite stores text in a number column without complaint, and the app
  /// would then crash each time it read the row.
  static void _check(String? type, Object? value) {
    final fits = switch (type) {
      'INTEGER' => value is int?,
      'REAL' => value is num?,
      'TEXT' => value is String?,
      _ => false,
    };
    if (!fits) throw const _Mismatch();
  }

  /// Drops every transaction and transfer; accounts and categories stay.
  /// Goals keep what they have saved, now as a plain opening amount, and
  /// people still owe what they owe.
  Future<void> clearTransactions() => db.transaction((t) async {
    await t.execute(
      'UPDATE goals SET saved_amount = saved_amount + (SELECT '
      'COALESCE(SUM(amount), 0) FROM goal_moves WHERE goal_id = goals.id)',
    );
    await t.update('loans', {'account_id': null});
    await t.delete('goal_moves');
    await t.delete('transfers');
    await t.delete('txns');
  });

  Future<void> close() => db.close();
}

class _Mismatch implements Exception {
  const _Mismatch();
}
