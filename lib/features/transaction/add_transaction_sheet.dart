import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/app_date.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/art_image.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/models/models.dart';
import '../../providers/providers.dart';
import 'widgets/account_picker.dart';
import 'widgets/amount_keypad.dart';

enum EntryKind {
  spent('Spent'),
  received('Received'),
  moved('Moved');

  const EntryKind(this.label);
  final String label;
}

/// Splits "Dinner #family #work" into the note and its tags.
({String note, List<String> tags}) parseNote(String text) {
  final pattern = RegExp(r'#([^\s#|]+)');
  final tags = {for (final m in pattern.allMatches(text)) m[1]!}.toList();
  final note = text
      .replaceAll(pattern, '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return (note: note, tags: tags);
}

/// Records money spent, received or moved between accounts, or edits an
/// existing transaction. Opened by the lime + in the nav bar.
class AddTransactionSheet extends ConsumerStatefulWidget {
  const AddTransactionSheet({
    super.key,
    this.existing,
    this.kind = EntryKind.spent,
    this.amount = 0,
    this.categoryIcon,
  });

  final Txn? existing;
  final EntryKind kind;

  /// Starting amount in paisa, for a new entry.
  final int amount;

  /// Preselects the first category with this icon, for a new entry.
  final String? categoryIcon;

  static Future<void> show(
    BuildContext context, {
    Txn? existing,
    EntryKind kind = EntryKind.spent,
    int amount = 0,
    String? categoryIcon,
  }) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AddTransactionSheet(
      existing: existing,
      kind: kind,
      amount: amount,
      categoryIcon: categoryIcon,
    ),
  );

  @override
  ConsumerState<AddTransactionSheet> createState() =>
      _AddTransactionSheetState();
}

class _AddTransactionSheetState extends ConsumerState<AddTransactionSheet> {
  late EntryKind _kind;
  late DateTime _date;
  late String _input;
  late final TextEditingController _note;
  final _noteFocus = FocusNode();

  String? _categoryId;
  String? _accountId;
  String? _toAccountId;
  bool _saving = false;

