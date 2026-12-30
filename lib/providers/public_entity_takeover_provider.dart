import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../config/config.dart';
import '../core/public_entry_navigation.dart';
import '../core/shell_routes.dart';
import '../core/startup_trace.dart';
import '../services/public_entity_takeover_bridge.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';

@immutable
class PublicEntityTakeoverTarget {
  const PublicEntityTakeoverTarget({
    required this.type,
    required this.id,
    required this.path,
    required this.browserRoute,
  });

  final String type;
  final String id;
  final String path;
  final String browserRoute;

  /// Locale is sent separately so host and app readiness cannot disagree.
  String get locale => path.startsWith('/sl/') ? 'sl' : 'en';
}

class PublicEntityTakeoverProvider extends ChangeNotifier {
  PublicEntityTakeoverTarget? _target;
  Map<String, dynamic>? _bootstrap;
  DateTime? _bootstrapExpiresAt;
  bool _readyDispatched = false;
  bool _failureDispatched = false;
  bool _resolvedNotFoundDispatched = false;

  PublicEntityTakeoverTarget? get target => _target;
  bool get isReady => _readyDispatched;
  bool get isFailed => _failureDispatched;
  bool get isResolvedNotFound => _resolvedNotFoundDispatched;
  Map<String, dynamic>? get bootstrap => _bootstrap;

  bool _supportsBootstrapVersion(dynamic version) =>
      version == 1 || version == 2;

  /// True only while this provider's seeded identity still owns the current
  /// canonical pathname. Screens use this to select the public first-frame
  /// composition on compact routes that do not use the desktop shell scope.
  bool matchesCanonicalPath({
    required String type,
    required String id,
    required String pathname,
  }) {
    final current = _target;
    return current != null &&
        current.type == type &&
        current.id == id.trim() &&
        PublicEntryNavigation.matchesEntryPath(
          canonicalPath: current.path,
          browserPath: pathname,
        );
  }

  /// Returns normalized public presentation for the seeded record on its
  /// canonical path. Expired data remains available only while the public
  /// entry still names that record. Callers use this for public fields, not
  /// as a replacement for entity loading.
  ///
  /// The payload's `expiresAt` is checked in [validateBootstrap] before the
  /// first paint. After that, the entry may keep using the seed while it still
  /// names this record. Presentation fields keep their seeded canonical path;
  /// link blocks also follow the record's localized English or Slovene path.
  Map<String, dynamic>? publicPresentationForCanonicalPath({
    required String type,
    required String id,
    required String pathname,
  }) {
    if (!matchesCanonicalPath(type: type, id: id, pathname: pathname)) {
      return null;
    }
    final navigation = PublicEntryNavigation.instance;
    if (_bootstrapExpired(navigation.now) && !navigation.entryOwns(id)) {
      return null;
    }

    final raw = _bootstrap;
    if (raw == null || !_supportsBootstrapVersion(raw['version'])) return null;
    final identity = _asStringMap(raw['identity']);
    final presentation = _asStringMap(raw['presentation']);
    final current = _target;
    if (identity == null || presentation == null || current == null) {
      return null;
    }
    final identityMatches = identity['type'] == current.type &&
        identity['id'] == current.id &&
        identity['locale'] == current.locale &&
        identity['canonicalPath'] == current.path;
    final presentationMatches = presentation['version'] == raw['version'] &&
        presentation['type'] == current.type &&
        presentation['id'] == current.id &&
        presentation['locale'] == current.locale &&
        presentation['canonicalPath'] == current.path;
    if (!identityMatches || !presentationMatches) return null;
    return Map<String, dynamic>.unmodifiable(presentation);
  }

  /// The normalized place label is public profile context used by SSR and the
  /// Flutter first frame. Do not infer it from profile bio or account fields.
  String? publicPlaceLabelForCanonicalPath({
    required String type,
    required String id,
    required String pathname,
  }) {
    final presentation = publicPresentationForCanonicalPath(
      type: type,
      id: id,
      pathname: pathname,
    );
    final place = _asStringMap(presentation?['place']);
    final label = place?['label'];
    if (label is! String || label.trim().isEmpty) return null;
    return label.trim();
  }

