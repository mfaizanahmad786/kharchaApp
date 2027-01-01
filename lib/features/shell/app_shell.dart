import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/reminders/bill_reminders.dart';
import '../../providers/providers.dart';
import '../../providers/security_controller.dart';
import '../home/home_screen.dart';
import '../plan/pay_bill_sheet.dart';
import '../plan/plan_screen.dart';
import '../spending/spending_screen.dart';
import '../transaction/add_transaction_sheet.dart';
import '../udhaar/udhaar_screen.dart';
import 'bottom_nav.dart';
import '../../core/theme/app_palette.dart';

/// Lets any descendant jump tabs, as "See all" on Home does.
class ShellNavigator extends InheritedWidget {
  const ShellNavigator({super.key, required this.go, required super.child});

  final void Function(int index) go;

  static ShellNavigator? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellNavigator>();

  @override
  bool updateShouldNotify(ShellNavigator old) => false;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  final _navKeys = List.generate(4, (_) => GlobalKey<NavigatorState>());

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _followReminder);
    _followReminder();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// A tapped reminder leads to paying its bill, with Plan behind it.
  Future<void> _followReminder() async {
    final billId = await ref.read(phoneRemindersProvider).takeOpened();
    if (billId == null) return;
    final bills = await ref.read(repositoryProvider).bills();
    await ref.read(lockGateProvider.notifier).opened;
    if (!mounted) return;
    _go(2);
    final bill = bills.where((b) => b.id == billId).firstOrNull;
    if (bill != null) await PayBillSheet.show(context, bill);
  }

  void _go(int i) {
    if (i == _index) {
      _navKeys[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _index = i);
  }

  Future<bool> _popCurrentTab() async {
    final nav = _navKeys[_index].currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
      return false;
    }
    if (_index != 0) {
      setState(() => _index = 0);
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ShellNavigator(
      go: _go,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          if (await _popCurrentTab() && context.mounted) {
            Navigator.of(context).maybePop();
          }
        },
        child: Scaffold(
          backgroundColor: p.scaffold,
          extendBody: true,
          body: IndexedStack(
            index: _index,
            children: [
              _TabHost(navKey: _navKeys[0], child: const HomeScreen()),
              _TabHost(navKey: _navKeys[1], child: const SpendingScreen()),
              _TabHost(navKey: _navKeys[2], child: const PlanScreen()),
              _TabHost(navKey: _navKeys[3], child: const UdhaarScreen()),
            ],
          ),
          bottomNavigationBar: KharchaBottomNav(
            index: _index,
            onSelect: _go,
            onAdd: () => AddTransactionSheet.show(context),
          ),
        ),
      ),
    );
  }
}

/// Each tab keeps its own navigation stack so pushing a detail screen does not
/// cover the bottom bar of the other tabs.
class _TabHost extends StatelessWidget {
  const _TabHost({required this.navKey, required this.child});

  final GlobalKey<NavigatorState> navKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navKey,
      onGenerateRoute: (settings) =>
          MaterialPageRoute(settings: settings, builder: (_) => child),
    );
  }
}
