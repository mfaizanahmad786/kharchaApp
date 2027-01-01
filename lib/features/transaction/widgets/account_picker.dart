import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/widgets/amount_text.dart';
import '../../../providers/providers.dart';

/// A small labelled value that opens a picker.
class PickerChip extends StatelessWidget {
  const PickerChip({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: p.inkSoft,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 18, color: p.inkSoft),
            ],
          ),
        ),
      ),
    );
  }
}

class AccountPicker extends ConsumerWidget {
  const AccountPicker({
    super.key,
    required this.title,
    required this.selectedId,
    this.noneLabel,
  });

  final String title;
  final String? selectedId;

  /// Offers a last choice that is no account at all.
  final String? noneLabel;

  /// What choosing [noneLabel] returns.
  static const none = '';

  /// The chosen account's id, or null if the sheet was dismissed.
  static Future<String?> show(
    BuildContext context, {
    required String title,
    required String? selectedId,
    String? noneLabel,
  }) => showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => AccountPicker(
      title: title,
      selectedId: selectedId,
      noneLabel: noneLabel,
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final accounts = ref.watch(accountsProvider).value ?? const [];
    final balances = ref.watch(homeProvider).value?.balances ?? const {};

    return Container(
      decoration: BoxDecoration(
        color: p.scaffold,
        borderRadius: AppRadii.sheetTop,
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final (id, name) in [
              for (final a in accounts) (a.id, a.name),
              if (noneLabel != null) (none, noneLabel!),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                    minTileHeight: 62,
                    title: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: id == none
                        ? null
                        : AmountText(
                            balances[id] ?? 0,
                            showDecimals: false,
                            color: p.inkSoft,
                            style: const TextStyle(fontSize: 14),
                          ),
                    trailing: id == selectedId
                        ? Icon(Icons.check_rounded, color: p.accentText)
                        : null,
                    selected: id == selectedId,
                    onTap: () => Navigator.of(context).pop(id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
