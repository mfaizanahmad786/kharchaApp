import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/reminders/bill_reminders.dart';
import 'providers.dart';

@immutable
class RemindersState {
  const RemindersState({required this.wanted, required this.allowed});

  /// Null until the user has said either way.
  final bool? wanted;

  /// Whether Android lets the app show notifications.
  final bool allowed;

  bool get on => wanted == true && allowed;
  bool get blocked => wanted == true && !allowed;
}

class RemindersController extends AsyncNotifier<RemindersState> {
  @override
  Future<RemindersState> build() async {
    final wanted = ref.watch(settingsProvider.select((s) => s.billReminders));
    // The permission can change in the phone's settings at any time.
    final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(listener.dispose);
    return RemindersState(
      wanted: wanted,
      allowed: await ref.watch(phoneRemindersProvider).allowed(),
    );
  }

  /// What the user wants is kept even if Android says no, so that allowing
  /// notifications later is all it takes.
  Future<void> turn({required bool on}) async {
    if (on) await ref.read(phoneRemindersProvider).request();
    await ref.read(settingsProvider.notifier).setBillReminders(on);
    ref.invalidateSelf();
  }
}

final remindersProvider =
    AsyncNotifierProvider<RemindersController, RemindersState>(
      RemindersController.new,
    );

/// Keeps the phone's alarms matching the bills for as long as it is watched.
final reminderSyncProvider = FutureProvider<void>((ref) async {
  ref.watch(revisionProvider);
  ref.watch(todayProvider);
  final hideAmounts = ref.watch(settingsProvider.select((s) => s.hideAmounts));
  final repo = ref.watch(repositoryProvider);
  final phone = ref.watch(phoneRemindersProvider);
  final on = (await ref.watch(remindersProvider.future)).on;
  final bills = on ? await repo.bills() : const <Never>[];
  // A newer run has taken over, and knows better.
  if (!ref.mounted) return;
  await phone.set(
    remindersFor(bills, now: DateTime.now(), hideAmounts: hideAmounts),
  );
});
