/// Share target types used by sharing helpers and analytics.
///
/// Keep this file dependency-light so it can be used by services without
/// importing UI code.
enum ShareEntityType {
  post,
  artwork,
  marker,
  event,
  exhibition,
  profile,
  nft,
  collection,
  institution,
}

enum ShareAction {
  createPost,
  sendMessage,
  shareExternal,
  copyLink,
}

extension ShareEntityTypeX on ShareEntityType {
  /// The word for this kind in a public address, in English and in Slovene.
  (String, String) get publicWords => switch (this) {
        ShareEntityType.artwork => ('artworks', 'umetnine'),
        ShareEntityType.profile => ('profiles', 'profili'),
        ShareEntityType.event => ('events', 'dogodki'),
        ShareEntityType.exhibition => ('exhibitions', 'razstave'),
        ShareEntityType.post => ('posts', 'objave'),
        ShareEntityType.collection => ('collections', 'zbirke'),
        ShareEntityType.nft => ('collectibles', 'zbirateljski-predmeti'),
        ShareEntityType.marker => ('map', 'zemljevid'),
        ShareEntityType.institution => ('institutions', 'institucije'),
      };

  /// The path of the public page (`/en/artworks/{id}`, `/sl/umetnine/{id}`);
  /// any language other than `sl` is English.
  String publicPath(String id, String languageCode) {
    final (en, sl) = publicWords;
    final head = languageCode == 'sl' ? 'sl/$sl' : 'en/$en';
    return '/$head/${Uri.encodeComponent(id.trim())}';
  }

  /// Stable string sent to backend/analytics.
  String get analyticsTargetType {
    switch (this) {
      case ShareEntityType.post:
        return 'post';
      case ShareEntityType.artwork:
        return 'artwork';
      case ShareEntityType.marker:
        return 'marker';
      case ShareEntityType.event:
        return 'event';
      case ShareEntityType.exhibition:
        return 'exhibition';
      case ShareEntityType.profile:
        return 'profile';
      case ShareEntityType.nft:
        return 'nft';
      case ShareEntityType.collection:
        return 'collection';
      case ShareEntityType.institution:
        return 'institution';
    }
  }
}

/// Minimal description of what is being shared.
class ShareTarget {
  const ShareTarget({
    required this.type,
    required this.shareId,
    this.title,
  });

  final ShareEntityType type;
  final String shareId;
  final String? title;

  factory ShareTarget.post({required String postId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.post, shareId: postId, title: title);
  }

  factory ShareTarget.artwork({required String artworkId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.artwork, shareId: artworkId, title: title);
  }

  factory ShareTarget.artworkDetail({
    required String artworkId,
    required ShareEntityType publicEntityType,
    required String publicEntityId,
    String? title,
  }) =>
      publicEntityType == ShareEntityType.nft
          ? ShareTarget.nft(mintAddress: publicEntityId, title: title)
          : ShareTarget.artwork(artworkId: artworkId, title: title);

  factory ShareTarget.marker({required String markerId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.marker, shareId: markerId, title: title);
  }

  factory ShareTarget.event({required String eventId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.event, shareId: eventId, title: title);
  }

  factory ShareTarget.exhibition(
      {required String exhibitionId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.exhibition, shareId: exhibitionId, title: title);
  }

  factory ShareTarget.profile({
    String? walletAddress,
    String? profileId,
    String? title,
  }) {
    final identifier = (profileId ?? walletAddress ?? '').trim();
    if (identifier.isEmpty) {
      throw ArgumentError('A profile ID or wallet address is required.');
    }
    return ShareTarget(
      type: ShareEntityType.profile,
      shareId: identifier,
      title: title,
    );
  }

  factory ShareTarget.nft({required String mintAddress, String? title}) {
    return ShareTarget(
        type: ShareEntityType.nft, shareId: mintAddress, title: title);
  }

  factory ShareTarget.collection(
      {required String collectionId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.collection, shareId: collectionId, title: title);
  }

  /// An institution record (not an account profile): its public page is
  /// /en/institutions/{id} and /sl/institucije/{id}.
  factory ShareTarget.institution(
      {required String institutionId, String? title}) {
    return ShareTarget(
        type: ShareEntityType.institution,
        shareId: institutionId,
        title: title);
  }
}
