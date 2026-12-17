import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../providers/map_deep_link_provider.dart';

export '../../../providers/map_deep_link_provider.dart' show MapShellRequest;

/// Delivers a destination once the main map is mounted and its tab is active.
/// A hidden phone tab must never consume the next desktop map's request.
mixin MapShellReceiver<T extends StatefulWidget> on State<T> {
  void receiveMapRequest(MapShellRequest request);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final requests = context.watch<MapDeepLinkProvider?>();
    if (requests == null || !TickerMode.valuesOf(context).enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !TickerMode.valuesOf(context).enabled ||
          !identical(context.read<MapDeepLinkProvider?>(), requests)) {
        return;
      }
      final request = requests.takeShellRequest();
      if (request != null) receiveMapRequest(request);
    });
  }
}
