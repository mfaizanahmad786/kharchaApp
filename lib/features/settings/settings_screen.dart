import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/screen_title.dart';
import '../../core/widgets/text_prompt_dialog.dart';
import '../../data/reminders/bill_reminders.dart';
import '../../providers/providers.dart';
import '../../providers/reminders_controller.dart';
import '../../providers/security_controller.dart';
import '../lock/pin_setup_sheet.dart';
import '../shell/bottom_nav.dart';
import 'backup_actions.dart';
import 'manage_screens.dart';
import 'widgets/settings_tiles.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const SettingsScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final reminders = ref.watch(remindersProvider).value;
    final security = ref.watch(securityProvider).value ?? SecurityState.unknown;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, kNavBarScrollPadding),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Back',
                  color: p.ink,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
              const ScreenTitle('Settings'),
              const SizedBox(height: 14),
              const _BackupCard(),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Restore a backup',
                    onTap: () => restoreBackup(context, ref),
                  ),
                ],
              ),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Your name',
                    value: settings.userName.isEmpty
                        ? 'Not set'
                        : settings.userName,
                    onTap: () => _editName(context, ref, settings.userName),
                  ),
                  SettingsTile(
                    title: 'Accounts',
                    onTap: () => AccountsScreen.open(context),
                  ),
                  SettingsTile(
                    title: 'Categories',
                    onTap: () => CategoriesScreen.open(context),
                  ),
                ],
              ),
              SettingsGroup(
                children: [
                  SettingsChoice(
                    title: 'Appearance',
                    labels: const ['System', 'Light', 'Dark'],
                    index: ThemeMode.values.indexOf(settings.themeMode),
                    onChanged: (i) =>
                        controller.setThemeMode(ThemeMode.values[i]),
                  ),
                  SettingsSwitch(
                    title: 'Hide amounts',
                    value: settings.hideAmounts,
                    onChanged: controller.setHideAmounts,
                  ),
                  SettingsSwitch(
                    title: 'Budget alerts',
                    subtitle: 'On Home, as a budget nears its limit',
                    value: settings.budgetAlerts,
                    onChanged: controller.setBudgetAlerts,
                  ),
                  SettingsSwitch(
                    title: 'Bill reminders',
                    subtitle: reminders?.blocked ?? false
                        ? 'Blocked. Tap to allow notifications for Kharcha'
                        : 'In the morning, the day before and on the day',
                    value: reminders?.on ?? false,
                    onChanged: reminders?.blocked ?? false
                        ? (_) => ref.read(phoneRemindersProvider).openSettings()
                        : (on) =>
                              ref.read(remindersProvider.notifier).turn(on: on),
                  ),
                ],
              ),
              SettingsGroup(
                children: [
                  SettingsSwitch(
                    title: 'Lock with a PIN',
                    value: security.lockEnabled,
                    onChanged: (on) => _toggleLock(context, ref, on),
                  ),
                  SettingsSwitch(
                    title: 'Unlock with fingerprint or face',
                    subtitle: security.biometricAvailable
                        ? null
                        : 'Not set up on this phone',
                    value: security.biometricEnabled,
                    onChanged:
                        security.lockEnabled && security.biometricAvailable
                        ? ref
                              .read(securityProvider.notifier)
                              .setBiometricEnabled
                        : null,
                  ),
                  SettingsTile(
                    title: 'Change PIN',
                    enabled: security.lockEnabled,
                    onTap: () =>
                        PinSetupSheet.show(context, requireCurrent: true),
                  ),
                ],
              ),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Load sample data',
                    subtitle: 'Replaces everything with a made-up history',
                    destructive: true,
                    onTap: () => _erase(
                      context,
                      title: 'Replace everything with sample data?',
                      body:
                          'All you have entered is erased. This cannot be '
                          'undone, so back up first.',
                      confirmLabel: 'Replace',
                      action: ref.read(actionsProvider).loadSample,
                    ),
                  ),
                  SettingsTile(
                    title: 'Start fresh',
                    subtitle: 'Erases everything and sets Kharcha up again',
                    destructive: true,
                    onTap: () => _erase(
                      context,
                      title: 'Erase everything?',
                      body:
                          'Every transaction, account, budget, goal, bill and '
                          'person goes. This cannot be undone, so back up '
                          'first.',
                      confirmLabel: 'Erase',
                      action: () async {
                        await ref.read(actionsProvider).startOver();
                        await controller.setOnboarded(false);
                      },
                    ),
                  ),
                  SettingsTile(
                    title: 'Delete all transactions',
                    subtitle:
                        'Keeps accounts, categories, budgets, bills, goals '
                        'and udhaar',
                    destructive: true,
                    onTap: () => _erase(
                      context,
                      title: 'Delete every transaction?',
                      body: 'This cannot be undone, so back up first.',
                      confirmLabel: 'Delete',
                      action: ref.read(actionsProvider).clearTransactions,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                'Kharcha 1.0.0. Amounts are in Pakistani rupees.\n'
                'The app has no internet permission.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: p.inkSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleLock(BuildContext context, WidgetRef ref, bool on) async {
    if (on) {
      await PinSetupSheet.show(context, requireCurrent: false);
      return;
    }
    final sure = await confirm(
      context,
      title: 'Turn off the lock?',
      body: 'Your PIN is removed, and anyone with this phone can open Kharcha.',
      confirmLabel: 'Turn off',
    );
    if (sure) await ref.read(securityProvider.notifier).disableLock();
  }

  Future<void> _editName(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final name = await TextPromptDialog.show(
      context,
      title: 'Your name',
      initialText: current,
      hintText: 'Name',
      textCapitalization: TextCapitalization.words,
    );
    if (name != null && name.isNotEmpty) {
      await ref.read(settingsProvider.notifier).setUserName(name);
    }
  }

  Future<void> _erase(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
    required Future<void> Function() action,
  }) async {
    final sure = await confirm(
      context,
      title: title,
      body: body,
      confirmLabel: confirmLabel,
    );
    if (sure) await action();
  }
}

/// Where the data is, when it was last copied somewhere safe, and the way to
/// do that now.
class _BackupCard extends ConsumerWidget {
  const _BackupCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(settingsProvider.select((s) => s.lastBackup));
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.palette.accent,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Your data stays on this phone',
            style: TextStyle(
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.8,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            last == null
                ? 'Lose the phone and it is gone. Save a backup somewhere '
                      'else, like Google Drive.'
                : 'Last backup: ${AppDate.shortDay(last)}',
            style: const TextStyle(fontSize: 15, color: Color(0xFFE3E4FF)),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _CardButton(
                  label: 'Back up now',
                  background: AppColors.lime,
                  foreground: AppColors.night,
                  onPressed: () => backUp(context, ref),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CardButton(
                  label: 'Export CSV',
                  background: Colors.white.withValues(alpha: 0.18),
                  foreground: Colors.white,
                  onPressed: () => exportCsv(context, ref),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({
    required this.label,
    required this.background,
    required this.foreground,
    required this.onPressed,
  });

  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      minimumSize: const Size.fromHeight(50),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      textStyle: Theme.of(context).textTheme.titleSmall,
    ),
    child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
  );
}
