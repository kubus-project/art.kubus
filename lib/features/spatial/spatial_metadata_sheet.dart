import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/kubus_button.dart';

/// The user-editable part of a capture's metadata.
@immutable
class SpatialMetadataEdit {
  const SpatialMetadataEdit({this.displayName, this.note});

  /// Empty means "clear it", which is different from leaving it alone.
  final String? displayName;
  final String? note;
}

/// Edits the only fields a user owns: what the capture is called, and a note.
///
/// Sample counts, capture time, byte totals and CIDs are deliberately absent.
/// They record what happened; letting them be typed over would turn the
/// library into a place where the numbers mean whatever someone wanted them
/// to mean.
class SpatialMetadataSheet extends StatefulWidget {
  const SpatialMetadataSheet({
    super.key,
    this.initialDisplayName,
    this.initialNote,
    required this.fallbackName,
  });

  final String? initialDisplayName;
  final String? initialNote;

  /// Shown as the field's placeholder: what the capture is called when the
  /// user has not named it.
  final String fallbackName;

  static Future<SpatialMetadataEdit?> show(
    BuildContext context, {
    String? initialDisplayName,
    String? initialNote,
    required String fallbackName,
  }) =>
      showKubusSheet<SpatialMetadataEdit>(
        context: context,
        title: AppLocalizations.of(context)!.spatialEditMetadataTitle,
        builder: (_) => SpatialMetadataSheet(
          initialDisplayName: initialDisplayName,
          initialNote: initialNote,
          fallbackName: fallbackName,
        ),
      );

  @override
  State<SpatialMetadataSheet> createState() => _SpatialMetadataSheetState();
}

class _SpatialMetadataSheetState extends State<SpatialMetadataSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initialDisplayName ?? '');
  late final TextEditingController _note =
      TextEditingController(text: widget.initialNote ?? '');

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CreatorTextBox(
          controller: _name,
          label: l10n.spatialEditDisplayNameLabel,
          hint: widget.fallbackName,
          helper: l10n.spatialEditDisplayNameHint,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          controller: _note,
          label: l10n.spatialEditNoteLabel,
          maxLines: 3,
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          isFullWidth: true,
          label: l10n.commonSave,
          onPressed: () => Navigator.of(context).pop(
            SpatialMetadataEdit(
              displayName: _name.text.trim(),
              note: _note.text.trim(),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s8),
        HomeLink(l10n.commonCancel, () => Navigator.of(context).pop()),
      ],
    );
  }
}
