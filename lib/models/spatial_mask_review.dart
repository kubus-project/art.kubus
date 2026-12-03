/// The mask review of one reconstruction attempt, as the app reads and answers it.
///
/// Before an attempt trains, the requester's Node masks every face it finds and
/// the artist checks those areas. Nothing here decides anything for the
/// backend: the decision rules are repeated so the confirm button is never
/// offered for a body the backend would refuse. The backend is the authority,
/// and a refusal still surfaces as an error.
///
/// Private image bytes are not part of these models. They are fetched through
/// the API client when a screen shows them.
library;

/// The notice version the app shows. The backend refuses a decision made
/// against any other version, so a changed notice is shown again first.
const String spatialMaskReviewNoticeVersion = 'mask-review-notice/1';

/// The longest note the backend accepts, counted in code points.
const int spatialMaskReviewNoteMaxLength = 200;

/// Removes control characters, trims, and keeps at most
/// [spatialMaskReviewNoteMaxLength] code points, as the backend counts them.
String cleanSpatialMaskNote(String raw) {
  final stripped = raw.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
  final runes = stripped.runes;
  if (runes.length <= spatialMaskReviewNoteMaxLength) return stripped;
  return String.fromCharCodes(runes.take(spatialMaskReviewNoteMaxLength))
      .trim();
}

int? _intOrNull(Object? value) => value is int ? value : null;

/// A set digest as the backend writes it: a SHA-256, 64 lowercase hex digits.
final _setDigestPattern = RegExp(r'^[0-9a-f]{64}$');

/// Whether [value] has the shape of the backend's set digest. The digest names
/// the set a decision or a picture belongs to, so anything else is refused
/// before a request is sent.
bool isSpatialMaskSetDigest(String value) => _setDigestPattern.hasMatch(value);

String? _setDigestOrNull(Object? value) =>
    value is String && isSpatialMaskSetDigest(value) ? value : null;

/// The review's numbers. The attempt view and the review itself describe
/// different things with the same shape, so every field is optional: the set
/// counts (images, regions, flagged) and the artist's decision counts
/// (shownNotAFace, shownConsent, addedMasks, excludedImages) arrive separately.
class SpatialMaskCounts {
  const SpatialMaskCounts({
    this.images,
    this.regions,
    this.flagged,
    this.shownNotAFace,
    this.shownConsent,
    this.addedMasks,
    this.excludedImages,
  });

  factory SpatialMaskCounts.fromJson(Map<String, dynamic> value) =>
      SpatialMaskCounts(
        images: _intOrNull(value['images']),
        regions: _intOrNull(value['regions']),
        flagged: _intOrNull(value['flagged']),
        shownNotAFace: _intOrNull(value['shownNotAFace']),
        shownConsent: _intOrNull(value['shownConsent']),
        addedMasks: _intOrNull(value['addedMasks']),
        excludedImages: _intOrNull(value['excludedImages']),
      );

  final int? images;
  final int? regions;
  final int? flagged;
  final int? shownNotAFace;
  final int? shownConsent;
  final int? addedMasks;
  final int? excludedImages;
}

/// The mask review as an attempt view carries it: whether this deployment
/// gates training on the review, and where the review stands.
///
/// The state is the review's own state. `closed` (or null) means there is no
/// review action: the attempt ended, or no review has been collected yet.
class SpatialMaskReviewSummary {
  const SpatialMaskReviewSummary({
    required this.isRequired,
    this.state,
    this.counts,
    this.decidedAt,
  });

  /// A view with no review at all: nothing gated, nothing to decide.
  static const none = SpatialMaskReviewSummary(isRequired: false);

  factory SpatialMaskReviewSummary.fromJson(Object? value) {
    if (value is! Map) return none;
    final counts = value['counts'];
    final decidedAt = value['decidedAt'] as String?;
    return SpatialMaskReviewSummary(
      isRequired: value['required'] == true,
      state: value['state'] as String?,
      counts: counts is Map
          ? SpatialMaskCounts.fromJson(counts.cast<String, dynamic>())
          : null,
      decidedAt: DateTime.tryParse(decidedAt ?? '')?.toLocal(),
    );
  }

  /// Whether training is gated on this deployment's review.
  final bool isRequired;

  /// The review's state, or null when no review exists yet.
  final String? state;
  final SpatialMaskCounts? counts;
  final DateTime? decidedAt;

  bool get awaitingDecision => state == 'awaiting';

  /// Whether the attempt has a review at all. The view names the review's state
  /// once one exists and reports null when none was collected, so the face
  /// advice follows this and not [isRequired]: a deployment that requires the
  /// review still gives the old advice to an attempt the review never reached.
  bool get hasReview => state != null;
}

/// One region of an image: a `masked` area the Node filled, or a `flagged`
/// area it found but did not fill, which the artist must decide.
class SpatialMaskRegion {
  SpatialMaskRegion.fromJson(Map<String, dynamic> value)
      : index = value['index'] as int,
        flagged = value['kind'] == 'flagged',
        box = [
          for (final edge in value['box'] as List) (edge as num).toDouble(),
        ];