  /// What the amount and note started as, to tell whether anything would be
  /// lost by closing.
  late final (String, String) _initial;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _kind = e == null
        ? widget.kind
        : e.type.isIncome
        ? EntryKind.received
        : EntryKind.spent;
    _date = e?.date ?? DateTime.now();
    _categoryId = e?.categoryId;
    _accountId = e?.accountId;
    _note = TextEditingController(
      text: e == null
          ? ''
          : [e.note, ...e.tags.map((t) => '#$t')].join(' ').trim(),
    );
    final amount = e?.amount ?? widget.amount;
    _input = amount % 100 == 0
        ? '${amount ~/ 100}'
        : (amount / 100).toStringAsFixed(2);
    _initial = (_input, _note.text);
  }

  @override
  void dispose() {
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  TxType get _type =>
      _kind == EntryKind.received ? TxType.income : TxType.expense;
  bool get _isMove => _kind == EntryKind.moved;
  bool get _isEdit => widget.existing != null;
  int get _paisa => Money.parse(_input) ?? 0;
  bool get _dirty => _initial != (_input, _note.text);

  // ------------------------------------------------------------------ keypad

  void _digit(String d) {
    setState(() {
      if (_input == '0') {
        _input = d;
      } else {
        final dot = _input.indexOf('.');
        // Never allow more than two decimal places.
        if (dot != -1 && _input.length - dot > 2) return;
        if (_input.replaceAll('.', '').length >= 11) return;
        _input += d;
      }
    });
  }

  void _decimal() {
    if (_input.contains('.')) return;
    setState(() => _input += '.');
  }

  void _backspace() {
    setState(() {
      _input = _input.length <= 1
          ? '0'
          : _input.substring(0, _input.length - 1);
      if (_input.endsWith('.')) _input = _input.substring(0, _input.length - 1);
    });
  }

  // ----------------------------------------------------------------- pickers

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: true,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      ),
    );
  }

  Future<void> _pickAccount({
    required String title,
    required String? selected,
    required ValueChanged<String> onPicked,
  }) async {
    final id = await AccountPicker.show(
      context,
      title: title,
      selectedId: selected,
    );
    if (id != null) setState(() => onPicked(id));
  }

  // ----------------------------------------------------------- close and save

  /// A way out that does not throw away what someone just typed unasked.
  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: Text(_isEdit ? 'Discard your changes?' : 'Discard this entry?'),
        content: const Text('What you have entered will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Discard',
              style: TextStyle(color: ctx.palette.expense),
            ),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  Future<void> _close() async {
    if (await _confirmDiscard() && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final actions = ref.read(actionsProvider);
    final day = ref.read(homeDayProvider.notifier);
    final overlay = Overlay.of(context, rootOverlay: true);
    final amount = _paisa;
    final (:note, :tags) = parseNote(_note.text);
    final existing = widget.existing;

    final Future<void> Function() undo;
    if (_isMove) {
      final id = await actions.addTransfer(
        amount: amount,
        fromAccountId: _accountId!,
        toAccountId: _toAccountId!,
        date: _date,
        note: _note.text.trim(),
      );
      undo = () => actions.deleteTransfer(id);
    } else if (existing != null) {
      await actions.updateTransaction(
        existing.copyWith(
          amount: amount,
          type: _type,
          categoryId: _categoryId,
          accountId: _accountId,
          date: _date,
          note: note,
          tags: tags,
        ),
      );
      undo = () => actions.updateTransaction(existing);
    } else {
      final id = await actions.addTransaction(
        amount: amount,
        type: _type,
        categoryId: _categoryId!,
        accountId: _accountId!,
        date: _date,
        note: note,
        tags: tags,
      );
      undo = () => actions.deleteTransaction(id);
    }

    HapticFeedback.mediumImpact();
    day.select(_date);
    if (mounted) Navigator.of(context).pop();
    UndoToast.show(overlay, 'Saved ${Money.tidy(amount)}', onUndo: undo);
  }

  // ------------------------------------------------------------------- build

  /// What saving this would mean, in a few words under the amount.
  String _effect(Map<String, Account> accounts) {
    final account = accounts[_accountId]?.name ?? '';
    if (_isMove) return 'Moving money isn’t spending';
    if (_kind == EntryKind.received) return 'Goes into $account';

    final today = ref.watch(todayProvider);
    if (!AppDate.sameDay(_date, today)) {
      return _date.isAfter(today)
          ? 'Set aside for ${AppDate.dayMonth(_date)}'
          : 'Counts towards ${AppDate.dayMonth(_date)}';
    }
    final safe = ref.watch(homeProvider).value?.outlook.safeToday;
    if (safe == null) return 'Comes out of $account';
    final e = widget.existing;
    // Editing today's own entry: its old amount is already in the total.
    final counted =
        e != null && e.type.isExpense && AppDate.sameDay(e.date, today)
        ? e.amount
        : 0;
    final after = safe + counted - _paisa;
    return after >= 0
        ? 'Leaves ${ref.rupees(after)} for today'
        : '${ref.rupees(-after)} over what’s safe today';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final categories = ref.watch(categoriesProvider(_type)).value ?? const [];
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final byId = {for (final a in accounts) a.id: a};

    // Default the pickers once the data arrives.
    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = categories
          .firstWhere(
            (c) => c.iconName == widget.categoryIcon,
            orElse: () => categories.first,
          )
          .id;
    }
    if (_accountId == null && accounts.isNotEmpty) {
      _accountId = accounts.first.id;
    }
    if (_toAccountId == null || _toAccountId == _accountId) {
      _toAccountId = accounts.where((a) => a.id != _accountId).firstOrNull?.id;
    }

    final needsSecondAccount = _isMove && accounts.length < 2;
    final ready =
        _accountId != null &&
        (_isMove ? _toAccountId != null : _categoryId != null);
    final canSave = _paisa > 0 && ready && !_saving;
    // The phone's own keyboard is up for the note: two keypads at once would
    // push the save button off the screen.
    final typingNote = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Container(
        decoration: BoxDecoration(
          color: p.scaffold,
          borderRadius: AppRadii.sheetTop,
        ),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: _KindTabs(
                        // An existing transaction cannot become a move: they
                        // are stored apart.
                        kinds: [
                          for (final k in EntryKind.values)
                            if (!_isEdit || k != EntryKind.moved) k,
                        ],
                        selected: _kind,
                        onSelect: (k) => setState(() {
                          _kind = k;
                          _categoryId = null;
                        }),
                      ),
                    ),
                    IconButton(
                      onPressed: _close,
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      color: p.ink,
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    children: [
                      _AmountDisplay(input: _input),
                      const SizedBox(height: 4),
                      Text(
                        needsSecondAccount
                            ? 'Add a second account in Settings first'
                            : _effect(byId),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: p.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!_isMove) ...[
                        _CategoryStrip(
                          key: ValueKey(_kind),
                          categories: categories,
                          selectedId: _categoryId,
                          onSelect: (id) => setState(() => _categoryId = id),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: PickerChip(
                              label: switch (_kind) {
                                EntryKind.spent => 'Paid with',
                                EntryKind.received => 'Into',
                                EntryKind.moved => 'From',
                              },
                              value: byId[_accountId]?.name ?? '',
                              onTap: () => _pickAccount(
                                title: switch (_kind) {
                                  EntryKind.spent => 'Paid with',
                                  EntryKind.received => 'Goes into',
                                  EntryKind.moved => 'Move from',
                                },
                                selected: _accountId,
                                onPicked: (id) {
                                  // Choosing the other side swaps the two.
                                  if (id == _toAccountId) {
                                    _toAccountId = _accountId;
                                  }
                                  _accountId = id;
                                },
                              ),
                            ),
                          ),
                          if (_isMove && !needsSecondAccount) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: PickerChip(
                                label: 'To',
                                value: byId[_toAccountId]?.name ?? '',
                                onTap: () => _pickAccount(
                                  title: 'Move to',
                                  selected: _toAccountId,
                                  onPicked: (id) {
                                    if (id == _accountId) {
                                      _accountId = _toAccountId;
                                    }
                                    _toAccountId = id;
                                  },
                                ),
                              ),
                            ),
                          ],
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
                      const SizedBox(height: 8),
                      TextField(
                        controller: _note,
                        focusNode: _noteFocus,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.done,
                        // Closing depends on whether there is unsaved text.
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: p.surface,
                          hintText: _isMove
                              ? 'Add a note'
                              : 'Add a note or #tag',
                          hintStyle: TextStyle(color: p.inkFaint),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (!typingNote)
                        AmountKeypad(
                          onDigit: _digit,
                          onDecimal: _decimal,
                          onBackspace: _backspace,
                          onClear: () => setState(() => _input = '0'),
                        ),
                    ],
                  ),
                ),
              ),

              // Pinned: the save action must never scroll out of reach.
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: canSave ? _save : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: p.track,
                    disabledForegroundColor: p.inkSoft,
                    minimumSize: const Size.fromHeight(58),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                    textStyle: Theme.of(context).textTheme.titleMedium,
                  ),
                  child: Text(
                    _paisa == 0
                        ? 'Enter an amount'
                        : 'Save ${Money.tidy(_paisa)}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KindTabs extends StatelessWidget {
  const _KindTabs({
    required this.kinds,
    required this.selected,
    required this.onSelect,
  });

  final List<EntryKind> kinds;
  final EntryKind selected;
  final ValueChanged<EntryKind> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.track,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          for (final k in kinds)
            Expanded(
              child: Semantics(
                button: true,
                selected: k == selected,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(k),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: k == selected
                          ? p.surface
                          : p.surface.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      k.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: k == selected ? p.ink : p.inkSoft,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AmountDisplay extends StatelessWidget {
  const _AmountDisplay({required this.input});

  final String input;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final dot = input.indexOf('.');
    final whole = dot == -1 ? input : input.substring(0, dot);
    final fraction = dot == -1 ? '' : input.substring(dot);

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: kCurrencySymbol,
              style: TextStyle(
                fontSize: 28,
                letterSpacing: -0.5,
                color: p.inkSoft,
              ),
            ),
            TextSpan(text: Money.groupDigits(whole)),
            TextSpan(
              text: fraction,
              style: TextStyle(color: p.inkSoft),
            ),
          ],
        ),
        style: const TextStyle(
          fontSize: 60,
          height: 1.05,
          fontWeight: FontWeight.w600,
          letterSpacing: -3,
        ),
      ),
    );
  }
}

