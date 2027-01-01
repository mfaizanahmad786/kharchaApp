import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/art_image.dart';
import '../../core/widgets/buttons.dart';
import '../../providers/providers.dart';
import '../settings/backup_actions.dart';
import 'setup_form.dart';

/// The first thing on a new phone: what the app is for, then a short form or
/// a backup to start from.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _settingUp = false;

  Future<void> _restore() async {
    final settings = ref.read(settingsProvider.notifier);
    if (await restoreBackup(context, ref, overNothing: true)) {
      await settings.setOnboarded(true);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_settingUp,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => _settingUp = false);
    },
    child: AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      child: _settingUp
          ? SetupForm(onBack: () => setState(() => _settingUp = false))
          : _Cover(
              onStart: () => setState(() => _settingUp = true),
              onRestore: _restore,
            ),
    ),
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.onStart, required this.onRestore});

  final VoidCallback onStart;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
    ),
    child: Scaffold(
      backgroundColor: AppColors.night,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kharcha',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  SizedBox(height: 24),
                  Text(
                    'Know what’s safe to spend',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 50,
                      height: 1.02,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -2.2,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const Expanded(child: _Pile()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                children: [
                  PrimaryButton(
                    label: 'Get started',
                    background: AppColors.lime,
                    foreground: AppColors.night,
                    onPressed: onStart,
                  ),
                  TextButton(
                    onPressed: onRestore,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('I have a backup'),
                  ),
                  const Text(
                    'No account needed. It all stays on this phone.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.onNightSoft,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What money goes on, in a heap that drops in one piece after another.
class _Pile extends StatelessWidget {
  const _Pile();

  /// Name, then centre and size as fractions of a square.
  static const _things = [
    ('groceries', Offset(0.22, 0.26), 0.58),
    ('savings', Offset(0.78, 0.22), 0.50),
    ('transport', Offset(0.72, 0.68), 0.62),
    ('cafe', Offset(0.25, 0.77), 0.44),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Tall enough to fill the gap, without running far off a narrow screen.
      final side = box.biggest.shortestSide;
      final width = box.maxWidth.clamp(0.0, side * 1.25);
      return TweenAnimationBuilder<double>(
        tween: Tween(
          begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
          end: 1,
        ),
        duration: const Duration(milliseconds: 1100),
        builder: (context, t, _) => Center(
          child: SizedBox(
            width: width,
            height: side,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Ends inside its own box, or the edge shows as a line.
                Positioned(
                  left: -side * 0.12,
                  right: -side * 0.12,
                  top: -side * 0.12,
                  bottom: -side * 0.12,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [AppColors.brand, Color(0x003B40F2)],
                      ),
                    ),
                  ),
                ),
                for (final (i, (name, at, size)) in _things.indexed)
                  _piece(
                    name,
                    at,
                    size * side,
                    Interval(
                      i * 0.15,
                      0.55 + i * 0.15,
                      curve: Curves.easeOutBack,
                    ).transform(t),
                    width,
                    side,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _piece(
    String name,
    Offset at,
    double size,
    double t,
    double width,
    double height,
  ) => Positioned(
    left: at.dx * width - size / 2,
    top: at.dy * height - size / 2,
    child: Opacity(
      opacity: t.clamp(0, 1),
      child: Transform.translate(
        offset: Offset(0, (t - 1) * 60),
        child: ArtImage(iconName: name, color: Colors.white, size: size),
      ),
    ),
  );
}
