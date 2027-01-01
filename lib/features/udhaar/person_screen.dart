import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_palette.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/text_prompt_dialog.dart';
import '../../data/models/entry.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../activity/entry_tile.dart';
import '../shell/bottom_nav.dart';
import 'loan_sheet.dart';
import 'person_avatar.dart';

enum _MenuItem { rename, delete }

/// Everything that has passed between the user and one person.
class PersonScreen extends ConsumerWidget {
  const PersonScreen({super.key, required this.personId});

  final String personId;

  static Future<void> open(BuildContext context, String personId) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PersonScreen(personId: personId)),
      );

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    Person person,
  ) async {
    final name = await TextPromptDialog.show(
      context,
      title: 'Name',
      initialText: person.name,
      textCapitalization: TextCapitalization.words,
    );
    if (name == null || name.isEmpty) return;
    await ref
        .read(actionsProvider)
        .upsertPerson(
          Person(id: person.id, name: name, createdAt: person.createdAt),
        );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    PersonLedger ledger,
  ) async {
    final sure = await confirm(
      context,
      title: 'Delete ${ledger.person.name}?',
      body:
          '${ledger.balance == 0 ? 'Their' : 'What is owed and their'} history '
          'is forgotten. Your account balances stay as they are. This cannot '
          'be undone.',
      confirmLabel: 'Delete',
    );
    if (!sure || !context.mounted) return;
    Navigator.of(context).pop();
    await ref.read(actionsProvider).deletePerson(ledger.person.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final ledger = ref
        .watch(peopleProvider)
        .value
        ?.where((l) => l.person.id == personId)
        .firstOrNull;
    final accounts = {
      for (final a in ref.watch(accountsProvider).value ?? const <Account>[])
        a.id: a,
    };
    if (ledger == null) return Scaffold(backgroundColor: p.scaffold);

    return Scaffold(
      backgroundColor: p.scaffold,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, kNavBarScrollPadding),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Back',
                  color: p.ink,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                PopupMenuButton<_MenuItem>(
                  tooltip: 'Options',
                  iconColor: p.ink,
                  icon: const Icon(Icons.more_horiz_rounded),
                  onSelected: (item) => switch (item) {
                    _MenuItem.rename => _rename(context, ref, ledger.person),
                    _MenuItem.delete => _delete(context, ref, ledger),
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: _MenuItem.rename,
                      child: Text('Rename'),
                    ),
                    PopupMenuItem(
                      value: _MenuItem.delete,
                      child: Text('Delete'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Center(child: PersonAvatar(ledger, size: 88)),
            const SizedBox(height: 14),
            Text(
              switch (ledger.balance) {
                > 0 => '${ledger.person.name} owes you',
                < 0 => 'You owe ${ledger.person.name}',
                _ => 'Settled up with ${ledger.person.name}',
              },
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: p.inkSoft),
            ),
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AmountText(
                  ledger.balance.abs(),
                  showDecimals: ledger.balance % 100 != 0,
                  style: Theme.of(context).textTheme.displayLarge,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: 'I gave',
                    onPressed: () => LoanSheet.show(context, ledger: ledger),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PrimaryButton(
                    label: 'I got',
                    background: p.surface,
                    foreground: p.ink,
                    onPressed: () =>
                        LoanSheet.show(context, ledger: ledger, given: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (ledger.loans.isNotEmpty)
              Text('History', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            for (final l in ledger.loans)
              EntryTile(
                LoanEntry(
                  l,
                  person: ledger.person,
                  account: accounts[l.accountId],
                ),
                showDate: true,
              ),
          ],
        ),
      ),
    );
  }
}
