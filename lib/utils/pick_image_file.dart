import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../widgets/kubus_snackbar.dart';

/// The picture the person picked, or null. Closing the picker says nothing; an
/// empty or unreadable file says that it did not work.
Future<({Uint8List bytes, String name})?> pickImageFile(
  BuildContext context, {
  required String fallbackName,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context)!.commonActionFailedToast;
  try {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      final name = file.name.trim();
      return (bytes: bytes, name: name.isEmpty ? fallbackName : name);
    }
  } catch (_) {
    // A picker that throws is the same failure as an unreadable file.
  }
  if (context.mounted) {
    messenger.showKubusSnackBar(SnackBar(content: Text(failed)));
  }
  return null;
}