  final int index;
  final bool flagged;

  /// `[x0, y0, x1, y1]` as fractions of the upright image, 0 to 1.
  final List<double> box;
}

/// One image of the set. A photo, or a frame taken from a video. The `input`
/// is the artist's own file name; the name is the Node's dataset name.
class SpatialMaskReviewImage {
  SpatialMaskReviewImage.fromJson(Map<String, dynamic> value)
      : name = value['name'] as String,
        isVideoFrame = value['kind'] == 'frame',
        input = value['input'] as String? ?? '',
        width = value['width'] as int,
        height = value['height'] as int,
        seconds = (value['seconds'] as num?)?.toDouble(),
        regions = [
          for (final region in value['regions'] as List? ?? const [])
            SpatialMaskRegion.fromJson(region as Map<String, dynamic>),
        ],
        thumbUrl = value['thumbUrl'] as String?,
        originalUrl = value['originalUrl'] as String?;

  final String name;
  final bool isVideoFrame;
  final String input;
  final int width;
  final int height;
  final double? seconds;
  final List<SpatialMaskRegion> regions;

  /// The address of the masked picture, as the artist's read gave it. It names
  /// the set in its `set` query parameter, so the picture is fetched from this
  /// address and from no other. Null only when the backend gave none.
  final String? thumbUrl;

  /// The address of the unmasked original, given for an image with areas only.
  final String? originalUrl;

  bool get hasRegions => regions.isNotEmpty;
  bool get hasFlagged => regions.any((region) => region.flagged);
  double get aspectRatio => width / height;
}

/// The review as the artist's read returns it. Images are listed only while the
/// review awaits a decision, so an empty list is the answer for any other state.
class SpatialMaskReviewSet {
  SpatialMaskReviewSet.fromJson(Map<String, dynamic> value)
      : state = value['state'] as String?,
        noticeVersion = value['noticeVersion'] as String?,
        manifestSha256 = _setDigestOrNull(value['manifestSha256']),
        counts = value['counts'] is Map
            ? SpatialMaskCounts.fromJson(
                (value['counts'] as Map).cast<String, dynamic>())
            : null,
        decision = value['decision'] is Map
            ? SpatialMaskCounts.fromJson(
                (value['decision'] as Map).cast<String, dynamic>())
            : null,
        images = [
          for (final image in value['images'] as List? ?? const [])
            SpatialMaskReviewImage.fromJson(image as Map<String, dynamic>),
        ];

  final String? state;
  final String? noticeVersion;

  /// The digest of this set, which the backend names as `manifestSha256`. The
  /// decisions carry it and every picture is read for it, so a set the Node has
  /// replaced since this read is refused instead of taking the artist's
  /// decisions. Null when the backend gave no usable digest: then nothing is
  /// offered to decide, and no picture is fetched.
  final String? manifestSha256;
  final SpatialMaskCounts? counts;
  final SpatialMaskCounts? decision;
  final List<SpatialMaskReviewImage> images;

  bool get awaitingDecision => state == 'awaiting';
  bool get noticeIsCurrent => noticeVersion == spatialMaskReviewNoticeVersion;

  /// Whether decisions may be made on this set: it awaits them, under the notice
  /// this app shows, and it names the digest the decisions must carry.
  bool get decidable =>
      awaitingDecision && noticeIsCurrent && manifestSha256 != null;

  /// A set that awaits decisions under this notice but names no usable digest.
  /// It cannot be decided on, and it is not a closed review either: the screen
  /// reports it as unreadable, so the artist can try again.
  bool get unreadable =>
      awaitingDecision && noticeIsCurrent && manifestSha256 == null;
}

/// What the artist does with one area.
enum SpatialMaskAction {
  /// Keep the area blurred. The default for a masked region.
  blur,

  /// Show the area: it is part of the artwork, not a face.
  notAFace,

  /// Show the area: the person whose face it is gave permission.
  permission,
}

/// The artist's choice for one area. A permission choice carries the artist's
/// attestation and an optional note. Neither leaves the app except as the
/// request body.
class SpatialMaskRegionChoice {
  const SpatialMaskRegionChoice(
    this.action, {
    this.attested = false,
    this.note = '',
  });

  final SpatialMaskAction action;

  /// The artist attests the permission. Only meaningful for [permission].
  final bool attested;
  final String note;

  bool get shown => action != SpatialMaskAction.blur;

  /// A permission choice is complete only once it is attested.
  bool get complete => action != SpatialMaskAction.permission || attested;
}

/// How many areas each decision produces, shown before the decisions are sent.
class SpatialMaskDecisionSummary {
  const SpatialMaskDecisionSummary({
    required this.leftOut,
    required this.blurred,
    required this.notAFace,
    required this.permission,
  });

  final int leftOut;
  final int blurred;
  final int notAFace;
  final int permission;
}