  /// The seeded entity's server-built link blocks (presentation.links,
  /// contract 7.7) remain available while the public entry names this record.
  /// They accept its English or Slovene canonical path. Other presentation
  /// fields stay tied to the seeded canonical path.
  Map<String, dynamic>? publicLinksForCanonicalPath({
    required String type,
    required String id,
    required String pathname,
  }) {
    final current = _target;
    final entityType = _shareType(type);
    final navigation = PublicEntryNavigation.instance;
    if (current == null ||
        entityType == null ||
        current.type != type ||
        current.id != id.trim() ||
        !navigation.entryOwns(id) ||
        !_matchesLocalizedRecordPath(entityType, current.id, pathname)) {
      return null;
    }
    final raw = _bootstrap;
    if (raw == null || !_supportsBootstrapVersion(raw['version'])) return null;
    final identity = _asStringMap(raw['identity']);
    final presentation = _asStringMap(raw['presentation']);
    if (identity == null || presentation == null) return null;
    final identityMatches = identity['type'] == current.type &&
        identity['id'] == current.id &&
        identity['locale'] == current.locale &&
        identity['canonicalPath'] == current.path;
    final presentationMatches = presentation['version'] == raw['version'] &&
        presentation['type'] == current.type &&
        presentation['id'] == current.id &&
        presentation['locale'] == current.locale &&
        presentation['canonicalPath'] == current.path;
    if (!identityMatches || !presentationMatches) return null;
    return _asStringMap(presentation['links']);
  }

  bool _matchesLocalizedRecordPath(
    ShareEntityType type,
    String id,
    String pathname,
  ) {
    for (final language in const <String>['en', 'sl']) {
      final path = localizedCanonicalPath(type, id, language);
      if (PublicEntryNavigation.matchesEntryPath(
        canonicalPath: path,
        browserPath: pathname,
      )) {
        return true;
      }
    }
    return false;
  }

  ShareEntityType? _shareType(String type) => switch (type) {
        'artwork' => ShareEntityType.artwork,
        'profile' => ShareEntityType.profile,
        'event' => ShareEntityType.event,
        'exhibition' => ShareEntityType.exhibition,
        'collection' => ShareEntityType.collection,
        'post' => ShareEntityType.post,
        'marker' => ShareEntityType.marker,
        'collectible' => ShareEntityType.nft,
        'institution' => ShareEntityType.institution,
        _ => null
      };

  void seed({
    required Uri initialUri,
    required ShareDeepLinkTarget target,
    Uri? entryUri,
  }) {
    if (!AppConfig.allowsDestination(target)) return;
    if (!AppConfig.isFeatureEnabled('publicFlutterTakeover')) {
      return;
    }

    final locale = target.localeCode;
    if (locale == null || (locale != 'en' && locale != 'sl')) return;
    final segment = _localizedSegment(target.type, locale);
    final type = _wireType(target.type);
    if (segment == null || type == null) return;
    final expectedPath = '/$locale/$segment/${Uri.encodeComponent(target.id)}';
    if (initialUri.path != expectedPath) return;
    final startupBrowserRoute =
        PublicEntryNavigation.instance.takeStartupBrowserRouteFor(expectedPath);
    final browserUri = startupBrowserRoute == null
        ? (entryUri ?? initialUri)
        : Uri.parse(startupBrowserRoute);

    final next = PublicEntityTakeoverTarget(
      type: type,
      id: target.id,
      path: initialUri.path,
      browserRoute: Uri(
        path: browserUri.path,
        query: browserUri.hasQuery ? browserUri.query : null,
        fragment: browserUri.hasFragment ? browserUri.fragment : null,
      ).toString(),
    );
    final shellRoute = target.type == ShareEntityType.marker
        ? ShellRoutes.map
        : ShellRoutes.main;
    if (_sameTarget(_target, next)) {
      // Browser history can restore this entity while its screen is being
      // rebuilt. Re-arm the same entry and retain its validated presentation
      // while the entry continues to name this record.
      PublicEntryNavigation.instance.setEntry(
        type: target.type,
        entityId: target.id,
        browserRoute: next.browserRoute,
        shellRoute: shellRoute,
      );
      return;
    }

    _target = next;
    _forgetBootstrap();
    _readyDispatched = false;
    _failureDispatched = false;
    _resolvedNotFoundDispatched = false;
    PublicEntryNavigation.instance.setEntry(
      type: target.type,
      entityId: target.id,
      browserRoute: next.browserRoute,
      shellRoute: shellRoute,
    );
    dispatchPublicEntityRouteParsed(
      type: next.type,
      id: next.id,
      path: next.path,
      locale: next.locale,
    );
    notifyListeners();
  }

