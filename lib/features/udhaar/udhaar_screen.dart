import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/screen_title.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../shell/bottom_nav.dart';
import 'loan_sheet.dart';
import 'person_avatar.dart';
import 'person_screen.dart';

/// Who owes whom, and since when.
class UdhaarScreen extends ConsumerWidget {
  const UdhaarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final people = ref.watch(peopleProvider).value;
    final open = [...?people?.where((l) => l.balance != 0)]
      ..sort((a, b) => a.since!.compareTo(b.since!));
    final settled = [...?people?.where((l) => l.balance == 0)];
    int total(Iterable<PersonLedger> of) =>
        of.fold(0, (sum, l) => sum + l.balance.abs());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              16,
              10,
              16,
              kNavBarScrollPadding,
            ),
            children: [
              Row(
                children: [
                  const Expanded(child: ScreenTitle('Udhaar')),
                  IconButton(
                    onPressed: () => LoanSheet.show(context),
                    tooltip: 'Add udhaar',
                    color: p.accentText,
                    icon: const Icon(Icons.add_rounded, size: 28),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _Total(
                      label: 'You’ll get back',
                      amount: total(open.where((l) => l.balance > 0)),
                      background: AppColors.lime,
                      foreground: AppColors.night,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Total(
                      label: 'You owe',
                      amount: total(open.where((l) => l.balance < 0)),
                      background: p.hero,
                      foreground: Colors.white,
                    ),
                  ),
                ],
              ),
              for (final l in open) ...[
                const SizedBox(height: 10),
                _OpenCard(l),
              ],
              if (people != null && open.isEmpty) ...[
                const SizedBox(height: 44),
                Text(
                  people.isEmpty ? 'Lent or borrowed?' : 'All settled up',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  people.isEmpty
                      ? 'Keep track of who owes whom, without it counting as '
                            'spending.'
                      : 'Nobody owes anybody anything.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: p.inkSoft),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  label: 'Add udhaar',
                  onPressed: () => LoanSheet.show(context),
                ),
              ],
              if (settled.isNotEmpty) ...[
                const SizedBox(height: 26),
                Text('Settled', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 6),
                for (final l in settled) _SettledRow(l),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.label,
    required this.amount,
    required this.background,
    required this.foreground,
  });

  final String label;
  final int amount;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Container(
      height: 128,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15, color: foreground),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(
              amount,
              showDecimals: false,
              color: foreground,
              style: const TextStyle(
                fontSize: 32,
                height: 1,
                fontWeight: FontWeight.w600,
                letterSpacing: -1.3,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _OpenCard extends StatelessWidget {
  const _OpenCard(this.ledger);

  final PersonLedger ledger;

  /// In the middle of a sentence: "today", but "12 Jan".
  static String _since(DateTime date) {
    final day = AppDate.shortRelative(date);
    return day.endsWith('day') ? day.toLowerCase() : day;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = ledger.person.name;
    final theyOwe = ledger.balance > 0;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => PersonScreen.open(context, ledger.person.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PersonAvatar(ledger),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${theyOwe ? 'Owes you' : 'You owe'} since '
                          '${_since(ledger.since!)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: p.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AmountText(
                    ledger.balance.abs(),
                    showSymbol: false,
                    showDecimals: ledger.balance % 100 != 0,
                    color: p.ink,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => LoanSheet.show(
                  context,
                  ledger: ledger,
                  given: !theyOwe,
                  settling: true,
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: p.scaffold,
                  foregroundColor: p.ink,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: Theme.of(context).textTheme.titleSmall,
                ),
                child: Text(
                  theyOwe ? '$name paid me back' : 'I paid $name back',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettledRow extends StatelessWidget {
  const _SettledRow(this.ledger);

  final PersonLedger ledger;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => PersonScreen.open(context, ledger.person.id),
    borderRadius: BorderRadius.circular(18),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PersonAvatar(ledger, size: 44),
          const SizedBox(width: 13),
          Expanded(
            child: Text(
              ledger.person.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.palette.inkSoft),
        ],
      ),
    ),
  );
}
