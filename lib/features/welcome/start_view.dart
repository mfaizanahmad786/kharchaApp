import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../providers/reminders_controller.dart';
import '../shell/app_shell.dart';
import 'welcome_screen.dart';

/// The app, or the welcome for someone who has not been through it.
class StartView extends ConsumerWidget {
  const StartView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Here rather than in the app itself, so that starting fresh also clears
    // the alarms of the bills that went.
    ref.listen(reminderSyncProvider, (_, _) {});
    final onboarded = ref.watch(settingsProvider.select((s) => s.onboarded));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      child: onboarded ? const AppShell() : const WelcomeScreen(),
    );
  }
}
