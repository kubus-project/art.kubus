import '../config/config.dart';
import 'community_interactions.dart';

const List<String> _videoExtensions = <String>[
  '.mp4',
  '.m4v',
  '.mov',
  '.webm',
  '.ogv',
];

/// Still-image extensions a video poster may use.
const List<String> _posterExtensions = <String>[
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
];

/// Fragment key that marks a stored media reference as a video when its URL
/// carries no file extension (an IPFS gateway path, for example).
///
/// The Community API stores `mediaUrls` as plain strings with no per-item type,
/// and a fragment is never sent to a server, so the hint travels inside the
/// existing reference without any schema or storage change. Old posts have no
/// hint and keep being classified by extension.
const String kCommunityMediaVideoHint = 'kubus-media=video';

/// Fragment key that carries a video's poster: the name of a still image in the
/// video's own folder. Posts of older apps carry a whole reference instead,
/// percent-encoded once.
///
/// It is honoured only together with [kCommunityMediaVideoHint]. Only the first
/// occurrence counts, and an unknown or invalid value means no poster.
const String kCommunityMediaPosterHintKey = 'kubus-poster';

/// Longest poster reference, measured after decoding.
const int kCommunityMediaPosterMaxLength = 2000;

/// Whether [url] points at a video, judged by an explicit video hint in its
/// fragment, or else by its path extension.
///
/// Query strings are ignored. A URL with neither renders as an image.
bool communityMediaUrlIsVideo(String url) {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri != null && uri.hasFragment) {
    final hints = uri.fragment.split('&');
    if (hints.contains(kCommunityMediaVideoHint)) return true;
  }
  final path = (uri?.path ?? trimmed).toLowerCase();
  return _videoExtensions.any(path.endsWith);
}

/// The poster declared on the video reference [url], or null.
///
/// The poster counts only when the URL also carries the video hint. A plain
/// file name means the video's own folder; anything else is decoded exactly
/// once. Both must pass [communityMediaPosterReferenceIsAccepted].
String? communityMediaPosterReference(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasFragment) return null;
  final hints = uri.fragment.split('&');
  if (!hints.contains(kCommunityMediaVideoHint)) return null;
  for (final hint in hints) {
    final separator = hint.indexOf('=');
    if (separator < 0) continue;
    if (hint.substring(0, separator) != kCommunityMediaPosterHintKey) continue;
    final raw = hint.substring(separator + 1);
    final poster = _posterFileName.hasMatch(raw)
        ? '${_folderOf(communityMediaVideoSourceUrl(url))}$raw'
        : _decodeOnce(raw);
    if (poster == null) return null;
    return communityMediaPosterReferenceIsAccepted(poster) ? poster : null;
  }
  return null;
}

/// The video's own reference without its hints, for playback and resolution.
String communityMediaVideoSourceUrl(String url) {
  final trimmed = url.trim();
  final hashAt = trimmed.indexOf('#');
  return hashAt < 0 ? trimmed : trimmed.substring(0, hashAt);
}

/// A file name that cannot lead out of its folder.
final RegExp _posterFileName = RegExp(r'^(?!\.{1,2}$)[A-Za-z0-9._-]{1,255}$');

String _folderOf(String reference) =>
    reference.substring(0, reference.lastIndexOf('/') + 1);