class _CategoryStrip extends StatefulWidget {
  const _CategoryStrip({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelect,
  });

  final List<Category> categories;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  @override
  State<_CategoryStrip> createState() => _CategoryStripState();
}

class _CategoryStripState extends State<_CategoryStrip> {
  final _scroll = ScrollController();
  bool _placed = false;

  static const _width = 96.0;
  static const _gap = 8.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings a preselected category into view the first time the list is laid
  /// out; after that the strip only moves when it is dragged.
  void _revealSelected() {
    if (_placed || widget.categories.isEmpty) return;
    _placed = true;
    final i = widget.categories.indexWhere((c) => c.id == widget.selectedId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (i <= 0 || !_scroll.hasClients) return;
      final target = i * (_width + _gap) - _width;
      _scroll.jumpTo(target.clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    _revealSelected();
    return SizedBox(
      height: 98,
      child: ListView.separated(
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: widget.categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, i) {
          final c = widget.categories[i];
          final selected = c.id == widget.selectedId;
          return Semantics(
            button: true,
            selected: selected,
            child: GestureDetector(
              onTap: () => widget.onSelect(c.id),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: _width,
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    width: 2,
                    color: selected
                        ? p.accentText
                        : p.accentText.withValues(alpha: 0),
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: FittedBox(
                        child: ArtImage(
                          iconName: c.iconName,
                          color: c.color,
                          size: 54,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
