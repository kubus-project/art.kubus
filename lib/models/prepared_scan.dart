import 'kubus_node_models.dart';

/// One file of a scan the team prepared, as the artist's private read lists it.
class PreparedScanFile {
  const PreparedScanFile({
    required this.id,
    required this.slot,
    required this.format,
    required this.sizeBytes,
    required this.contentPath,
  });

  final String id;

  /// `light` or `finest`, the word `filesViewed` uses.
  final String slot;
  final String format;
  final int sizeBytes;

  /// The route that serves the bytes to the owner's account only.
  final String contentPath;

  /// The id as a content id: the viewer's variants are named by one.
  String get cid => 'own${id.replaceAll('-', '')}';

  SpatialVariant get variant => SpatialVariant(
        role: slot == 'finest' ? 'spatial_archive' : 'spatial_preview',
        cid: cid,
        sizeBytes: sizeBytes,
        mimeType: 'application/octet-stream',
        format: format,
        storageClass: slot == 'finest' ? 'cold' : 'hot',
      );

  static PreparedScanFile? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final slot = json['slot'];
    final path = json['contentUrl'];
    if (id is! String || (slot != 'light' && slot != 'finest')) return null;
    // Only the private prepared-scan route is ever asked with the token.
    if (path is! String ||
        !path.startsWith('/api/publications/spatial/prepared/') ||
        path.contains('..')) {
      return null;
    }
    return PreparedScanFile(
      id: id,
      slot: slot as String,
      format: (json['format'] ?? '').toString(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      contentPath: path,
    );
  }
}

/// The permission the answer rests on; only what the server sends as true is
/// ever said on the page.
class PreparedScanPermission {
  const PreparedScanPermission({
    required this.display,
    required this.downloads,
    required this.ipfs,
  });

  final bool display;
  final bool downloads;
  final bool ipfs;
}

/// The owner's view of a prepared scan
/// (`GET /api/publications/spatial/prepared/:artworkId`).
class PreparedScan {
  const PreparedScan({
    required this.artworkId,
    required this.artworkTitle,
    required this.state,
    required this.candidateDigest,
    required this.canConfirm,
    required this.capturedByArtist,
    required this.files,
    this.capturedAt,
    this.capturedBy,
    this.transform,
    this.permission,
    this.publicView = false,
    this.publicDownload = false,
    this.copiesMayRemain = false,
  });

  final String artworkId;
  final String artworkTitle;
  final String state;
  final String? candidateDigest;
  final bool canConfirm;
  final bool capturedByArtist;
  final DateTime? capturedAt;
  final String? capturedBy;
  final Map<String, dynamic>? transform;
  final List<PreparedScanFile> files;
  final PreparedScanPermission? permission;
  final bool publicView, publicDownload, copiesMayRemain;

  bool get offered => state == 'offered';

  factory PreparedScan.fromJson(Map<String, dynamic> json) {
    final files = json['files'] is Map ? json['files'] as Map : const {};
    final permission = json['permission'];
    final publishing =
        json['publishing'] is Map ? json['publishing'] as Map : const {};
    final by = (json['capturedBy'] ?? '').toString().trim();
    return PreparedScan(
      artworkId: (json['artworkId'] ?? '').toString(),
      artworkTitle: (json['artworkTitle'] ?? '').toString(),
      state: (json['state'] ?? '').toString(),
      candidateDigest: json['candidateDigest'] as String?,
      canConfirm: json['canConfirm'] == true,
      capturedByArtist: json['capturedByArtist'] == true,
      capturedAt: DateTime.tryParse((json['capturedAt'] ?? '').toString()),
      capturedBy: by.isEmpty ? null : by,
      transform: json['transform'] is Map
          ? Map<String, dynamic>.from(json['transform'] as Map)
          : null,
      files: <PreparedScanFile>[
        for (final slot in const ['light', 'finest'])
          if (PreparedScanFile.fromJson(files[slot]) case final file?) file,
      ],
      permission: permission is Map
          ? PreparedScanPermission(
              display: permission['display'] == true,
              downloads: permission['downloads'] == true,
              ipfs: permission['ipfs'] == true,
            )
          : null,
      publicView: publishing['publicView'] == true,
      publicDownload: publishing['download'] == true,
      copiesMayRemain: publishing['ipfsCopiesMayRemain'] == true,
    );
  }
}
