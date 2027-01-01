import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/app_date.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../core/widgets/pills.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import '../transaction/widgets/account_picker.dart';

/// Records money given to someone or received from them.
class LoanSheet extends ConsumerStatefulWidget {
  const LoanSheet({
    super.key,
    this.ledger,
    this.given = true,
    this.settling = false,
  });

  /// Null to ask who.
  final PersonLedger? ledger;
  final bool given;

  /// Starts from the whole amount owed, which can be lowered for a part
  /// payment.
  final bool settling;

  static Future<void> show(
    BuildContext context, {
    PersonLedger? ledger,
    bool given = true,
    bool settling = false,
  }) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => LoanSheet(ledger: ledger, given: given, settling: settling),
  );

  @override
  ConsumerState<LoanSheet> createState() => _LoanSheetState();
}

class _LoanSheetState extends ConsumerState<LoanSheet> {
  final _name = TextEditingController();
  final _note = TextEditingController();
  late final TextEditingController _amount;
  late bool _given = widget.given;
  late DateTime _date = ref.read(todayProvider);

  /// Null until chosen, [AccountPicker.none] for no account.
  late String? _accountId = widget.ledger?.loans
      .map((l) => l.accountId)
      .nonNulls
      .firstOrNull;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final owed = widget.settling ? widget.ledger!.balance.abs() : 0;
    _amount = TextEditingController(
      text: owed == 0
          ? ''
          : Money.format(owed, symbol: false, decimals: owed % 100 != 0),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = ref.read(todayProvider);
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: true,
      initialDate: _date,
      firstDate: DateTime(today.year - 20),
      lastDate: today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save(List<PersonLedger> people, String accountId) async {
    if (_saving) return;
    final name = _name.text.trim();
    final amount = Money.parse(_amount.text) ?? 0;
    if (widget.ledger == null && name.isEmpty) {
      return setState(() => _error = 'Who is it with?');
    }
    if (amount <= 0) return setState(() => _error = 'Enter an amount.');

    _saving = true;
    final actions = ref.read(actionsProvider);
    final overlay = Overlay.of(context, rootOverlay: true);
    final now = DateTime.now();
    final known =
        widget.ledger?.person ??
        people
            .map((l) => l.person)
            .where((p) => p.name.toLowerCase() == name.toLowerCase())
            .firstOrNull;
    final person =
        known ?? Person(id: actions.repo.newId(), name: name, createdAt: now);
    Navigator.of(context).pop();

    final id = await actions.addLoan(
      person: person,
      amount: _given ? amount : -amount,
      // Today keeps its time, so the newest thing is first in the list.
      date: AppDate.sameDay(_date, now) ? now : _date,
      accountId: accountId == AccountPicker.none ? null : accountId,
      note: _note.text.trim(),
    );
    UndoToast.show(
      overlay,
      _given ? 'Gave ${person.name}' : 'Got from ${person.name}',
      onUndo: () async {
        await actions.deleteLoan(id);
        if (known == null) await actions.deletePerson(person.id);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(peopleProvider).value ?? const <PersonLedger>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account = _accountId == AccountPicker.none
        ? null
        : accounts.where((a) => a.id == _accountId).firstOrNull ??
              accounts.firstOrNull;
    final ledger = widget.ledger;
    final name = ledger?.person.name;

    return EditorSheetShell(
      title: !widget.settling
          ? name ?? 'New udhaar'
          : _given
          ? 'Pay $name back'
          : '$name paid me back',
      onSave: () => _save(people, account?.id ?? AccountPicker.none),
      error: _error,
      children: [
        if (!widget.settling) ...[
          SegmentedToggle(
            labels: const ['I gave', 'I got'],
            index: _given ? 0 : 1,
            onChanged: (i) => setState(() => _given = i == 0),
          ),
          const SizedBox(height: 18),
        ],
        if (ledger == null) ...[
          EditorField(
            label: _given ? 'To' : 'From',
            controller: _name,
            hint: 'Name',
            textCapitalization: TextCapitalization.words,
          ),
          if (people.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ListenableBuilder(
                listenable: _name,
                builder: (context, _) => Wrap(
                  spacing: 8,
                  children: [
                    for (final l in people)
                      EditorChoice(
                        label: l.person.name,
                        selected: _name.text.trim() == l.person.name,
                        onTap: () => _name.text = l.person.name,
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 18),
        ],
        EditorField(
          label: 'Amount',
          controller: _amount,
          hint: '0',
          prefix: kCurrencySymbol,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: PickerChip(
                label: _given ? 'Came out of' : 'Went into',
                value: account?.name ?? 'No account',
                onTap: () async {
                  final id = await AccountPicker.show(
                    context,
                    title: _given ? 'Came out of' : 'Went into',
                    selectedId: account?.id ?? AccountPicker.none,
                    noneLabel: 'No account',
                  );
                  if (id != null) setState(() => _accountId = id);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PickerChip(
                label: 'When',
                value: AppDate.shortRelative(_date),
                onTap: _pickDate,
              ),
            ),
          ],
        ),
        if (account == null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Only the debt is recorded. Use this for udhaar from before you '
              'started Kharcha.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        const SizedBox(height: 18),
        EditorField(label: 'Note', controller: _note, hint: 'Optional'),
      ],
    );
  }
}
