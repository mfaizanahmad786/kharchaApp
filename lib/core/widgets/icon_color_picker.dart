import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_art.dart';
import '../theme/app_icons.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';
import 'art_image.dart';
import 'buttons.dart';

/// Horizontal icon strip used by the goal and budget editors.
class IconPickerRow extends StatelessWidget {
  const IconPickerRow({
    super.key,
    required this.selected,
    required this.color,
    required this.onSelect,
  });

  final String selected;
  final Color color;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Several names share a drawing; offer each picture once.
    final seen = {?AppArt.assetFor(selected)};
    final names = [
      for (final n in AppIcons.names)
        if (n == selected ||
            AppArt.assetFor(n) == null ||
            seen.add(AppArt.assetFor(n)!))
          n,
    ];
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: names.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final name = names[i];
          final isSelected = name == selected;
          return GestureDetector(
            onTap: () => onSelect(name),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  width: 2,
                  color: isSelected
                      ? p.accentText
                      : p.accentText.withValues(alpha: 0),
                ),
              ),
              child: ArtImage(iconName: name, color: color, size: 40),
            ),
          );
        },
      ),
    );
  }
}

/// Swatches from the chart palette.
class ColorPickerRow extends StatelessWidget {
  const ColorPickerRow({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        for (final c in AppColors.chartPalette) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => onSelect(c.toARGB32()),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: c.toARGB32() == selected
                        ? p.ink
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
                child: c.toARGB32() == selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: Colors.white,
                      )
                    : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The heading over a field in an editor.
class EditorLabel extends StatelessWidget {
  const EditorLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: context.palette.inkSoft,
      ),
    ),
  );
}

/// One choice of several in an editor.
class EditorChoice extends StatelessWidget {
  const EditorChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      backgroundColor: p.surface,
      selectedColor: p.accent,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      labelStyle: TextStyle(
        fontFamily: AppFonts.family,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : p.ink,
      ),
    );
  }
}

/// Labelled text field used across the editors.
class EditorField extends StatelessWidget {
  const EditorField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.prefix,
    this.textCapitalization = TextCapitalization.sentences,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final String? prefix;
  final TextCapitalization textCapitalization;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: p.inkSoft,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: p.softShadow,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            textCapitalization: textCapitalization,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: hint,
              // Shows the prefix before the field is tapped, not only after.
              floatingLabelBehavior: FloatingLabelBehavior.always,
              prefixText: prefix,
              prefixStyle: TextStyle(
                fontFamily: AppFonts.family,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: p.inkFaint,
              ),
              hintStyle: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: p.inkFaint,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared chrome for the bottom-sheet editors: grabber, title, save button.
class EditorSheetShell extends StatelessWidget {
  const EditorSheetShell({
    super.key,
    required this.title,
    required this.children,
    required this.onSave,
    this.saveLabel = 'Save',
    this.onDelete,
    this.error,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onSave;
  final String saveLabel;
  final VoidCallback? onDelete;

  /// Why saving did not work. Shown by the button, because a snack bar would
  /// open behind the sheet.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.scaffold,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.track,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
              child: Row(
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  if (onDelete != null)
                    IconButton(
                      onPressed: onDelete,
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline_rounded),
                      color: p.expense,
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    color: p.inkSoft,
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Column(
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: p.expense,
                          ),
                        ),
                      ),
                    ),
                  PrimaryButton(label: saveLabel, onPressed: onSave),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
