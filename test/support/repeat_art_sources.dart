import 'package:art_kubus/providers/community_art_discovery_provider.dart';

/// Reuse the same synthetic catalogue after an account switch.
class RepeatArtSources extends CommunityArtDiscoveryProvider {
  ArtDiscoverySources? _sources;
  int reads = 0;
  @override
  Future<void> refresh(ArtDiscoverySources sources,
      {bool promptForLocation = false}) {
    reads++;
    return super
        .refresh(_sources ??= sources, promptForLocation: promptForLocation);
  }
}
