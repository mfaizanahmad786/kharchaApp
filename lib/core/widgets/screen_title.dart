import 'package:flutter/material.dart';

/// The large name at the top of a screen.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        maxLines: 1,
        style: const TextStyle(
          fontSize: 46,
          height: 1.1,
          fontWeight: FontWeight.w600,
          letterSpacing: -2,
        ),
      ),
    ),
  );
}
