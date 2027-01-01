import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/app_date.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/undo_toast.dart';
import '../../data/backup/backup.dart';
import '../../data/backup/csv_export.dart';
import '../../data/backup/phone_files.dart';
import '../../providers/providers.dart';
import '../../providers/security_controller.dart';

const _saveFailed = 'Could not save the file. Try another place.';

/// Choosing a file leaves the app, which locks it. The message waits for the
/// lock screen to go, or it would be over before it could be read.
Future<void> _say(
  OverlayState overlay,
  LockGate gate,
  String message, {
  Future<void> Function()? onUndo,
}) async {
  await gate.opened;
  if (overlay.mounted) UndoToast.show(overlay, message, onUndo: onUndo);
}

String _stamp(DateTime d) => d.toIso8601String().substring(0, 10);

Future<Backup> _current(WidgetRef ref) async => Backup(
  created: DateTime.now(),
  userName: ref.read(settingsProvider).userName,
  rows: await ref.read(repositoryProvider).snapshot(),
);

/// Saves everything to a file wherever the user picks.
Future<void> backUp(BuildContext context, WidgetRef ref) async {
  final overlay = Overlay.of(context, rootOverlay: true);
  final files = ref.read(phoneFilesProvider);
  final gate = ref.read(lockGateProvider.notifier);
  final settings = ref.read(settingsProvider.notifier);
  final backup = await _current(ref);
  try {
    final saved = await files.save(
      name: 'Kharcha backup ${_stamp(backup.created)}.json',
      mimeType: 'application/json',
      text: backup.encode(),
    );
    if (!saved) return;
    await settings.setLastBackup(backup.created);
    await _say(overlay, gate, 'Backup saved');
  } on PlatformException {
    await _say(overlay, gate, _saveFailed);
  }
}

/// Saves all activity as a spreadsheet.
Future<void> exportCsv(BuildContext context, WidgetRef ref) async {
  final overlay = Overlay.of(context, rootOverlay: true);
  final files = ref.read(phoneFilesProvider);
  final gate = ref.read(lockGateProvider.notifier);
  final entries = await ref.read(repositoryProvider).entries();
  try {
    final saved = await files.save(
      name: 'Kharcha ${_stamp(DateTime.now())}.csv',
      mimeType: 'text/csv',
      text: csvExport(entries),
    );
    if (saved) await _say(overlay, gate, 'Spreadsheet saved');
  } on PlatformException {
    await _say(overlay, gate, _saveFailed);
  }
}

/// Replaces everything in the app with a backup, after saying what is in it.
/// With [overNothing] there is nothing to lose, so it does not ask. True when
/// it was restored.
Future<bool> restoreBackup(
  BuildContext context,
  WidgetRef ref, {
  bool overNothing = false,
}) async {
  final overlay = Overlay.of(context, rootOverlay: true);
  final files = ref.read(phoneFilesProvider);
  final actions = ref.read(actionsProvider);
  final settings = ref.read(settingsProvider.notifier);
  final gate = ref.read(lockGateProvider.notifier);
  try {
    final text = await files.open();
    if (text == null) return false;
    final backup = Backup.decode(text);

    await gate.opened;
    if (!context.mounted) return false;
    final sure =
        overNothing ||
        await confirm(
          context,
          title: 'Restore this backup?',
          body:
              'Made on ${AppDate.shortDay(backup.created)} with '
              '${backup.entryCount} transactions and moves. It replaces '
              'everything in Kharcha now.',
          confirmLabel: 'Restore',
        );
    if (!sure || !context.mounted) return false;

    final before = await _current(ref);
    Future<void> use(Backup b) async {
      await actions.replaceAll(b.rows);
      await settings.setUserName(b.userName);
    }

    await use(backup);
    await _say(
      overlay,
      gate,
      'Backup restored',
      onUndo: overNothing ? null : () => use(before),
    );
    return true;
  } on FormatException catch (e) {
    await _say(overlay, gate, e.message);
  } on PlatformException {
    await _say(overlay, gate, 'Could not open that file.');
  }
  return false;
}
