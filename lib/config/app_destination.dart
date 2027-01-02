import 'dart:convert';

import '../models/recent_activity.dart';
import '../services/share/share_deep_link_parser.dart';
import '../services/share/share_types.dart';

const String notificationUpdatesRoutePath = '/notifications';

/// The ID belongs to [kind]. A missing ID means the list, never a guess at
/// another entity in the notification. Public routes retain their handoff data.
class ResolvedDestination {
  ResolvedDestination(this.kind,
      {this.id,
      Uri? uri,
      this.target,
      this.attendanceMarkerId,
      this.messageEventId})
      : uri = uri ?? Uri();

  final AppDestination kind;
  final String? id;
  final Uri uri;
  final String? attendanceMarkerId;
  final String? messageEventId;
  final ShareDeepLinkTarget? target;

  // History also records direct detail routes, which do not need a public
  // link bootstrap screen. Their identity is the same as a shared link's.
  ShareDeepLinkTarget? get entity {
    final type = kind.entityType;
    final value = id;
    if (type == null || value == null) return null;
    return target ??
        ShareDeepLinkTarget(
            type: type, id: value, attendanceMarkerId: attendanceMarkerId);
  }

  bool get requiresWeb3 => kind.requiresWeb3;
  bool get openClaims =>
      uri.queryParameters['open']?.toLowerCase() == 'claims' ||
      uri.queryParameters['claims'] == '1';
}

enum AppDestination {
  ordinary,
  node,
  marker(ShareEntityType.marker),
  post(ShareEntityType.post),
  artwork(ShareEntityType.artwork),
  profile(ShareEntityType.profile),
  event(ShareEntityType.event),
  exhibition(ShareEntityType.exhibition),
  institution(ShareEntityType.institution),
  collection(ShareEntityType.collection),
  saved,

  /// The owner's private page for a 3D view waiting for their answer.
  preparedScan,
  achievement,
  messages,
  invites,
  help,
  wallet,
  walletBackup,
  connectWallet,
  importWallet,
  marketplace,
  governance,
  collectible(ShareEntityType.nft),
  mintedArtwork,
  web3;

  const AppDestination([this.entityType]);
  final ShareEntityType? entityType;

  bool get requiresWeb3 => switch (this) {
        wallet ||
        walletBackup ||
        connectWallet ||
        importWallet ||
        marketplace ||
        governance ||
        collectible ||
        mintedArtwork ||
        web3 =>
          true,
        _ => false,
      };

  // The list, notification sheet and tap handler share one immutable record.
  static final _activities = Expando<ResolvedDestination>();

