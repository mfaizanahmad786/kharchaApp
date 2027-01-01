import 'package:kharcha/data/reminders/bill_reminders.dart';

/// A phone that says yes or no, and remembers what it was asked to show.
class FakeReminders extends PhoneReminders {
  FakeReminders({this.willAllow = true});

  bool willAllow;
  bool isAllowed = false;
  bool openedSettings = false;
  List<BillReminder>? scheduled;
  String? opened;

  @override
  Future<bool> allowed() async => isAllowed;

  @override
  Future<bool> request() async => isAllowed = willAllow;

  @override
  Future<void> openSettings() async => openedSettings = true;

  @override
  Future<void> set(List<BillReminder> reminders) async => scheduled = reminders;

  @override
  Future<String?> takeOpened() async {
    final bill = opened;
    opened = null;
    return bill;
  }
}
