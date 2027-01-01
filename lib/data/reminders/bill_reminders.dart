import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../models/models.dart';

/// One notification about a bill, to be shown at [at].
@immutable
class BillReminder {
  const BillReminder({
    required this.billId,
    required this.title,
    required this.body,
    required this.at,
    required this.until,
  });

  final String billId;
  final String title;
  final String body;
  final DateTime at;

  /// When [title] stops being true. A phone that was off until then skips it.
  final DateTime until;

  Map<String, Object> toMap() => {
    'billId': billId,
    'title': title,
    'body': body,
    'at': at.millisecondsSinceEpoch,
    'until': until.millisecondsSinceEpoch,
  };
}

/// The hour reminders come at. Android may hold them back by up to an hour.
const reminderHour = 9;

/// Two for each bill still ahead: the morning before it is due, and the
/// morning it is. Anything already past is left out.
List<BillReminder> remindersFor(
  List<Bill> bills, {
  required DateTime now,
  required bool hideAmounts,
}) => [
  for (final bill in bills)
    for (final (daysBefore, day) in const [(1, 'tomorrow'), (0, 'today')])
      if (DateTime(
            bill.nextDue.year,
            bill.nextDue.month,
            bill.nextDue.day - daysBefore,
            reminderHour,
          )
          case final at when at.isAfter(now))
        BillReminder(
          billId: bill.id,
          title: '${bill.name} is due $day',
          body: hideAmounts
              ? 'Tap to mark it as paid.'
              : 'Usually ${Money.tidy(bill.amount)}. Tap to mark it as paid.',
          at: at,
          until: DateTime(at.year, at.month, at.day + 1),
        ),
];

/// Android's side of reminders: its alarms, its notifications, and whether
/// the app may show any.
class PhoneReminders {
  static const _channel = MethodChannel('kharcha/reminders');

  Future<bool> _ask(String method) async =>
      await _channel.invokeMethod<bool>(method) ?? false;

  Future<bool> allowed() => _ask('allowed');

  /// Asks for permission if Android still lets the app ask.
  Future<bool> request() => _ask('request');

  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  /// Replaces every reminder that was set before.
  Future<void> set(List<BillReminder> reminders) => _channel.invokeMethod<void>(
    'set',
    [for (final r in reminders) r.toMap()],
  );

  /// The bill whose reminder the app was opened from, told once.
  Future<String?> takeOpened() => _channel.invokeMethod<String>('takeOpened');
}

final phoneRemindersProvider = Provider<PhoneReminders>(
  (ref) => PhoneReminders(),
);
