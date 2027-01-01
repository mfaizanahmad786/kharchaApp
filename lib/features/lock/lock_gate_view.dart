import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_palette.dart';
import '../../core/widgets/undo_toast.dart';
import '../../providers/security_controller.dart';
import 'lock_screen.dart';

/// Puts the lock screen over the app when it starts, and again each time it
/// has been in the background.
///
/// The lock is a route on the root navigator, so it also covers any sheet or
/// full-screen page that was open, and all of that is still there afterwards.
class LockGateView extends ConsumerStatefulWidget {
  const LockGateView({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LockGateView> createState() => _LockGateViewState();
}

class _LockGateViewState extends ConsumerState<LockGateView>
    with WidgetsBindingObserver {
  Route<void>? _lock;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _lockIfEnabled();
    }
  }

  /// main() holds back the first frame; widget tests do not.
  void _showApp() {
    final binding = WidgetsBinding.instance;
    if (!binding.sendFramesToEngine) binding.allowFirstFrame();
  }

  void _lockIfEnabled() {
    if (ref.read(securityProvider).value?.lockEnabled ?? false) {
      ref.read(lockGateProvider.notifier).lock();
    }
  }

  void _onGate(bool locked) {
    final navigator = Navigator.of(context, rootNavigator: true);
    if (locked && _lock == null) {
      UndoToast.dismiss();
      // Takes no time to appear: a fade would show what it is hiding.
      _lock = PageRouteBuilder(
        pageBuilder: (_, _, _) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) SystemNavigator.pop();
          },
          child: const LockScreen(),
        ),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: const Duration(milliseconds: 260),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      );
      navigator.push(_lock!);
    } else if (!locked && _lock != null) {
      final lock = _lock!;
      _lock = null;
      lock.isCurrent ? navigator.pop() : navigator.removeRoute(lock);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(lockGateProvider, (_, locked) => _onGate(locked));

    // The splash stays until it is known whether there is a lock.
    final security = ref.watch(securityProvider);
    if (!_started) {
      if (security.isLoading) {
        return ColoredBox(color: context.palette.scaffold);
      }
      _started = true;
      final locked = security.value?.lockEnabled ?? false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (locked) {
          _lockIfEnabled();
          // The app can be built now that it is covered.
          setState(() {});
        }
        _showApp();
      });
      if (locked) return ColoredBox(color: context.palette.scaffold);
    }
    return widget.child;
  }
}