/// Whether [raw] (already decoded) may be used as a video poster.
///
/// Accepted forms: `https://` on a public host, `/uploads/...` on this origin,
/// and `ipfs://CID[/path]`. The path must end in .jpg, .jpeg, .png or .webp.
/// A video, a fragment, whitespace or control characters, an unsafe scheme or a
/// private host are all refused. Display still resolves through
/// `MediaUrlResolver`, which fails closed on its own rules.
bool communityMediaPosterReferenceIsAccepted(String raw) {
  if (raw.isEmpty || raw.trim() != raw) return false;
  if (raw.length > kCommunityMediaPosterMaxLength) return false;
  if (raw.contains('#') || raw.contains('\\')) return false;
  for (final unit in raw.codeUnits) {
    if (unit <= 0x20 || unit == 0x7f) return false;
  }
  // Dot segments are refused on the raw text: Uri does not keep them apart.
  if (raw.split('/').any((segment) => segment == '..' || segment == '.')) {
    return false;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null) return false;
  final path = uri.path.toLowerCase();
  if (_videoExtensions.any(path.endsWith)) return false;
  if (!_posterExtensions.any(path.endsWith)) return false;

  if (!uri.hasScheme) {
    // Only same-origin upload paths; no protocol-relative references.
    return raw.startsWith('/uploads/') && !raw.startsWith('//');
  }
  switch (uri.scheme.toLowerCase()) {
    case 'ipfs':
      return RegExp(r'^[A-Za-z0-9]+$').hasMatch(uri.host) && !uri.hasPort;
    case 'https':
      if (uri.userInfo.isNotEmpty || uri.host.isEmpty) return false;
      return _isPublicHost(uri.host.toLowerCase());
    default:
      return false;
  }
}

/// The reference to publish for an uploaded file.
///
/// A video gets the explicit hint when its URL does not already say it is one,
/// so the feed does not show it as a broken image. An accepted [posterUrl] from
/// the video's own folder travels as the poster hint, by file name only,
/// because the server takes no other form; any other still is left out. Images,
/// and videos with a recognisable extension and no poster, are published
/// exactly as uploaded.
String communityMediaReferenceForPost(
  String url, {
  required bool isVideo,
  String? posterUrl,
  double? aspectRatio,
}) {
  final reference = _communityMediaReferenceForPost(url,
      isVideo: isVideo, posterUrl: posterUrl);
  if (!isVideo ||
      aspectRatio == null ||
      !aspectRatio.isFinite ||
      aspectRatio <= 0) {
    return reference;
  }
  final separator = reference.contains('#') ? '&' : '#';
  return '$reference${separator}kubus-aspect=${aspectRatio.toStringAsFixed(6)}';
}

/// Recorded media geometry travels beside the existing type/poster hints. It
/// affects presentation only, never classification, permissions or playback.
double? communityMediaVideoAspect(String url) {
  if (!communityMediaUrlIsVideo(url)) return null;
  final fragment = Uri.tryParse(url)?.fragment ?? '';
  for (final hint in fragment.split('&')) {
    if (!hint.startsWith('kubus-aspect=')) continue;
    final aspect = double.tryParse(hint.substring('kubus-aspect='.length));
    return aspect != null && aspect.isFinite && aspect > 0 ? aspect : null;
  }
  return null;
}

String _communityMediaReferenceForPost(
  String url, {
  required bool isVideo,
  String? posterUrl,
}) {
  final trimmed = url.trim();
  if (!isVideo) return trimmed;
  final poster = posterUrl?.trim() ?? '';
  final source = communityMediaVideoSourceUrl(trimmed);
  final folder = _folderOf(source);
  if (communityMediaPosterReferenceIsAccepted(poster) &&
      poster.startsWith(folder) &&
      _posterFileName.hasMatch(poster.substring(folder.length))) {
    return '$source#$kCommunityMediaVideoHint'
        '&$kCommunityMediaPosterHintKey=${poster.substring(folder.length)}';
  }
  if (communityMediaUrlIsVideo(trimmed)) return trimmed;
  final hashAt = trimmed.indexOf('#');
  if (hashAt < 0) return '$trimmed#$kCommunityMediaVideoHint';
  final existing = trimmed.substring(hashAt + 1);
  return existing.isEmpty
      ? '$trimmed$kCommunityMediaVideoHint'
      : '$trimmed&$kCommunityMediaVideoHint';
}

/// The still image that stands in for [post] where a picture is needed (the
/// art feed, saved items, search results).
///
/// When the first item is a video, its poster is used; with no poster, the
/// first image in the post is used instead. Otherwise the first item itself.
/// Null when no still is available.
String? communityPostPreviewImageUrl(CommunityPost post) =>
    communityMediaPreviewStill(<String?>[post.imageUrl, ...post.mediaUrls]);

