import 'kubus_search_result.dart';

enum KubusSearchScope {
  home,
  community,
  map,
}

class KubusSearchConfig {
  const KubusSearchConfig({
    required this.scope,
    this.limit = 8,
    this.debounceDuration = const Duration(milliseconds: 275),
    this.showOverlayOnFocus = false,
  });

  final KubusSearchScope scope;
  final int limit;

  /// A shorter query asks nothing.
  final int minChars = 2;
  final Duration debounceDuration;
  final bool showOverlayOnFocus;

  Set<KubusSearchResultKind> get effectiveKinds => defaultKindsForScope(scope);

  static Set<KubusSearchResultKind> defaultKindsForScope(
    KubusSearchScope scope,
  ) {
    switch (scope) {
      case KubusSearchScope.home:
        return const {
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.profile,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.event,
          KubusSearchResultKind.exhibition,
          KubusSearchResultKind.marker,
        };
      case KubusSearchScope.community:
        return const {
          KubusSearchResultKind.profile,
          KubusSearchResultKind.post,
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.screen,
          KubusSearchResultKind.exhibition,
        };
      case KubusSearchScope.map:
        return const {
          KubusSearchResultKind.artwork,
          KubusSearchResultKind.collection,
          KubusSearchResultKind.profile,
          KubusSearchResultKind.institution,
          KubusSearchResultKind.event,
          KubusSearchResultKind.exhibition,
          KubusSearchResultKind.marker,
        };
    }
  }
}
