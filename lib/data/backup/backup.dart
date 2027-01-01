import 'dart:convert';

import '../db/app_database.dart';

/// Everything in the app at one moment, as a file the user can keep. The PIN
/// is not in it: that stays with the phone.
class Backup {
  const Backup({
    required this.created,
    required this.userName,
    required this.rows,
  });

  final DateTime created;
  final String userName;
  final TableRows rows;

  static const _app = 'kharcha';

  /// Transactions, transfers and the like, for describing the backup.
  int get entryCount => [
    for (final table in ['txns', 'transfers', 'goal_moves', 'loans'])
      rows[table]?.length ?? 0,
  ].fold(0, (a, b) => a + b);

  String encode() => jsonEncode({
    'app': _app,
    'schema': AppDatabase.schemaVersion,
    'created': created.toIso8601String(),
    'user_name': userName,
    'tables': rows,
  });

  /// Throws a [FormatException] whose message can be shown as it is.
  ///
  /// Version 5 is the first schema that could be backed up. The next one has
  /// to bring rows from older files up to date here.
  factory Backup.decode(String text) {
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      if (json['app'] != _app) throw const FormatException();
      if (json['schema']! as int > AppDatabase.schemaVersion) {
        throw const _TooNew();
      }
      return Backup(
        created: DateTime.parse(json['created']! as String),
        userName: json['user_name']! as String,
        rows: {
          for (final MapEntry(:key, :value)
              in (json['tables']! as Map<String, Object?>).entries)
            key: (value! as List).cast<Map<String, Object?>>().toList(),
        },
      );
    } on _TooNew {
      throw const FormatException(
        'This backup is from a newer Kharcha. Update the app first.',
      );
    } catch (_) {
      throw const FormatException('That file isn’t a Kharcha backup.');
    }
  }
}

class _TooNew implements Exception {
  const _TooNew();
}