  /// Accepts only a fresh server payload for the exact canonical route being
  /// opened. The payload contains public presentation fields, never account
  /// state, and remains a cache seed while normal detail requests revalidate.
  Map<String, dynamic>? validateBootstrap({
    required Map<String, dynamic>? raw,
    required Uri initialUri,
    required ShareDeepLinkTarget target,
    DateTime? now,
  }) {
    _forgetBootstrap();
    if (raw == null ||
        !PublicEntryNavigation.matchesEntryPath(
          canonicalPath: _target?.path,
          browserPath: initialUri.path,
        )) {
      return null;
    }
    final identity = _asStringMap(raw['identity']);
    final presentation = _asStringMap(raw['presentation']);
    if (!_supportsBootstrapVersion(raw['version']) ||
        identity == null ||
        presentation == null) {
      return null;
    }
    final type = _wireType(target.type);
    final locale = target.localeCode;
    final id = target.id.trim();
    final path = _target?.path;
    if (type == null || locale == null || path == null || id.isEmpty) {
      return null;
    }
    if (identity['type'] != type ||
        identity['id'] != id ||
        identity['locale'] != locale ||
        identity['canonicalPath'] != path ||
        presentation['version'] != raw['version'] ||
        presentation['type'] != type ||
        presentation['id'] != id ||
        presentation['locale'] != locale ||
        presentation['canonicalPath'] != path) {
      return null;
    }
    final revision = raw['revision'];
    if (revision is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(revision)) {
      return null;
    }
    final generatedAt = DateTime.tryParse(
      '${raw['generatedAt'] ?? ''}',
    )?.toUtc();
    final expiresAt = DateTime.tryParse('${raw['expiresAt'] ?? ''}')?.toUtc();
    final current = (now ?? DateTime.now()).toUtc();
    if (generatedAt == null ||
        expiresAt == null ||
        !expiresAt.isAfter(generatedAt) ||
        !current.isBefore(expiresAt) ||
        generatedAt.isAfter(current.add(const Duration(minutes: 1)))) {
      return null;
    }
    _bootstrap = Map<String, dynamic>.unmodifiable(<String, dynamic>{
      ...raw,
      'identity': Map<String, dynamic>.unmodifiable(identity),
      'presentation': Map<String, dynamic>.unmodifiable(presentation),
    });
    _bootstrapExpiresAt = expiresAt;
    return _bootstrap;
  }

  void _forgetBootstrap() {
    _bootstrap = null;
    _bootstrapExpiresAt = null;
  }

  /// Whether the startup payload's own `expiresAt` has passed (true when there is none).
  bool _bootstrapExpired(DateTime now) {
    final expiresAt = _bootstrapExpiresAt;
    return expiresAt == null || !now.toUtc().isBefore(expiresAt);
  }

  Map<String, dynamic>? _asStringMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  String? returnRouteForArtwork(String artworkId) {
    return returnRouteFor(ShareEntityType.artwork, artworkId);
  }

  /// Sign-in return route for a protected action on [type]/[entityId]: the
  /// exact canonical public URL when that entity is the current public entry,
  /// otherwise [fallback] (a compact in-app alias).
  static String returnRouteOr(
    BuildContext context,
    ShareEntityType type,
    String entityId,
    String fallback,
  ) {
    try {
      return context
              .read<PublicEntityTakeoverProvider>()
              .returnRouteFor(type, entityId) ??
          fallback;
    } catch (_) {
      return fallback;
    }
  }

  String? returnRouteFor(ShareEntityType type, String entityId) {
    final current = _target;
    if (current == null ||
        current.type != _wireType(type) ||
        current.id != entityId) {
      return null;
    }
    return current.browserRoute;
  }

  Future<void> markArtworkReady(String artworkId) {
    return markEntityReady(ShareEntityType.artwork, artworkId);
  }

  Future<void> markEntityReady(ShareEntityType type, String entityId) {
    final current = _target;
    if (current == null ||
        current.type != _wireType(type) ||
        current.id != entityId ||
        _readyDispatched ||
        _resolvedNotFoundDispatched) {
      return Future<void>.value();
    }

    // All production callers invoke readiness from a post-frame callback after
    // the exact entity view has painted. A second provider-level frame wait is
    // both redundant and unsafe: Firefox can leave that Future pending forever
    // when the static detail view does not request another frame.
    _readyDispatched = true;
    StartupTrace.publicEntry('entity_ready',
        entityType: current.type,
        route: current.path,
        caller: 'PublicEntityTakeoverProvider');
    dispatchPublicEntityReady(
      type: current.type,
      id: current.id,
      path: current.path,
      locale: current.locale,
    );
    notifyListeners();
    return Future<void>.value();
  }

