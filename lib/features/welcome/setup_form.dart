import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_palette.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/buttons.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../core/widgets/screen_title.dart';
import '../../providers/providers.dart';

/// Just enough for Home to have something true to say. Every field can be
/// left empty and filled in later.
class SetupForm extends ConsumerStatefulWidget {
  const SetupForm({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<SetupForm> createState() => _SetupFormState();
}

class _SetupFormState extends ConsumerState<SetupForm> {
  late final _name = TextEditingController(
    text: ref.read(settingsProvider).userName,
  );
  final _cash = TextEditingController();
  final _bank = TextEditingController();
  final _budget = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _cash.dispose();
    _bank.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    FocusManager.instance.primaryFocus?.unfocus();
    final settings = ref.read(settingsProvider.notifier);
    await ref
        .read(actionsProvider)
        .setUp(
          cash: Money.parse(_cash.text) ?? 0,
          bank: Money.parse(_bank.text),
          monthlyBudget: Money.parse(_budget.text) ?? 0,
        );
    await settings.setUserName(_name.text.trim());
    await settings.setOnboarded(true);
  }

  Widget _amount(String label, TextEditingController controller) => EditorField(
    label: label,
    controller: controller,
    hint: '0',
    prefix: kCurrencySymbol,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.scaffold,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        onPressed: widget.onBack,
                        tooltip: 'Back',
                        color: p.ink,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                    const ScreenTitle('Where you are now'),
                    const SizedBox(height: 6),
                    Text(
                      'Rough figures are fine. Skip anything you like, and '
                      'change it later.',
                      style: TextStyle(fontSize: 16, color: p.inkSoft),
                    ),
                    const SizedBox(height: 24),
                    EditorField(
                      label: 'Your name',
                      controller: _name,
                      hint: 'Name',
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(child: _amount('Cash you have', _cash)),
                        const SizedBox(width: 10),
                        Expanded(child: _amount('In the bank', _bank)),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _amount('To spend each month', _budget),
                    const SizedBox(height: 8),
                    Text(
                      'Count everything, bills too. Kharcha divides it into '
                      'what’s safe to spend each day.',
                      style: TextStyle(fontSize: 14, color: p.inkSoft),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: PrimaryButton(
                  label: 'Start using Kharcha',
                  onPressed: _saving ? null : _finish,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
