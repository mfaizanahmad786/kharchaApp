import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../theme/app_colors.dart';
import '../theme/app_fonts.dart';
import '../theme/app_palette.dart';

/// A message across the top of the screen, with an Undo button for anything
/// that can be undone. It sits at the
/// top so it never covers the nav bar or the button that was just pressed.
abstract final class UndoToast {
  static OverlayEntry? _entry;
  static const _visibleFor = Duration(seconds: 6);

  /// Takes away whatever is showing.
  static void dismiss() {
    _entry?.remove();
    _entry = null;
  }

  static void show(
    OverlayState overlay,
    String message, {
    Future<void> Function()? onUndo,
  }) {
    dismiss();
    late final OverlayEntry entry;
    void close() {
      if (_entry != entry) return;
      entry.remove();
      _entry = null;
    }

    entry = OverlayEntry(
      builder: (_) => _Toast(
        message: message,
        onClose: close,
        onUndo: onUndo == null
            ? null
            : () {
                close();
                onUndo();
              },
      ),
    );
    _entry = entry;
    overlay.insert(entry);
  }
}

class _Toast extends StatefulWidget {
  const _Toast({
    required this.message,
    required this.onClose,
    required this.onUndo,
  });

  final String message;
  final VoidCallback onClose;
  final VoidCallback? onUndo;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(UndoToast._visibleFor, widget.onClose);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.onUndo == null
          ? widget.message
          : '${widget.message}. Undo available.',
      TextDirection.ltr,
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Positioned(
      left: 16,
      right: 16,
      top: MediaQuery.viewPaddingOf(context).top + 8,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (t - 1) * 24),
            child: child,
          ),
        ),
        child: Material(
          color: context.palette.isDark
              ? context.palette.surfaceMuted
              : Colors.white,
          borderRadius: BorderRadius.circular(22),
          elevation: 12,
          shadowColor: const Color(0x660B0D17),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              widget.onUndo == null ? 17 : 7,
              7,
              widget.onUndo == null ? 17 : 7,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: context.palette.ink,
                    ),
                  ),
                ),
                if (widget.onUndo != null)
                  TextButton(
                    onPressed: widget.onUndo,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.lime,
                      foregroundColor: AppColors.night,
                      minimumSize: const Size(72, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: AppFonts.family,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Undo'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
