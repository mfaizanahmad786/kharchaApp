import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/widgets/amount_text.dart';
import '../../data/models/models.dart';
import '../../data/repository/finance_repository.dart';
import '../../providers/providers.dart';
import '../activity/entry_tile.dart';
import '../afford/afford_screen.dart';
import '../plan/widgets/bill_row.dart';
import '../settings/settings_screen.dart';
import '../shell/app_shell.dart';
import '../shell/bottom_nav.dart';
import 'widgets/home_hero.dart';
import 'widgets/notifications_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();

  /// Flips the status-bar icons once the dark hero has scrolled past.
  bool _pastHero = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final past = _scroll.offset > 400;
    if (past != _pastHero) setState(() => _pastHero = past);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final home = ref.watch(homeProvider);
    final data = home.value;
    final day = ref.watch(homeDayProvider);
    final isToday = day == ref.watch(todayProvider);

    final style = _pastHero && !p.isDark
        ? SystemUiOverlayStyle.dark
        : SystemUiOverlayStyle.light;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: ListView(
          controller: _scroll,
          padding: EdgeInsets.zero,
          children: [
            HomeHero(
              data: data,
              onAvatarTap: () => SettingsScreen.open(context),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data != null && data.accounts.isNotEmpty) ...[
                    _Accounts(accounts: data.accounts, balances: data.balances),
                    const SizedBox(height: 8),
                  ],
                  FilledButton(
                    onPressed: () => AffordScreen.open(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      textStyle: Theme.of(context).textTheme.titleMedium,
                    ),
                    child: const Text('Can I afford it?'),
                  ),
                  const _BudgetWarning(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isToday ? 'Today' : AppDate.weekdayDayMonth(day),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          ref
                              .read(selectedMonthProvider.notifier)
                              .set(ref.read(todayProvider));
                          ShellNavigator.of(context)?.go(1);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: p.accentText,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.only(left: 12),
                        ),
                        child: const Text('See all'),
                      ),
                    ],
                  ),
                  if (data != null)
                    ..._entries(data, day)
                  else if (home.hasError)
                    const _Note('Could not load your transactions.'),
                ],
              ),
            ),
            const SizedBox(height: kNavBarScrollPadding),
          ],
        ),
      ),
    );
  }

  List<Widget> _entries(HomeData data, DateTime day) {
    final today = data.outlook.today;
    final rows = [
      for (final b in data.bills)
        // Today also carries whatever is late.
        if (AppDate.sameDay(b.nextDue, day) ||
            (day == today && b.nextDue.isBefore(today)))
          BillRow(bill: b, today: today),
      for (final e in data.entries)
        if (AppDate.sameDay(e.date, day)) EntryTile(e),
    ];
    if (rows.isNotEmpty) return rows;

    return [
      _Note(
        day.isAfter(today)
            ? 'This day hasn’t happened yet.'
            : day == today
            ? 'Nothing yet today. Tap + when you spend.'
            : 'A no-spend day. Nice.',
      ),
    ];
  }
}

/// What each account holds. Up to three share the width; more than that
/// scroll sideways.
class _Accounts extends StatelessWidget {
  const _Accounts({required this.accounts, required this.balances});

  final List<Account> accounts;
  final Map<String, int> balances;

  @override
  Widget build(BuildContext context) {
    final cards = [
      for (final a in accounts)
        _AccountCard(name: a.name, balance: balances[a.id] ?? 0),
    ];
    if (cards.length <= 3) {
      return Row(
        children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: card),
          ],
        ],
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            SizedBox(width: 124, child: card),
          ],
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.name, required this.balance});

  final String name;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: p.inkSoft,
              ),
            ),
            const SizedBox(height: 1),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: AmountText(
                balance,
                showSymbol: false,
                showDecimals: false,
                color: balance < 0 ? p.expense : p.ink,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Only there when a budget needs attention, and switched off with the
/// alerts preference in Settings.
class _BudgetWarning extends ConsumerWidget {
  const _BudgetWarning();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final enabled = ref.watch(settingsProvider.select((s) => s.budgetAlerts));
    final alerts =
        ref.watch(budgetAlertsProvider).value ?? const <BudgetStatus>[];
    if (!enabled || alerts.isEmpty) return const SizedBox.shrink();

    final first = alerts.first;
    final text = alerts.length > 1
        ? '${alerts.length} budgets need a look'
        : first.isOver
        ? '${first.budget.name} is over its limit'
        : '${first.budget.name} is ${(first.rawProgress * 100).floor()}% used';

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => NotificationsSheet.show(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                const Icon(
                  Icons.error_rounded,
                  size: 22,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.inkSoft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: context.palette.inkSoft,
      ),
    ),
  );
}
