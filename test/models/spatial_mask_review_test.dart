import 'package:art_kubus/models/spatial_mask_review.dart';
import 'package:art_kubus/models/spatial_source_intake.dart';
import 'package:flutter_test/flutter_test.dart';

/// A set digest as the backend writes it: 64 lowercase hex digits.
const _digest =
    'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90';

Map<String, dynamic> _region(int index, String kind, [List<num>? box]) => {
      'index': index,
      'kind': kind,
      'box': box ?? [0.1, 0.2, 0.3, 0.4],
    };

Map<String, dynamic> _photo(String name, List<Map<String, dynamic>> regions) =>
    {
      'name': name,
      'kind': 'photo',
      'input': '$name.jpg',
      'width': 1600,
      'height': 1200,
      'regions': regions,
      'thumbUrl':
          '/api/spatial/reconstructions/r/mask-review/images/thumb/$name',
      if (regions.isNotEmpty)
        'originalUrl':
            '/api/spatial/reconstructions/r/mask-review/images/original/$name',
    };

Map<String, dynamic> _attempt(Map<String, dynamic>? maskReview,
        {String state = 'preparing'}) =>
    {
      'id': 'attempt-1',
      'attempt': 1,
      'state': state,
      'stage': 'awaiting_mask_review',
      'feedback': <String, dynamic>{},
      if (maskReview != null) 'maskReview': maskReview,
    };

