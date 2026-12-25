import '../../utils/kubus_family_tokens.dart';
import 'package:flutter/material.dart';

import '../../models/art_marker.dart';
import '../../services/backend_api_service.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import 'marker_editor_view.dart';

class MarkerEditorScreen extends StatefulWidget {
  const MarkerEditorScreen({
    super.key,
    required this.marker,
    required this.isNew,
  });

  final ArtMarker? marker;
  final bool isNew;

  @override
  State<MarkerEditorScreen> createState() => _MarkerEditorScreenState();
}

class _MarkerEditorScreenState extends State<MarkerEditorScreen>
    with SpatialAccountRebuild<MarkerEditorScreen> {
  final String _account = BackendApiService().authAccountKey;
  bool _accountLeft = false;

  /// The draft belongs to the account that opened it: the page goes with it,
  /// and a save that ends later says nothing to the next account.
  @override
  void onAccountIdentityChanged() {
    if (_accountLeft) return;
    if (BackendApiService().isSessionOfAccount(_account)) return;
    _accountLeft = true;
    final route = ModalRoute.of(context);
    if (route == null || route.isFirst) return;
    Navigator.of(context).removeRoute(route);
  }

  /// Saved, deleted, or left after its question: nothing is left to hold. The
  /// editor's guard still reads "saving" at this moment and would refuse a
  /// polite pop.
  void _leave([ArtMarker? saved]) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || route.isFirst) return;
    closeKubusRoute(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    // Opened by its address there is no page under it to go back to.
    if (_accountLeft) {
      return ColoredBox(color: KubusFamilyColors.of(context).ground);
    }
    return Scaffold(
      backgroundColor: KubusFamilyColors.of(context).ground,
      body: SafeArea(
        child: MarkerEditorView(
          onClose: _leave,
          marker: widget.marker,
          isNew: widget.isNew,
          onSaved: _leave,
        ),
      ),
    );
  }
}
