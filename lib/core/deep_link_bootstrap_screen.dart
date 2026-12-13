import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../providers/deep_link_provider.dart';
import '../providers/artwork_provider.dart';
import '../providers/events_provider.dart';
import '../providers/exhibitions_provider.dart';
import '../providers/collections_provider.dart';
import '../providers/public_entity_takeover_provider.dart';
import '../services/public_entity_takeover_bridge.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';
import 'app_initializer.dart';
import 'public_entry_navigation.dart';
import 'shell_routes.dart';
import 'startup_trace.dart';

/// Artwork API identity behind a validated public presentation. A collectible's
/// stable ID names only its public route, so it resolves to the backing artwork.
@visibleForTesting
String? publicPresentationApiId(Map<String, dynamic> presentation) {
  final raw = presentation['type'] == 'collectible'
      ? presentation['backingArtworkId']
      : presentation['id'];
  final id = raw?.toString().trim();
  return id == null || id.isEmpty ? null : id;
}

class DeepLinkBootstrapScreen extends StatefulWidget {
  const DeepLinkBootstrapScreen({
    super.key,
    required this.target,
    required this.initialUri,
    this.restoreDesktopShell = false,
  });

  final ShareDeepLinkTarget target;
  final Uri initialUri;
  final bool restoreDesktopShell;

  @override
  State<DeepLinkBootstrapScreen> createState() =>
      _DeepLinkBootstrapScreenState();
}

class _DeepLinkBootstrapScreenState extends State<DeepLinkBootstrapScreen> {
  bool _seeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    if (!AppConfig.allowsDestination(widget.target)) return;
    StartupTrace.publicEntry('web_received',
        uri: widget.initialUri, entityType: widget.target.type.name);
    if (kDebugMode) {
      debugPrint(
        'DeepLinkBootstrapScreen: seeding pending target: ${widget.target.type} id=${widget.target.id}',
      );
    }
    final languageCode = widget.target.localeCode ??
        (Localizations.maybeLocaleOf(context)?.languageCode == 'sl'
            ? 'sl'
            : 'en');
    final normalizedTarget = widget.target.copyWith(localeCode: languageCode);
    final canonicalPath = PublicEntityTakeoverProvider.localizedCanonicalPath(
      widget.target.type,
      widget.target.id,
      languageCode,
    );
    final canonicalUri = widget.initialUri.replace(path: canonicalPath);
    context.read<DeepLinkProvider>().setPending(normalizedTarget);
    // Short share links need the same startup history protection as canonical
    // URLs. Otherwise the transient shell replaces the entry before the
    // entity paints, leaving /main underneath the profile in browser history.
    PublicEntryNavigation.instance.setEntry(
      type: widget.target.type,
      entityId: widget.target.id,
      browserRoute: widget.initialUri.toString(),
      shellRoute: widget.target.type == ShareEntityType.marker
          ? ShellRoutes.map
          : ShellRoutes.main,
    );
    final takeover = context.read<PublicEntityTakeoverProvider>();
    takeover.seed(
      initialUri: canonicalUri,
      target: normalizedTarget,
      entryUri: widget.initialUri,
      restoreDesktopShell: widget.restoreDesktopShell,
    );
    final bootstrap = takeover.validateBootstrap(
      raw: readPublicEntityBootstrap(),
      initialUri: widget.initialUri,
      target: widget.target,
    );
    final presentation = bootstrap?['presentation'];
    if (presentation is! Map) return;
    final publicPresentation = Map<String, dynamic>.from(presentation);
    switch (publicPresentation['type']) {
      case 'artwork':
      case 'collectible':
        context.read<ArtworkProvider>().seedPublicPresentation(
              publicPresentation,
            );
        // Engagement and revalidation use the artwork API identity; the
        // collectible stable ID only names the public route.
        final id = publicPresentationApiId(publicPresentation) ?? '';
        if (id.isNotEmpty) {
          unawaited(
            context
                .read<ArtworkProvider>()
                .refreshArtwork(id)
                .catchError((_) => null),
          );
        }
        break;
      case 'event':
        context.read<EventsProvider>().seedPublicPresentation(
              publicPresentation,
            );
        break;
      case 'exhibition':
        context.read<ExhibitionsProvider>().seedPublicPresentation(
              publicPresentation,
            );
        break;
      case 'collection':
        context.read<CollectionsProvider>().seedPublicPresentation(
              publicPresentation,
            );
        break;
      default:
        // Other public entity types retain the validated presentation on the
        // takeover provider; their existing detail route remains responsible
        // for normal entity loading.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppInitializer(initialUri: widget.initialUri);
  }
}