  static ResolvedDestination resolve(Object source, {Object? arguments}) {
    if (source is ResolvedDestination) return source;
    if (source is AppDestination) return ResolvedDestination(source);
    if (source is ShareDeepLinkTarget) return _public(source, null);
    if (source is RecentActivity) {
      return _activities[source] ??= _notice(source.metadata,
          category: source.category, action: source.actionUrl);
    }
    if (source is Map) return _notice(_map(source));
    final uri = source is Uri ? source : Uri.tryParse(source.toString().trim());
    if (uri == null) return ResolvedDestination(ordinary);
    return _address(uri, arguments: arguments);
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is String) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        return {};
      }
    }
    return value is Map
        ? value.map((key, dynamic v) => MapEntry(key.toString(), v))
        : {};
  }

  static String? _first(Iterable<Object?> values) {
    for (final value in values) {
      if (value is! String && value is! num) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty && text != 'null') return text;
    }
    return null;
  }

  static ResolvedDestination _public(ShareDeepLinkTarget target, Uri? uri) {
    final kind = values.firstWhere((kind) => kind.entityType == target.type);
    return ResolvedDestination(kind, id: target.id, uri: uri, target: target);
  }

  static ResolvedDestination _address(Uri input, {Object? arguments}) {
    var uri = input;
    if (input.scheme == 'app') {
      final segments = [
        if (input.host.isNotEmpty) input.host,
        ...input.pathSegments.where((p) => p.isNotEmpty)
      ];
      uri = Uri(
          pathSegments: ['', ...segments],
          query: input.hasQuery ? input.query : null);
    }
    // A trailing slash adds an empty last segment: the address is the same.
    final parts = uri.pathSegments.toList();
    while (parts.isNotEmpty && parts.last.isEmpty) {
      parts.removeLast();
    }
    final head = parts.firstOrNull?.toLowerCase();
    final second = parts.length > 1 ? _first([parts[1]]) : null;
    final query = uri.queryParameters;
    final args = arguments is Map ? arguments : const {};
    final markerId = _first([
      args['attendanceMarkerId'],
      args['markerId'],
      args['marker_id'],
      query['markerId'],
      query['marker_id']
    ]);
    if (head == 'wallet' && second == 'backup' && parts.length == 2) {
      return ResolvedDestination(walletBackup, uri: uri);
    }
    ResolvedDestination at(AppDestination kind, [String? id, String? name]) {
      final publicType = switch (kind) {
        profile || marker || institution || collectible => kind.entityType,
        _ => null,
      };
      return ResolvedDestination(kind,
          id: id,
          attendanceMarkerId: markerId,
          target: id == null || publicType == null
              ? null
              : ShareDeepLinkTarget(type: publicType, id: id),
          uri: name == null ? uri : uri.replace(path: name));
    }

    if ((head == 'settings' || head == 'wallet') &&
        second == 'availability-node') {
      if (parts.length == 2) {
        return at(node, null, '/settings/availability-node');
      }
      if (parts.length == 3 && parts.last == 'advanced') {
        return at(ordinary, null, '/settings/availability-node/advanced');
      }
    }
    if (head == 'prepared-scan' && parts.length == 2 && second != null) {
      return at(preparedScan, second);
    }
    final key = head == 'settings' ? second?.toLowerCase() : head;
    switch (key) {
      case 'kubus-node' || 'availability-node' || 'node':
        return at(node, null, '/settings/availability-node');
      case 'connect-wallet' || 'connect_wallet' || 'wallet_connect':
        return at(connectWallet, null, '/connect-wallet');
      case 'import-wallet':
        return at(importWallet, null, '/import-wallet');
      case 'rewards' || 'wallet' || 'staking':
        return at(wallet);
      case 'marketplace' || 'trade' || 'auction' || 'editions':
        return at(marketplace);
      case 'governance' || 'dao' || 'dao_hub':
        return at(governance);
      case 'web3':
        return at(wallet);
      case 'mint':
        return at(collectible);
    }
    if (head == 'community' && parts.length >= 2) {
      final section = parts[1].toLowerCase();
      if (section == 'comments') {
        return at(post, _first([query['postId'], query['post_id']]));
      }
      if (section == 'posts') {
        return at(post, parts.length >= 3 ? _first([parts[2]]) : null);
      }
      if (const {'profile', 'profiles', 'users'}.contains(section)) {
        return at(profile, parts.length >= 3 ? _first([parts[2]]) : null);
      }
    }
    switch (head) {
      case 'comments':
        return at(post, _first([query['postId'], query['post_id']]));
      case 'ar_event':
        return at(event, second);
      case 'markers':
        return at(marker, second);
      case 'users':
        return at(profile, second);
      case 'achievement' ||
            'achievements' ||
            'badge' ||
            'badges' ||
            'challenge':
        return at(achievement);
      case 'saved':
        return at(saved);
      case 'collab' || 'collab_invite' || 'project':
        return at(invites);
      case 'invites':
        return at(invites);
      case 'support' || 'help':
        return at(help);
      case 'messages':
        return at(
            messages,
            _first([
              second,
              query['conversationId'],
              args['conversationId'],
              args['conversation_id'],
              args['targetId']
            ]));
    }
    if (head == 'exhibition') {
      return at(
          exhibition,
          _first([
            query['id'],
            query['exhibitionId'],
            query['exhibition_id'],
            second,
            args['exhibitionId'],
            args['id'],
            args['exhibition_id'],
            if (arguments is String) arguments
          ]));
    }
    final target = const ShareDeepLinkParser().parse(uri);
    if (target != null) return _public(target, uri);
    // A localized list URL lacks the third segment required for a share
    // target. Never interpret its translated section name as an entity ID.
    final listHead = (head == 'en' || head == 'sl') && parts.length == 2
        ? second?.toLowerCase()
        : head;
    final kind = switch (listHead) {
      'community' || 'posts' || 'post' || 'p' || 'objave' => post,
      'artworks' || 'artwork' || 'a' || 'umetnine' => artwork,
      'user' || 'profile' || 'profiles' || 'u' || 'profili' => profile,
      'event' || 'events' || 'e' || 'dogodki' => event,
      'exhibitions' || 'x' || 'razstave' => exhibition,
      'institutions' || 'institucije' || 'i' => institution,
      'm' || 'marker' || 'zemljevid' => marker,
      'map' when head == 'en' || head == 'sl' => marker,
      'collections' || 'collection' || 'c' || 'zbirke' => saved,
      'nft' ||
      'nfts' ||
      'n' ||
      'collectible' ||
      'collectibles' ||
      'zbirateljski-predmeti' =>
        collectible,
      _ => ordinary,
    };
    if (kind == ordinary) return at(ordinary);
    return at(
        kind,
        _first([
          query['id'],
          query['${kind.name}Id'],
          query['${kind.name}_id'],
          args['${kind.name}Id'],
          args['${kind.name}_id'],
          args['id'],
          if (arguments is String) arguments
        ]));
  }

  static ResolvedDestination _notice(Map<String, dynamic> raw,
      {ActivityCategory? category, String? action}) {
    final payload = _map(raw['payload']);
    final nested = <String, dynamic>{
      ..._map(raw['metadata']),
      ...payload,
      ..._map(payload['data']),
      ..._map(raw['data'])
    };
    final data = <String, dynamic>{...nested, ...raw};
    String? field(List<String> names) => _first(names.map((key) => data[key]));
    final type = _first([
      nested['type'],
      field(['type', 'interactionType', 'category', 'eventType'])
    ])?.toLowerCase();
    final explicit = _first([action, data['actionUrl'], data['action_url']]);
    final uri = explicit == null ? null : Uri.tryParse(explicit);
    final link = uri == null ? null : _address(uri);
    // Never combine a target type with an entity ID (or vice versa).
    final targetType = field(['targetType', 'target_type']);
    final typedTarget =
        (targetType ?? field(['entityType', 'entity_type']))?.toLowerCase();
    final targetId = targetType == null
        ? field(['entityId', 'entity_id'])
        : field(['targetId', 'target_id']);
    final entity = switch (typedTarget) {
      'artwork' || 'artworks' => artwork,
      'post' || 'posts' => post,
      'event' || 'events' => event,
      'exhibition' || 'exhibitions' => exhibition,
      'profile' || 'user' => profile,
      'marker' => marker,
      'institution' => institution,
      'collection' => collection,
      'nft' || 'collectible' => collectible,
      _ => ordinary,
    };
    final notificationType = switch (type) {
      'direct_message' || 'dm' || 'message' => messages,
      'community_post' || 'community_interaction' => post,
      'ar_event' => event,
      'trading' || 'auction' => marketplace,
      'staking' => wallet,
      'collection' => saved,
      'collaboration' => invites,
      'challenge' => achievement,
      'collab_invite' =>
        entity == event || entity == exhibition ? entity : invites,
      _ => ordinary,
    };
    final activity = category == null || category == ActivityCategory.system
        ? activityCategoryFromString(type)
        : category;
    var kind = link?.kind ?? ordinary;
    if (kind == ordinary || (kind == invites && type == 'collab_invite')) {
      kind = notificationType != ordinary
          ? notificationType
          : switch (activity) {
              ActivityCategory.like ||
              ActivityCategory.comment ||
              ActivityCategory.mention ||
              ActivityCategory.share =>
                post,
              ActivityCategory.ar || ActivityCategory.discovery => artwork,
              ActivityCategory.follow => profile,
              ActivityCategory.save => saved,
              ActivityCategory.achievement => achievement,
              ActivityCategory.nft => mintedArtwork,
              ActivityCategory.reward => wallet,
              ActivityCategory.system => entity,
            };
    }
    if (activity == ActivityCategory.nft && kind == artwork) {
      kind = mintedArtwork;
    }
    // Its target is the artwork, but it opens the owner's answer, not the work.
    if (type == 'spatial_scan_offered') kind = preparedScan;
    final sender = _map(data['sender']);
    final postId = field([
      'postId',
      'post_id',
      'postID',
      'parentPostId',
      'targetPostId',
      'commentPostId'
    ]);
    final artworkId = field(['artworkId', 'artwork_id']);
    final userId = _first([
      field([
        'userId',
        'user_id',
        'walletAddress',
        'wallet_address',
        'targetWallet',
        'followerWallet',
        'target_wallet'
      ]),
      sender['walletAddress'],
      sender['wallet_address'],
      sender['wallet'],
      sender['id']
    ]);
    if (kind == ordinary && explicit == null) {
      if (postId != null) {
        kind = post;
      } else if (artworkId != null) {
        kind = artwork;
      } else if (userId != null) {
        kind = profile;
      }
    }
    final id = (kind == preparedScan ? artworkId ?? targetId : null) ??
        link?.id ??
        (kind == entity && kind != ordinary ? targetId : null) ??
        switch (kind) {
          post => postId,
          artwork || mintedArtwork => artworkId,
          profile => userId,
          event => field(['eventId', 'event_id']),
          exhibition => field(['exhibitionId', 'exhibition_id']),
          collection => field(['collectionId', 'collection_id']),
          institution => field(['institutionId', 'institution_id']),
          collectible => field(['nftId', 'nft_id']),
          marker => field(['markerId', 'marker_id']),
          messages => field([
              'conversationId',
              'conversation_id',
              if (typedTarget == null || typedTarget == 'conversation')
                'targetId'
            ]),
          _ => null,
        };
    return ResolvedDestination(kind,
        id: id,
        uri: link?.uri,
        attendanceMarkerId: link?.attendanceMarkerId,
        target: link?.target,
        messageEventId: kind == messages ? field(['eventId']) : null);
  }
}