  /// Reports that [entityId] could not be loaded for lack of an answer (rate
  /// limit, outage, transport). The web host shows its failed state with a
  /// manual Refresh. Idempotent, and a no-op unless this entity still owns a
  /// pending takeover, so a failure never covers a page that is already ready.
  /// Nothing here retries, reloads, or changes the address.
  Future<void> markEntityFailed(ShareEntityType type, String entityId) {
    final current = _target;
    if (current == null ||
        current.type != _wireType(type) ||
        current.id != entityId ||
        _readyDispatched ||
        _resolvedNotFoundDispatched ||
        _failureDispatched) {
      return Future<void>.value();
    }
    _failureDispatched = true;
    dispatchPublicEntityFailed(
      type: current.type,
      id: current.id,
      path: current.path,
      locale: current.locale,
    );
    notifyListeners();
    return Future<void>.value();
  }

  /// Reports that [entityId] has a definitive answer that it does not exist
  /// (the API returned 404). The screen shows its own not-found state at the
  /// same URL, so the web host removes the SSR overlay and hands the page to
  /// the app, exactly as for a ready entity. This is not a failure: it never
  /// offers Refresh, and nothing here retries or changes the address.
  /// Idempotent, and a no-op unless this entity still owns a pending takeover.
  Future<void> markEntityResolvedNotFound(
    ShareEntityType type,
    String entityId,
  ) {
    final current = _target;
    if (current == null ||
        current.type != _wireType(type) ||
        current.id != entityId ||
        _readyDispatched ||
        _resolvedNotFoundDispatched ||
        _failureDispatched) {
      return Future<void>.value();
    }
    _resolvedNotFoundDispatched = true;
    dispatchPublicEntityResolvedNotFound(
      type: current.type,
      id: current.id,
      path: current.path,
      locale: current.locale,
    );
    notifyListeners();
    return Future<void>.value();
  }

  bool _sameTarget(
    PublicEntityTakeoverTarget? left,
    PublicEntityTakeoverTarget right,
  ) {
    return left?.type == right.type &&
        left?.id == right.id &&
        left?.path == right.path &&
        left?.browserRoute == right.browserRoute;
  }

  /// The localized canonical path of an entity (`/en/artworks/{id}`,
  /// `/sl/umetnine/{id}`); any language other than `sl` uses English.
  static String localizedCanonicalPath(
    ShareEntityType type,
    String entityId,
    String languageCode,
  ) {
    final locale = languageCode == 'sl' ? 'sl' : 'en';
    return '/$locale/${_localizedSegment(type, locale)}/${Uri.encodeComponent(entityId.trim())}';
  }

  static String? _localizedSegment(ShareEntityType type, String locale) {
    return switch (type) {
      ShareEntityType.artwork => locale == 'sl' ? 'umetnine' : 'artworks',
      ShareEntityType.profile => locale == 'sl' ? 'profili' : 'profiles',
      ShareEntityType.event => locale == 'sl' ? 'dogodki' : 'events',
      ShareEntityType.exhibition => locale == 'sl' ? 'razstave' : 'exhibitions',
      ShareEntityType.collection => locale == 'sl' ? 'zbirke' : 'collections',
      ShareEntityType.post => locale == 'sl' ? 'objave' : 'posts',
      ShareEntityType.marker => locale == 'sl' ? 'zemljevid' : 'map',
      ShareEntityType.nft =>
        locale == 'sl' ? 'zbirateljski-predmeti' : 'collectibles',
      ShareEntityType.institution =>
        locale == 'sl' ? 'institucije' : 'institutions',
    };
  }

  /// The wire type of a takeover entity, or null for a type the gateway never
  /// hands over to the app.
  String? _wireType(ShareEntityType type) {
    return switch (type) {
      ShareEntityType.artwork => 'artwork',
      ShareEntityType.profile => 'profile',
      ShareEntityType.event => 'event',
      ShareEntityType.exhibition => 'exhibition',
      ShareEntityType.collection => 'collection',
      ShareEntityType.post => 'post',
      ShareEntityType.marker => 'marker',
      ShareEntityType.nft => 'collectible',
      ShareEntityType.institution => 'institution',
    };
  }
}
