import '../../utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';

import '../../models/art_marker.dart';
import 'marker_editor_view.dart';

class MarkerEditorScreen extends StatelessWidget {
  const MarkerEditorScreen({
    super.key,
    required this.marker,
    required this.isNew,
  });

  final ArtMarker? marker;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: SafeArea(
        child: MarkerEditorView(
          showHeader: true,
          onClose: () => Navigator.of(context).maybePop(),
          marker: marker,
          isNew: isNew,
          onSaved: (saved) {
            if (context.mounted) Navigator.of(context).maybePop(saved);
          },
        ),
      ),
    );
  }
}
