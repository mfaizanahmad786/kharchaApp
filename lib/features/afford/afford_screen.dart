import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/amount_text.dart';
import '../../data/models/month_outlook.dart';
import '../../providers/providers.dart';
import '../plan/edit_budget_sheet.dart';
import '../transaction/add_transaction_sheet.dart';

/// Type a price, get a plain answer from this month's budget. The background
/// carries the verdict too, so the screen is the same in both appearances.
class AffordScreen extends ConsumerStatefulWidget {
  const AffordScreen({super.key});

  /// On the root navigator: the question takes the whole screen.
  static Future<void> open(BuildContext context) => Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute(builder: (_) => const AffordScreen()));

  @override
  ConsumerState<AffordScreen> createState() => _AffordScreenState();
}

class _AffordScreenState extends ConsumerState<AffordScreen> {
  final _price = TextEditingController();

  static const _examples = [100000, 500000, 2500000];

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  int get _paisa => Money.parse(_price.text) ?? 0;

  void _set(int paisa) {
    final text = Money.whole(paisa);
    setState(
      () => _price.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  /// Regroups the digits after every keystroke; clearing the field empties it.
  void _typed(String text) {
    final paisa = Money.parse(text) ?? 0;
    paisa == 0 ? setState(_price.clear) : _set(paisa);
  }

  void _bought() {
    final navigator = Navigator.of(context);
    final amount = _paisa;
    navigator.pop();
    AddTransactionSheet.show(
      navigator.context,
      amount: amount,
      categoryIcon: 'shopping',
    );
  }

  @override
  Widget build(BuildContext context) {
    final outlook = ref.watch(homeProvider).value?.outlook;
    final price = _paisa;
    final verdict = price == 0 ? null : outlook?.verdictFor(price);
    final noBudget = outlook != null && outlook.budget == null;

    final background = switch (verdict) {
      Verdict.easy => const Color(0xFFC9F5DC),
      Verdict.tight || null => const Color(0xFFDFE1FF),
      Verdict.no => const Color(0xFFFFD9CC),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.night),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              children: [
                Row(
                  children: [
                    IconButton.filled(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Back',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.night,
                        fixedSize: const Size.square(48),
                      ),
                      icon: const Icon(Icons.chevron_left_rounded, size: 28),
                    ),
                    const Expanded(
                      child: Text(
                        'Can I afford it?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
                const SizedBox(height: 22),
                const Text(
                  'What does it cost?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                _PriceField(controller: _price, onChanged: _typed),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final v in _examples) ...[
                      if (v != _examples.first) const SizedBox(width: 8),
                      Expanded(
                        child: TextButton(
                          onPressed: () => _set(v),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.6,
                            ),
                            foregroundColor: AppColors.night,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: Text(Money.whole(v)),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 28),
                if (outlook != null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      noBudget ? 'Set a budget first' : _headline(verdict),
                      style: const TextStyle(
                        fontSize: 42,
                        height: 1.05,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    noBudget
                        ? 'Kharcha needs to know what you want to spend in a '
                              'month. Choose “All spending” when you make it.'
                        : _reason(outlook, price, verdict),
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                if (noBudget)
                  _DarkButton(
                    label: 'Set a monthly budget',
                    onTap: () => EditBudgetSheet.show(context),
                  )
                else if (verdict != null) ...[
                  _DayBars(
                    now: outlook!.perDayAfter(0)!,
                    after: outlook.perDayAfter(price)!,
                  ),
                  const SizedBox(height: 24),
                  _DarkButton(label: 'I bought it', onTap: _bought),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.night,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    child: const Text('Not now'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _headline(Verdict? v) => switch (v) {
    null => 'Type a price',
    Verdict.easy => 'Yes, easily',
    Verdict.tight => 'Yes, if you slow down a little',
    Verdict.no => 'Not this month',
  };

  String _reason(MonthOutlook o, int price, Verdict? v) {
    switch (v) {
      case null:
        return 'Kharcha checks it against what’s left of your monthly budget.';
      case Verdict.easy:
        return 'It fits inside what’s safe to spend today.';
      case Verdict.tight:
        final after = o.perDayAfter(price)!;
        return o.daysLeft == 1
            ? 'It leaves ${ref.rupees(o.left! - price)} for the rest of today.'
            : 'You’d have ${ref.rupees(after)} a day for the next '
                  '${o.daysLeft} days.';
      case Verdict.no:
        final left = o.left!;
        return left <= 0
            ? 'This month’s budget is already used up.'
            : 'It’s ${ref.rupees(price - left)} more than you have left.';
    }
  }
}

class _PriceField extends StatelessWidget {
  const _PriceField({required this.controller, required this.onChanged});

  final TextEditingController controller;

  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 32,
      fontWeight: FontWeight.w600,
      letterSpacing: -1,
      color: AppColors.night,
    );
    return TextField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(8),
      ],
      onChanged: onChanged,
      style: style,
      cursorColor: AppColors.brand,
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white,
        hintText: '0',
        hintStyle: style.copyWith(color: const Color(0xFF9398AD)),
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 20, right: 8),
          child: Text(
            'Rs',
            style: style.copyWith(color: const Color(0xFF5F6377)),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(),
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _DayBars extends ConsumerWidget {
  const _DayBars({required this.now, required this.after});

  final int now;
  final int after;

  static const _tallest = 120.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = now == 0 ? 0.0 : after / now;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        _bar(ref, now, 'a day now', 1, AppColors.night),
        const SizedBox(width: 12),
        _bar(ref, after, 'a day after', share, AppColors.brand),
      ],
    );
  }

  Widget _bar(
    WidgetRef ref,
    int amount,
    String label,
    double share,
    Color color,
  ) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            ref.rupees(amount, symbol: false),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 14)),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          height: (share * _tallest).clamp(6, _tallest),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ],
    ),
  );
}

class _DarkButton extends StatelessWidget {
  const _DarkButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onTap,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.night,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(60),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      textStyle: Theme.of(context).textTheme.titleMedium,
    ),
    child: Text(label),
  );
}