/// Ordered media references for a compact preview. Keep the still chosen by
/// [communityPostPreviewImageUrl] first, but preserve every stored item so the
/// compact carousel can disclose the remaining count. A video's own poster
/// stays associated with that video reference. With multi-media off the still
/// stands alone.
List<String> communityPostPreviewMediaUrls(
  CommunityPost post, {
  bool? multiMediaEnabled,
}) {
  final enabled =
      multiMediaEnabled ?? AppConfig.isFeatureEnabled('communityMultiMedia');
  final media = communityPostMediaUrls(post, multiMediaEnabled: enabled);
  final still = communityPostPreviewImageUrl(post);
  if (media.isEmpty || still == null) return media;
  final firstVideoPoster = communityMediaUrlIsVideo(media.first)
      ? communityMediaPosterReference(media.first)
      : null;
  if (still == firstVideoPoster) return media;
  if (!enabled) return <String>[still];
  final stillIndex = media.indexOf(still);
  if (stillIndex == 0) return media;
  if (stillIndex < 0) return <String>[still, ...media];
  return <String>[
    still,
    ...media.take(stillIndex),
    ...media.skip(stillIndex + 1),
  ];
}

/// The still for an ordered list of stored media references: the one rule
/// behind every picture-sized stand-in for a post, wherever its references come
/// from (a [CommunityPost], or a search row's raw fields). See
/// [communityPostPreviewImageUrl].
String? communityMediaPreviewStill(Iterable<String?> references) {
  final items = <String>[];
  for (final reference in references) {
    final url = reference?.trim() ?? '';
    if (url.isNotEmpty) items.add(url);
  }
  if (items.isEmpty) return null;
  final first = items.first;
  if (!communityMediaUrlIsVideo(first)) return first;
  final poster = communityMediaPosterReference(first);
  if (poster != null) return poster;
  for (final item in items.skip(1)) {
    if (!communityMediaUrlIsVideo(item)) return item;
  }
  return null;
}

/// The media shown for [post]. Uses `mediaUrls` when present, and falls back to
/// the single `imageUrl` for legacy posts. Empty values are dropped.
///
/// With multi-media off, only the first item is shown, so a post that already
/// holds several URLs renders as a single panel. The stored media is unchanged.
List<String> communityPostMediaUrls(
  CommunityPost post, {
  bool? multiMediaEnabled,
}) {
  final urls = _storedMediaUrls(post);
  final enabled =
      multiMediaEnabled ?? AppConfig.isFeatureEnabled('communityMultiMedia');
  if (enabled || urls.length <= 1) return urls;
  return List<String>.unmodifiable(<String>[urls.first]);
}

List<String> _storedMediaUrls(CommunityPost post) {
  final urls = post.mediaUrls
      .map((url) => url.trim())
      .where((url) => url.isNotEmpty)
      .toList(growable: false);
  if (urls.isNotEmpty) return urls;
  final legacy = post.imageUrl?.trim() ?? '';
  return legacy.isEmpty ? const <String>[] : <String>[legacy];
}

String? _decodeOnce(String raw) {
  try {
    return Uri.decodeComponent(raw);
  } on FormatException {
    return null;
  }
}

/// Refuses hosts that point at this machine or a private network. The real
/// safety boundary is the display resolver; this keeps the contract honest.
bool _isPublicHost(String host) {
  if (host.isEmpty || host.contains('[') || host.contains(':')) return false;
  if (host == 'localhost' || host.endsWith('.localhost')) return false;
  if (host.endsWith('.local') || host.endsWith('.internal')) return false;
  if (!host.contains('.')) return false;
  final ipv4 =
      RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(host);
  if (ipv4 != null) {
    final a = int.parse(ipv4.group(1)!);
    final b = int.parse(ipv4.group(2)!);
    if (a == 0 || a == 10 || a == 127) return false;
    if (a == 169 && b == 254) return false;
    if (a == 172 && b >= 16 && b <= 31) return false;
    if (a == 192 && b == 168) return false;
    if (a >= 224) return false;
  }
  return true;
}
