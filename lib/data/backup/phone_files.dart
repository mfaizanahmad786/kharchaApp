import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Saves and opens files through Android's own file picker, which needs no
/// storage permission: the app only ever sees the file the user chose.
class PhoneFiles {
  static const _channel = MethodChannel('kharcha/files');

  /// False when the user backed out. Throws a [PlatformException] when the
  /// file could not be written.
  Future<bool> save({
    required String name,
    required String mimeType,
    required String text,
  }) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': name,
        'mimeType': mimeType,
        'bytes': utf8.encode(text),
      }) ??
      false;

  /// Null when the user backed out. Throws a [PlatformException] when the
  /// file could not be read, or a [FormatException] when it is not text.
  Future<String?> open() async {
    final bytes = await _channel.invokeMethod<Uint8List>('open');
    return bytes == null ? null : utf8.decode(bytes);
  }
}

final phoneFilesProvider = Provider<PhoneFiles>((ref) => PhoneFiles());