void main() {
  group('attempt view', () {
    test('parses an awaiting review with its set counts and decided time', () {
      final attempt = SpatialReconstruction.fromJson(_attempt({
        'required': true,
        'state': 'awaiting',
        'counts': {'images': 3, 'regions': 4, 'flagged': 1},
        'decidedAt': null,
      }));
      expect(attempt.maskReview.isRequired, isTrue);
      expect(attempt.maskReview.state, 'awaiting');
      expect(attempt.maskReview.counts!.images, 3);
      expect(attempt.maskReview.counts!.flagged, 1);
      expect(attempt.maskReview.decidedAt, isNull);
      expect(attempt.maskReviewAwaitingDecision, isTrue);
    });

    test('parses a decided review with the artist counts and the time', () {
      final attempt = SpatialReconstruction.fromJson(_attempt({
        'required': true,
        'state': 'decided',
        'counts': {
          'images': 3,
          'shownNotAFace': 1,
          'shownConsent': 2,
          'addedMasks': 0,
          'excludedImages': 1,
        },
        'decidedAt': '2026-11-28T10:15:00Z',
      }));
      expect(attempt.maskReview.counts!.shownConsent, 2);
      expect(attempt.maskReview.counts!.excludedImages, 1);
      expect(attempt.maskReview.decidedAt, isNotNull);
      expect(attempt.maskReviewAwaitingDecision, isFalse);
    });

    test('a review exists only when the view names its state', () {
      // The deployment flag does not make a review: an attempt the review never
      // reached reports no state, whether or not the review is required.
      for (final required in [true, false]) {
        final none = SpatialReconstruction.fromJson(_attempt({
          'required': required,
          'state': null,
          'counts': null,
          'decidedAt': null,
        }));
        expect(none.maskReview.isRequired, required);
        expect(none.maskReview.hasReview, isFalse,
            reason: 'required $required');
      }
      for (final state in ['collecting', 'awaiting', 'decided', 'closed']) {
        final review = SpatialReconstruction.fromJson(_attempt({
          'required': false,
          'state': state,
          'counts': null,
          'decidedAt': null,
        }));
        expect(review.maskReview.hasReview, isTrue, reason: state);
      }
      expect(
          SpatialReconstruction.fromJson(_attempt(null)).maskReview.hasReview,
          isFalse);
    });

    test('no maskReview key means no review and nothing to decide', () {
      final attempt = SpatialReconstruction.fromJson(_attempt(null));
      expect(attempt.maskReview.isRequired, isFalse);
      expect(attempt.maskReview.state, isNull);
      expect(attempt.maskReview.counts, isNull);
      expect(attempt.maskReviewAwaitingDecision, isFalse);
    });

    test('the closed state has no review action', () {
      final attempt = SpatialReconstruction.fromJson(_attempt({
        'required': true,
        'state': 'closed',
        'counts': null,
        'decidedAt': null,
      }));
      expect(attempt.maskReview.state, 'closed');
      expect(attempt.maskReviewAwaitingDecision, isFalse);
    });

    test('an awaiting review of an ended attempt is not actionable', () {
      for (final state in ['failed', 'cancelled', 'ready']) {
        final attempt = SpatialReconstruction.fromJson(_attempt({
          'required': true,
          'state': 'awaiting',
          'counts': null,
          'decidedAt': null,
        }, state: state));
        expect(attempt.maskReview.state, 'awaiting', reason: state);
        expect(attempt.maskReviewAwaitingDecision, isFalse, reason: state);
      }
    });

    test('recognises the mask review problem codes, and no others', () {
      for (final code in [
        'mask_review_expired',
        'mask_review_unsupported',
        'mask_review_failed',
        'mask_review_incomplete',
        'mask_review_invalid',
        'mask_review_too_many_regions',
        'mask_review_too_large',
        'face_masking_failed',
      ]) {
        final attempt = SpatialReconstruction.fromJson({
          ..._attempt(null, state: 'failed'),
          'problemCode': code,
        });
        expect(attempt.maskReviewProblem, isTrue, reason: code);
        expect(attempt.faceReviewRequired, isFalse, reason: code);
      }
      final other = SpatialReconstruction.fromJson({
        ..._attempt(null, state: 'failed'),
        'problemCode': 'processing_failed',
      });
      expect(other.maskReviewProblem, isFalse);
    });
  });

  group('review set', () {
    test('parses images, regions and the notice version', () {
      final set = SpatialMaskReviewSet.fromJson({
        'state': 'awaiting',
        'noticeVersion': 'mask-review-notice/1',
        'counts': {'images': 2, 'regions': 1, 'flagged': 1},
        'decision': null,
        'images': [
          _photo('photo_00000', [
            _region(0, 'flagged', [0.0, 0.0, 0.5, 0.5]),
          ]),
          {
            'name': 'video_00001',
            'kind': 'frame',
            'input': 'orbit.mp4',
            'seconds': 3.2,
            'width': 1920,
            'height': 1080,
            'regions': <Map<String, dynamic>>[],
            'thumbUrl':
                '/api/spatial/reconstructions/r/mask-review/images/thumb/video_00001',
          },
        ],
      });
      expect(set.awaitingDecision, isTrue);
      expect(set.noticeIsCurrent, isTrue);
      expect(set.images, hasLength(2));

      final photo = set.images.first;
      expect(photo.name, 'photo_00000');
      expect(photo.isVideoFrame, isFalse);
      expect(photo.hasRegions, isTrue);
      expect(photo.hasFlagged, isTrue);
      expect(photo.aspectRatio, closeTo(1600 / 1200, 1e-9));
      expect(photo.regions.single.flagged, isTrue);
      expect(photo.regions.single.box, [0.0, 0.0, 0.5, 0.5]);

      final frame = set.images[1];
      expect(frame.isVideoFrame, isTrue);
      expect(frame.seconds, closeTo(3.2, 1e-9));
      expect(frame.hasRegions, isFalse);
      expect(frame.hasFlagged, isFalse);
    });

    test('a masked region is not flagged', () {
      final set = SpatialMaskReviewSet.fromJson({
        'state': 'awaiting',
        'noticeVersion': 'mask-review-notice/1',
        'images': [
          _photo('photo_00000', [_region(0, 'masked')]),
        ],
      });
      expect(set.images.single.regions.single.flagged, isFalse);
      expect(set.images.single.hasFlagged, isFalse);
    });

    // The digest names the set every decision and picture belongs to. Anything
    // that is not a lowercase SHA-256 is no digest at all, so nothing is offered
    // to decide and no picture is fetched for it.
    test('the set digest is kept only when it is a lowercase SHA-256', () {
      Map<String, dynamic> setWith(Object? digest) => {
            'state': 'awaiting',
            'noticeVersion': 'mask-review-notice/1',
            'manifestSha256': digest,
            'images': <Map<String, dynamic>>[],
          };
      final good = SpatialMaskReviewSet.fromJson(setWith(_digest));
      expect(good.manifestSha256, _digest);
      expect(good.decidable, isTrue);
      for (final bad in <Object?>[
        null,
        '',
        'a' * 63,
        'a' * 65,
        'A' * 64,
        'g' * 64,
        42,
      ]) {
        final set = SpatialMaskReviewSet.fromJson(setWith(bad));
        expect(set.manifestSha256, isNull, reason: '$bad');
        expect(set.decidable, isFalse, reason: '$bad');
      }
    });

    test('a set is decidable only while it awaits under the current notice',
        () {
      final awaiting = {
        'state': 'awaiting',
        'noticeVersion': 'mask-review-notice/1',
        'manifestSha256': _digest,
        'images': <Map<String, dynamic>>[],
      };
      expect(SpatialMaskReviewSet.fromJson(awaiting).decidable, isTrue);
      expect(
          SpatialMaskReviewSet.fromJson({...awaiting, 'state': 'decided'})
              .decidable,
          isFalse);
      expect(
          SpatialMaskReviewSet.fromJson({...awaiting, 'noticeVersion': 'x/9'})
              .decidable,
          isFalse);
    });

    // An awaiting set with no usable digest is unreadable: not decidable, and not
    // the closed review that an ended attempt gives.
    test(
        'an awaiting set that names no usable digest is unreadable, not closed',
        () {
      final awaiting = {
        'state': 'awaiting',
        'noticeVersion': 'mask-review-notice/1',
        'manifestSha256': null,
        'images': <Map<String, dynamic>>[],
      };
      final set = SpatialMaskReviewSet.fromJson(awaiting);
      expect(set.unreadable, isTrue);
      expect(set.decidable, isFalse);
      expect(
          SpatialMaskReviewSet.fromJson({...awaiting, 'state': 'closed'})
              .unreadable,
          isFalse);
      expect(
          SpatialMaskReviewSet.fromJson(
              {...awaiting, 'manifestSha256': _digest}).unreadable,
          isFalse);
    });

    // The picture addresses are kept as the read gives them: the set rides in
    // their query, and the app fetches exactly these addresses.
    test('the picture addresses the read gives are kept as they are', () {
      final set = SpatialMaskReviewSet.fromJson({
        'state': 'awaiting',
        'noticeVersion': 'mask-review-notice/1',
        'manifestSha256': _digest,
        'images': [
          {
            'name': 'photo_00000',
            'kind': 'photo',
            'input': 'IMG_1.jpg',
            'width': 4,
            'height': 3,
            'regions': [_region(0, 'masked')],
            'thumbUrl':
                '/api/spatial/reconstructions/a/mask-review/images/thumb/photo_00000?set=$_digest',
            'originalUrl':
                '/api/spatial/reconstructions/a/mask-review/images/original/photo_00000?set=$_digest',
          },
          {
            'name': 'photo_00001',
            'kind': 'photo',
            'input': 'IMG_2.jpg',
            'width': 4,
            'height': 3,
            'regions': <Map<String, dynamic>>[],
            'thumbUrl':
                '/api/spatial/reconstructions/a/mask-review/images/thumb/photo_00001?set=$_digest',
          },
        ],
      });
      expect(
          set.images[0].thumbUrl, endsWith('thumb/photo_00000?set=$_digest'));
      expect(set.images[0].originalUrl,
          endsWith('original/photo_00000?set=$_digest'));
      expect(
          set.images[1].thumbUrl, endsWith('thumb/photo_00001?set=$_digest'));
      expect(set.images[1].originalUrl, isNull,
          reason: 'an original exists only for an image with areas');
    });

    test('an empty or closed view lists nothing and marks no current notice',
        () {
      final set = SpatialMaskReviewSet.fromJson({
        'state': 'closed',
        'noticeVersion': 'mask-review-notice/2',
        'images': <Map<String, dynamic>>[],
      });
      expect(set.awaitingDecision, isFalse);
      expect(set.noticeIsCurrent, isFalse);
      expect(set.images, isEmpty);
      expect(set.counts, isNull);
      expect(set.decision, isNull);
    });
  });

  group('decisions', () {
    SpatialMaskReviewImage photo(String name, List<SpatialMaskRegion> regions) {
      return SpatialMaskReviewImage.fromJson({
        'name': name,
        'kind': 'photo',
        'input': '$name.jpg',
        'width': 100,
        'height': 100,
        'regions': [
          for (final region in regions)
            {
              'index': region.index,
              'kind': region.flagged ? 'flagged' : 'masked',
              'box': region.box,
            },
        ],
      });
    }

    SpatialMaskRegion region(int index, {bool flagged = false}) =>
        SpatialMaskRegion.fromJson({
          'index': index,
          'kind': flagged ? 'flagged' : 'masked',
          'box': [0.0, 0.0, 0.5, 0.5],
        });

    test('a masked area starts blurred and a flagged area starts undecided',
        () {
      final image = photo('photo_00000', [region(0), region(1, flagged: true)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest);
      expect(decisions.choiceFor(image, image.regions[0])!.action,
          SpatialMaskAction.blur);
      expect(decisions.choiceFor(image, image.regions[1]), isNull);
    });

    test(
        'nothing sends until the notice is ticked and flagged areas are decided',
        () {
      final image = photo('photo_00000', [region(0, flagged: true)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest);
      expect(decisions.canSend, isFalse);
      decisions.noticeAccepted = true;
      expect(decisions.canSend, isFalse, reason: 'flagged area undecided');
      decisions.choose(image, image.regions[0], SpatialMaskAction.notAFace);
      expect(decisions.canSend, isTrue);
    });

    test('a permission choice needs its attestation before it counts', () {
      final image = photo('photo_00000', [region(0, flagged: true)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest)
        ..noticeAccepted = true;
      decisions.choose(image, image.regions[0], SpatialMaskAction.permission);
      expect(decisions.canSend, isFalse);
      decisions.choose(image, image.regions[0], SpatialMaskAction.permission,
          attested: true);
      expect(decisions.canSend, isTrue);
    });

    test('a choice other than permission drops an earlier attestation and note',
        () {
      final image = photo('photo_00000', [region(0)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest);
      decisions.choose(image, image.regions[0], SpatialMaskAction.permission,
          attested: true, note: 'the artist herself');
      decisions.choose(image, image.regions[0], SpatialMaskAction.notAFace);
      final choice = decisions.choiceFor(image, image.regions[0])!;
      expect(choice.attested, isFalse);
      expect(choice.note, isEmpty);
    });

    test('leaving every image out is refused, and one kept image is enough',
        () {
      final first = photo('photo_00000', const []);
      final second = photo('photo_00001', const []);
      final decisions =
          SpatialMaskDecisions([first, second], manifestSha256: _digest)
            ..noticeAccepted = true
            ..setLeftOut('photo_00000', true)
            ..setLeftOut('photo_00001', true);
      expect(decisions.canSend, isFalse);
      // Nothing is left to decide, so the screen says a photo must stay in.
      expect(decisions.keepsAnyImage, isFalse);
      decisions.setLeftOut('photo_00001', false);
      expect(decisions.keepsAnyImage, isTrue);
      expect(decisions.canSend, isTrue);
    });

    test('a left-out image needs no decision for its flagged areas', () {
      final image = photo('photo_00000', [region(0, flagged: true)]);
      final other = photo('photo_00001', const []);
      final decisions =
          SpatialMaskDecisions([image, other], manifestSha256: _digest)
            ..noticeAccepted = true
            ..setLeftOut('photo_00000', true);
      expect(decisions.canSend, isTrue);
    });

    test(
        'the request body names every image and every area, with the reduced form',
        () {
      final kept = photo('photo_00000', [
        region(0),
        region(1, flagged: true),
        region(2, flagged: true),
        region(3, flagged: true),
      ]);
      final left = photo('photo_00001', [region(0, flagged: true)]);
      final plain = photo('photo_00002', const []);
      final decisions =
          SpatialMaskDecisions([kept, left, plain], manifestSha256: _digest)
            ..noticeAccepted = true
            ..setLeftOut('photo_00001', true);
      decisions.choose(kept, kept.regions[1], SpatialMaskAction.notAFace);
      decisions.choose(kept, kept.regions[2], SpatialMaskAction.permission,
          attested: true, note: '  the artist herself\u0000  ');
      decisions.choose(kept, kept.regions[3], SpatialMaskAction.permission,
          attested: true);

      expect(decisions.requestBody(), {
        'manifestSha256': _digest,
        'noticeVersion': 'mask-review-notice/1',
        'noticeAccepted': true,
        'images': {
          'photo_00000': {
            'exclude': false,
            'regions': {
              '0': {'action': 'mask'},
              '1': {'action': 'show', 'reason': 'not_a_face'},
              '2': {
                'action': 'show',
                'reason': 'consent',
                'consentAttested': true,
                'note': 'the artist herself',
              },
              '3': {
                'action': 'show',
                'reason': 'consent',
                'consentAttested': true,
              },
            },
          },
          'photo_00001': {'exclude': true},
          'photo_00002': {'exclude': false, 'regions': <String, dynamic>{}},
        },
      });
    });

    test('the request body names the set the choices were made on', () {
      final image = photo('photo_00000', [region(0)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest)
        ..noticeAccepted = true;
      expect(decisions.requestBody()['manifestSha256'], _digest);
    });

    test('an incomplete set cannot build a body', () {
      final image = photo('photo_00000', [region(0, flagged: true)]);
      final decisions = SpatialMaskDecisions([image], manifestSha256: _digest);
      expect(decisions.requestBody, throwsStateError);
    });

    test(
        'the note is trimmed, stripped of control characters and capped at 200',
        () {
      expect(cleanSpatialMaskNote('  hi\n there\t '), 'hi there');
      final long = 'a' * 250;
      expect(cleanSpatialMaskNote(long), 'a' * 200);
      // Code points, not UTF-16 units: an emoji counts once.
      final emoji = '😀' * 201;
      expect(cleanSpatialMaskNote(emoji).runes.length, 200);
      expect(cleanSpatialMaskNote('   '), isEmpty);
    });

    test('summary counts match what the backend will count', () {
      final kept = photo('photo_00000', [
        region(0),
        region(1, flagged: true),
        region(2, flagged: true),
      ]);
      final left = photo('photo_00001', [region(0, flagged: true)]);
      final decisions =
          SpatialMaskDecisions([kept, left], manifestSha256: _digest)
            ..noticeAccepted = true
            ..setLeftOut('photo_00001', true);
      decisions.choose(kept, kept.regions[1], SpatialMaskAction.notAFace);
      decisions.choose(kept, kept.regions[2], SpatialMaskAction.permission,
          attested: true);
      final summary = decisions.summary();
      expect(summary.leftOut, 1);
      expect(summary.blurred, 1);
      expect(summary.notAFace, 1);
      expect(summary.permission, 1);
    });
  });
}
