import 'package:latlong2/latlong.dart';

import '../community/art_discovery.dart';
import '../community/community_interactions.dart';
import '../l10n/app_localizations.dart';
import '../models/community_group.dart';
import '../models/community_subject.dart';
import '../providers/community_hub_provider.dart';
import 'media_url_resolver.dart';

enum CommunityComposerCategoryKey {
  post,
  artDrop,
  artReview,
  event,
  question,
}

enum CommunityComposerCategoryLabelVariant {
  mobile,
  desktop,
}

class CommunityComposerCategorySpec {
  final String value;
  final CommunityComposerCategoryKey key;

  const CommunityComposerCategorySpec({
    required this.value,
    required this.key,
  });
}

const List<CommunityComposerCategorySpec> communityComposerCategorySpecs = [
  CommunityComposerCategorySpec(
    value: 'post',
    key: CommunityComposerCategoryKey.post,
  ),
  CommunityComposerCategorySpec(
    value: 'art_drop',
    key: CommunityComposerCategoryKey.artDrop,
  ),
  CommunityComposerCategorySpec(
    value: 'art_review',
    key: CommunityComposerCategoryKey.artReview,
  ),
  CommunityComposerCategorySpec(
    value: 'event',
    key: CommunityComposerCategoryKey.event,
  ),
  CommunityComposerCategorySpec(
    value: 'question',
    key: CommunityComposerCategoryKey.question,
  ),
];

String communityComposerCategoryLabel(
  AppLocalizations l10n,
  CommunityComposerCategoryKey key, {
  required CommunityComposerCategoryLabelVariant variant,
}) {
  // R74 uses one shared row and the same words on phone and desktop.
  switch (key) {
    case CommunityComposerCategoryKey.post:
      return l10n.communityComposerCategoryPostLabel;
    case CommunityComposerCategoryKey.artDrop:
      return l10n.communityComposerCategoryArtDropLabel;
    case CommunityComposerCategoryKey.artReview:
      return l10n.communityComposerCategoryArtReviewLabel;
    case CommunityComposerCategoryKey.event:
      return l10n.communityComposerCategoryEventLabel;
    case CommunityComposerCategoryKey.question:
      return l10n.communityComposerCategoryQuestionLabel;
  }
}

String communityComposerCategoryDescription(
  AppLocalizations l10n,
  CommunityComposerCategoryKey key,
) {
  switch (key) {
    case CommunityComposerCategoryKey.post:
      return l10n.communityComposerCategoryPostDescription;
    case CommunityComposerCategoryKey.artDrop:
      return l10n.communityComposerCategoryArtDropDescription;
    case CommunityComposerCategoryKey.artReview:
      return l10n.communityComposerCategoryArtReviewDescription;
    case CommunityComposerCategoryKey.event:
      return l10n.communityComposerCategoryEventDescription;
    case CommunityComposerCategoryKey.question:
      return l10n.communityComposerCategoryQuestionDescription;
  }
}

String communitySubjectTypeLabel(
  AppLocalizations l10n,
  String type, {
  String? fallback,
}) {
  switch (type.toLowerCase()) {
    case 'artwork':
      return l10n.commonArtwork;
    case 'exhibition':
      return l10n.commonExhibition;
    case 'collection':
      return l10n.commonCollection;
    case 'institution':
      return l10n.commonInstitution;
    default:
      return fallback ?? l10n.commonDetails;
  }
}

bool artDiscoveryMatches(
  ArtDiscoveryItem item,
  String query,
  bool Function(CommunityPost) postMatches,
) {
  switch (item.kind) {
    case ArtDiscoveryKind.post:
      return postMatches(item.post!);
    case ArtDiscoveryKind.artwork:
      final art = item.artwork!;
      return art.title.toLowerCase().contains(query) ||
          art.artist.toLowerCase().contains(query) ||
          art.tags.any((tag) => tag.toLowerCase().contains(query));
    case ArtDiscoveryKind.exhibition:
      final show = item.exhibition!;
      return show.title.toLowerCase().contains(query) ||
          (show.locationName ?? '').toLowerCase().contains(query);
  }
}

CommunitySubjectRef? communityDraftSubjectRef(CommunityPostDraft draft) {
  if (draft.subjects.isNotEmpty) {
    return draft.subjects.first;
  }
  final type = (draft.subjectType ?? '').trim();
  final id = (draft.subjectId ?? '').trim();
  if (type.isEmpty || id.isEmpty) {
    return null;
  }
  return CommunitySubjectRef(type: type, id: id);
}

CommunitySubjectPreview? resolveCommunityDraftSubjectPreview({
  required CommunityPostDraft draft,
  CommunitySubjectPreview? providerPreview,
}) {
  if (providerPreview != null) {
    return providerPreview;
  }

  if (draft.subjects.isNotEmpty) {
    final first = draft.subjects.first;
    if ((first.title ?? '').trim().isNotEmpty) {
      return CommunitySubjectPreview(
        ref: first,
        title: first.title!.trim(),
        subtitle: first.subtitle,
        imageUrl: MediaUrlResolver.resolveDisplayUrl(first.imageUrl),
      );
    }
  }

  final artwork = draft.artwork;
  if (artwork == null) {
    return null;
  }

  return CommunitySubjectPreview(
    ref: CommunitySubjectRef(type: 'artwork', id: artwork.id),
    title: artwork.title,
    imageUrl: MediaUrlResolver.resolveDisplayUrl(artwork.imageUrl),
  );
}

CommunityGroupSummary communityGroupSummaryFromReference(
  CommunityGroupReference group,
) {
  return CommunityGroupSummary(
    id: group.id,
    name: group.name,
    slug: group.slug,
    coverImage: group.coverImage,
    description: group.description,
    isPublic: true,
    ownerWallet: '',
    memberCount: 0,
    isMember: false,
    isOwner: false,
  );
}

LatLng? communityLocationToLatLng(CommunityLocation location) {
  final lat = location.lat;
  final lng = location.lng;
  if (lat == null || lng == null) {
    return null;
  }
  return LatLng(lat, lng);
}

String communityComposerPostType({
  required bool hasImage,
  bool hasVideo = false,
}) {
  if (hasVideo) {
    return 'video';
  }
  if (hasImage) {
    return 'image';
  }
  return 'text';
}