/// The artist's decisions for one review, and the request body they become.
///
/// Images start kept, and a masked area starts blurred. A flagged area has no
/// choice until the artist makes one, and the decisions cannot be sent until
/// every flagged area of a kept image has one.
class SpatialMaskDecisions {
  SpatialMaskDecisions(this.images, {required this.manifestSha256});

  final List<SpatialMaskReviewImage> images;

  /// The digest of the set these decisions were made on. It is sent with them,
  /// so the backend refuses them when the Node has replaced the set since the
  /// artist read it, even when the image names and areas still match.
  final String manifestSha256;

  /// Set when the artist has ticked the notice.
  bool noticeAccepted = false;

  final Set<String> _leftOut = {};
  final Map<String, Map<int, SpatialMaskRegionChoice>> _choices = {};

  bool isLeftOut(String imageName) => _leftOut.contains(imageName);

  void setLeftOut(String imageName, bool value) {
    if (value) {
      _leftOut.add(imageName);
    } else {
      _leftOut.remove(imageName);
    }
  }

  /// The artist's choice for [region], or the default when none is made: blur
  /// for a masked area, and null (undecided) for a flagged one.
  SpatialMaskRegionChoice? choiceFor(
      SpatialMaskReviewImage image, SpatialMaskRegion region) {
    final stored = _choices[image.name]?[region.index];
    if (stored != null) return stored;
    return region.flagged
        ? null
        : const SpatialMaskRegionChoice(SpatialMaskAction.blur);
  }

  /// Records a choice. A choice other than permission drops any attestation and
  /// note, so a permission given earlier never carries over to another choice.
  void choose(
    SpatialMaskReviewImage image,
    SpatialMaskRegion region,
    SpatialMaskAction action, {
    bool attested = false,
    String note = '',
  }) {
    final keepPermission = action == SpatialMaskAction.permission;
    final choice = SpatialMaskRegionChoice(
      action,
      attested: keepPermission && attested,
      note: keepPermission ? note : '',
    );
    _choices.putIfAbsent(image.name, () => {})[region.index] = choice;
  }

  bool _imageComplete(SpatialMaskReviewImage image) {
    if (isLeftOut(image.name)) return true;
    return image.regions.every((region) {
      final choice = choiceFor(image, region);
      return choice != null && choice.complete;
    });
  }

  /// At least one image stays. The backend refuses a review that leaves every
  /// image out, so the screen says so on its own, rather than asking for areas
  /// that no longer need a decision.
  bool get keepsAnyImage => images.any((image) => !isLeftOut(image.name));

  /// The decisions can be sent: the notice is ticked, every flagged area of a kept
  /// image has a complete choice, and at least one image stays.
  bool get canSend =>
      noticeAccepted && keepsAnyImage && images.every(_imageComplete);

  /// The body of `POST /api/spatial/reconstructions/:id/mask-review`. Every image
  /// is named, and every area of a kept image is listed, so the backend never
  /// has to guess a default. The set digest names the set the choices were made
  /// on; the backend checks it before it reads any choice.
  Map<String, dynamic> requestBody() {
    if (!canSend) throw StateError('Mask review decisions are incomplete');
    return {
      'manifestSha256': manifestSha256,
      'noticeVersion': spatialMaskReviewNoticeVersion,
      'noticeAccepted': true,
      'images': {
        for (final image in images) image.name: _imageBody(image),
      },
    };
  }

  Map<String, dynamic> _imageBody(SpatialMaskReviewImage image) {
    if (isLeftOut(image.name)) return {'exclude': true};
    return {
      'exclude': false,
      'regions': {
        for (final region in image.regions)
          '${region.index}': _regionBody(choiceFor(image, region)!),
      },
    };
  }

  Map<String, dynamic> _regionBody(SpatialMaskRegionChoice choice) {
    switch (choice.action) {
      case SpatialMaskAction.blur:
        return {'action': 'mask'};
      case SpatialMaskAction.notAFace:
        return {'action': 'show', 'reason': 'not_a_face'};
      case SpatialMaskAction.permission:
        final note = cleanSpatialMaskNote(choice.note);
        return {
          'action': 'show',
          'reason': 'consent',
          'consentAttested': true,
          if (note.isNotEmpty) 'note': note,
        };
    }
  }

  /// What the decisions will do, counted as the backend counts them.
  SpatialMaskDecisionSummary summary() {
    var blurred = 0;
    var notAFace = 0;
    var permission = 0;
    for (final image in images) {
      if (isLeftOut(image.name)) continue;
      for (final region in image.regions) {
        final choice = choiceFor(image, region);
        switch (choice?.action) {
          case SpatialMaskAction.blur:
            blurred += 1;
          case SpatialMaskAction.notAFace:
            notAFace += 1;
          case SpatialMaskAction.permission:
            permission += 1;
          case null:
            break;
        }
      }
    }
    return SpatialMaskDecisionSummary(
      leftOut: images.where((image) => isLeftOut(image.name)).length,
      blurred: blurred,
      notAFace: notAFace,
      permission: permission,
    );
  }
}
