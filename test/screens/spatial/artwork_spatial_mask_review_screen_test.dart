import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/spatial_mask_review.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_mask_review_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';

/// A 4 by 3 JPEG, so the image decoder has real bytes to show.
final Uint8List _jpeg = base64Decode(
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAADAAQDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwChRRRXxp+hn//Z');

const _base = '/api/spatial/reconstructions/attempt-1/mask-review';
// The decisions have their own route (contract 3.3). The bare review route takes
// only the read, so a decision posted there is not a decision.
const _decisions = '$_base/decisions';
const _notice = 'mask-review-notice/1';

/// Two sets of the same review: the one the Node posted first, and the one it
/// posted after it replaced the first. Each is a SHA-256 as the backend writes
/// it, 64 lowercase hex digits.
const String _digestA =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const String _digestB =
    'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

/// What the artist reads when the Node replaced the set under the decisions:
/// the choices are cleared and the review is read again (contract 34).
const _choicesCleared =
    'Photos were prepared again, so your decisions were cleared. Check the covered areas again.';

/// The account the review opens for. The screen is passed it, as the source
/// screen passes its own account.
const _owner = 'mask-review-owner';

Map<String, dynamic> _region(int index, String kind) => {
      'index': index,
      'kind': kind,
      'box': [0.1, 0.2, 0.5, 0.6]
    };

/// The covered picture and its original as the backend serves them. They differ
/// in pixel size on purpose: the original is at most 320 pixels on its long side.
final Uint8List _coveredPicture =
    Uint8List.fromList(img.encodeJpg(img.Image(width: 1024, height: 768)));
final Uint8List _originalPicture =
    Uint8List.fromList(img.encodeJpg(img.Image(width: 320, height: 240)));

const _softLine = 'The original is shown at low resolution on purpose.';

/// Screen rectangles of one detail view: the frame, the picture fitted into it,
/// and the outline of area 1.
typedef _Layout = ({Rect frame, Rect picture, Rect outline});

Map<String, dynamic> _image(
        String name, String input, List<Map<String, dynamic>> regions,
        {int width = 4, int height = 3}) =>
    {
      'name': name,
      'kind': 'photo',
      'input': input,
      'width': width,
      'height': height,
      'regions': regions,
      'thumbUrl': '$_base/images/thumb/$name',
      if (regions.isNotEmpty) 'originalUrl': '$_base/images/original/$name',
    };

/// The pictures as the artist's read gives them: each address names the set it
/// belongs to in its `set` query parameter (contract 34).
List<Map<String, dynamic>> _pictures(
        List<Map<String, dynamic>> images, String? digest) =>
    [
      for (final image in images)
        {
          ...image,
          if (digest != null) 'thumbUrl': '${image['thumbUrl']}?set=$digest',
          if (digest != null && image['originalUrl'] != null)
            'originalUrl': '${image['originalUrl']}?set=$digest',
        },
    ];

// Three images: one with a masked area, one with none, one with a flagged area
// the artist must decide. The grid shows the flagged one first.
List<Map<String, dynamic>> get _images => [
      _image('photo_00000', 'IMG_1.jpg', [_region(0, 'masked')]),
      _image('photo_00001', 'IMG_2.jpg', const []),
      _image('photo_00002', 'IMG_3.jpg', [_region(0, 'flagged')]),
    ];

Map<String, dynamic> _set({
  String state = 'awaiting',
  String notice = _notice,
  List<Map<String, dynamic>>? images,
  // Null is the backend giving no usable digest for the set.
  String? manifestSha256 = _digestA,
}) =>
    {
      'state': state,
      'noticeVersion': notice,
      'manifestSha256': manifestSha256,
      'counts': {'images': 3, 'regions': 2, 'flagged': 1},
      'decision': null,
      'images': _pictures(images ?? _images, manifestSha256),
    };

http.Response _ok(Object data) => http.Response(
      jsonEncode({'success': true, 'data': data}),
      200,
      headers: {'content-type': 'application/json'},
    );

http.Response _jpegResponse([Uint8List? bytes]) => http.Response.bytes(
      bytes ?? _jpeg,
      200,
      headers: {
        'content-type': 'image/jpeg',
        'cache-control': 'private, no-store',
      },
    );

void main() {
  final api = BackendApiService();

  // Requests complete on real async work, as in the other spatial tests.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  late List<http.Request> requests;
  late Map<String, dynamic>? posted;
  late int postStatus;
  // The body of a refused send. The app reads the refusal's code from it.
  var postRefusalBody = '{}';
  // Set once a send is refused; the review is then read again with [reviewAfterRefusal].
  var refused = false;
  Map<String, dynamic>? reviewAfterRefusal;
  // The status of that reread. Anything but 200 is a reread that fails.
  var reviewStatusAfterRefusal = 200;
  // How many reads of the review the fake server has answered, and the set a
  // read after the first answers, once a test sets one: the Node has replaced
  // the set by then.
  var reviewReads = 0;
  Map<String, dynamic>? laterSet;
  // The digest of the latest review read the fake answered. The pictures are
  // served only for the set the Node holds, which is that digest unless a test
  // replaces the set on its own (the Node re-posts while the artist looks).
  String? lastReadDigest;
  String? imageSetNow;
  // A refusal every picture read gets, when a test sets one: the status and the
  // code the backend sends when the review changed under the screen (ruling 40).
  int? pictureRefusalStatus;
  String? pictureRefusalCode;
  // How many picture reads the refusal still takes (null is every read while the
  // code is set), and the one picture it is limited to (null is every picture).
  int? pictureRefusalsLeft;
  String? pictureRefusedName;

  // Mounts the screen the way the source screen does: pushed from a parent route,
  // so a successful send can pop back to it.
  // [setGate] and [imageGate] hold the review and image responses until a test
  // releases them, so a session can end while a request is in flight.
  // [postGate] holds the decision answer, so an account can change while the
  // Node is still taking the decisions.
  Future<void> mount(
    WidgetTester tester, {
    Map<String, dynamic>? set,
    int setStatus = 200,
    String locale = 'en',
    Future<void>? setGate,
    Future<void>? imageGate,
    Future<void>? postGate,
    // The bytes of each image by its kind ('thumb' or 'original'); the 4 by 3
    // JPEG when a test does not pick them.
    Uint8List? Function(String kind)? imageBytes,
    Future<void> Function()? beforeReview,
    // Holds each review read by its number (the first is 1) until the gate
    // completes, so a test can end an account's session while that read is out.
    Future<void>? Function(int read)? readGate,
  }) async {
    // A tall surface keeps an image and its decisions on screen together, so
    // the finders see them without scrolling.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1400);
    addTearDown(tester.view.resetPhysicalSize);
    http.Response answerSet(Map<String, dynamic> value) {
      lastReadDigest = value['manifestSha256'] as String?;
      return _ok(value);
    }

    api.setHttpClient(MockClient((request) async {
      requests.add(request);
      if (request.method == 'GET' && request.url.path == _base) {
        reviewReads += 1;
        final read = reviewReads;
        if (setGate != null) await setGate;
        final gate = readGate?.call(read);
        if (gate != null) await gate;
        // Runs while the screen's own review request is in flight, so a test
        // can change the session under the screen after it has opened.
        if (beforeReview != null) await beforeReview();
        if (setStatus != 200) return http.Response('{}', setStatus);
        if (refused && reviewStatusAfterRefusal != 200) {
          return http.Response('{}', reviewStatusAfterRefusal);
        }
        if (refused && reviewAfterRefusal != null) {
          return answerSet(reviewAfterRefusal!);
        }
        if (laterSet != null && read > 1) return answerSet(laterSet!);
        return answerSet(set ?? _set());
      }
      if (request.method == 'GET' &&
          request.url.path.startsWith('$_base/images/')) {
        if (imageGate != null) await imageGate;
        final refusalCode = pictureRefusalCode;
        final refusalsLeft = pictureRefusalsLeft;
        final pictureName = request.url.pathSegments.last;
        if (refusalCode != null &&
            (pictureRefusedName == null || pictureRefusedName == pictureName) &&
            (refusalsLeft == null || refusalsLeft > 0)) {
          if (refusalsLeft != null) pictureRefusalsLeft = refusalsLeft - 1;
          return http.Response(
            jsonEncode({'success': false, 'code': refusalCode}),
            pictureRefusalStatus ?? 409,
            headers: {'content-type': 'application/json'},
          );
        }
        // A picture of a set the Node has replaced is refused with the code the
        // backend sends, and no bytes.
        final current = imageSetNow ?? lastReadDigest;
        if (request.url.queryParameters['set'] != current) {
          return http.Response(
            jsonEncode({
              'success': false,
              'code': 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED',
            }),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        final segments = request.url.pathSegments;
        final kind = segments[segments.length - 2];
        return _jpegResponse(imageBytes?.call(kind));
      }
      if (request.method == 'POST' && request.url.path == _decisions) {
        posted = jsonDecode(request.body) as Map<String, dynamic>;
        if (postGate != null) await postGate;
        if (postStatus != 200) {
          refused = true;
          return http.Response(postRefusalBody, postStatus);
        }
        return _ok({
          'state': 'decided',
          'noticeVersion': _notice,
          'counts': <String, dynamic>{},
        });
      }
      return http.Response('{}', 404);
    }));
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => const ArtworkSpatialMaskReviewScreen(
                        reconstructionId: 'attempt-1', accountKey: _owner),
                  ),
                ),
                child: const Text('open review'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open review'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  // A route transition finishes only once fake time advances; until then its
  // widgets are off stage and finders skip them.
  Future<void> finishRoute(WidgetTester tester) async {
    await settle(tester);
    await tester.pumpAndSettle();
  }

  Future<void> openImage(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(ValueKey('mask-tile-$name')));
    await tester.pump();
    await finishRoute(tester);
  }

  // The detail picture of [name] in one of its two views.
  Finder detailPicture(String name, {required bool original}) =>
      find.byKey(ValueKey('detail-$name-$original'));

  FilterQuality filterOf(WidgetTester tester, String name,
          {required bool original}) =>
      tester
          .widget<Image>(find.descendant(
              of: detailPicture(name, original: original),
              matching: find.byType(Image)))
          .filterQuality;

  // Where the frame, the picture in it and the outline of area 1 are on screen.
  _Layout layoutOf(WidgetTester tester, String name, {required bool original}) {
    final picture = detailPicture(name, original: original);
    final frame =
        find.ancestor(of: picture, matching: find.byType(AspectRatio)).first;
    final outline = find.descendant(
        of: frame,
        matching: find.byWidgetPredicate((widget) =>
            widget is Semantics &&
            (widget.properties.label ?? '').startsWith('Area 1:')));
    return (
      frame: tester.getRect(frame),
      picture: tester
          .getRect(find.descendant(of: picture, matching: find.byType(Image))),
      outline: tester.getRect(outline),
    );
  }

  Future<void> tickNotice(WidgetTester tester) async {
    await tester
        .tap(find.text('I have read the notice, and my decisions follow it.'));
    await tester.pump();
  }

  FilledButton sendButton(WidgetTester tester) => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Send decisions').first);

  Future<void> confirmSend(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await settle(tester);
    // The dialog and the screen's own pop run their exit transitions in fake time.
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A fresh credential store per test, so one test's pending storage read
    // cannot hold up the next test's requests.
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'mask-review-owner'));
    requests = [];
    posted = null;
    postStatus = 200;
    postRefusalBody = '{}';
    refused = false;
    reviewAfterRefusal = null;
    reviewStatusAfterRefusal = 200;
    reviewReads = 0;
    laterSet = null;
    lastReadDigest = null;
    imageSetNow = null;
    pictureRefusalStatus = null;
    pictureRefusalCode = null;
    pictureRefusalsLeft = null;
    pictureRefusedName = null;
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  testWidgets('shows the owner notice at the top in English', (tester) async {
    await mount(tester);
    expect(
        find.text(
            'A face stays covered unless the person shown gives permission to uncover it.'),
        findsOneWidget);
    expect(find.text('Original'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'lists images with a flagged area first, then masked, then the rest',
      (tester) async {
    await mount(tester);
    final flagged =
        tester.getTopLeft(find.byKey(const ValueKey('mask-tile-photo_00002')));
    final masked =
        tester.getTopLeft(find.byKey(const ValueKey('mask-tile-photo_00000')));
    final plain =
        tester.getTopLeft(find.byKey(const ValueKey('mask-tile-photo_00001')));
    expect(flagged.dy, lessThanOrEqualTo(masked.dy));
    expect(flagged.dx < masked.dx || flagged.dy < masked.dy, isTrue);
    expect(masked.dx < plain.dx || masked.dy < plain.dy, isTrue);
    expect(find.text('Needs a decision'), findsOneWidget);
    expect(find.text('1 covered area'), findsOneWidget);
    expect(find.text('No covered areas'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'the send button stays disabled until the notice is ticked and the flagged area is decided',
      (tester) async {
    await mount(tester);
    expect(sendButton(tester).onPressed, isNull);

    await tickNotice(tester);
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the flagged area has no decision yet');
    expect(
        find.text(
            'To send, decide every area that needs a decision and tick the notice.'),
        findsOneWidget);

    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'a permission choice is not complete until its attestation is ticked',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('This person gave permission'));
    await tester.pump();
    expect(
        find.text(
            'I confirm that the person whose face it is gave permission.'),
        findsOneWidget);
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the permission is not attested yet');

    await openImage(tester, 'photo_00002');
    await tester.tap(find
        .text('I confirm that the person whose face it is gave permission.'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sends the exact request body and pops back on success',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('This person gave permission'));
    await tester.pump();
    await tester.tap(find
        .text('I confirm that the person whose face it is gave permission.'));
    await tester.pump();
    await tester.enterText(find.byType(TextFormField), '  the artist herself ');
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await confirmSend(tester);

    expect(posted, {
      'manifestSha256': _digestA,
      'noticeVersion': 'mask-review-notice/1',
      'noticeAccepted': true,
      'images': {
        'photo_00000': {
          'exclude': false,
          'regions': {
            '0': {'action': 'mask'},
          },
        },
        'photo_00001': {'exclude': false, 'regions': <String, dynamic>{}},
        'photo_00002': {
          'exclude': false,
          'regions': {
            '0': {
              'action': 'show',
              'reason': 'consent',
              'consentAttested': true,
              'note': 'the artist herself',
            },
          },
        },
      },
    });
    expect(find.byType(ArtworkSpatialMaskReviewScreen), findsNothing);
  });

  testWidgets('a not-a-face choice sends the show reason with no attestation',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);
    final regions = (posted!['images'] as Map)['photo_00002']['regions'] as Map;
    expect(regions['0'], {'action': 'show', 'reason': 'not_a_face'});
  });

  testWidgets('leaving a photo out needs no decision for its flagged area',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Leave this photo out'));
    await tester.pump();
    // The area's choices are disabled while the photo is left out.
    final radio = tester.widget<RadioListTile<SpatialMaskAction>>(find
        .widgetWithText(RadioListTile<SpatialMaskAction>, 'Cover this area'));
    expect(radio.enabled, isFalse);
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNotNull);
    await confirmSend(tester);
    expect((posted!['images'] as Map)['photo_00002'], {'exclude': true});
  });

  testWidgets('a clean photo can be left out, and the request says so',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    // photo_00001 has no areas at all; the choice is still offered for it.
    await openImage(tester, 'photo_00001');
    await tester.tap(find.text('Leave this photo out'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);
    expect((posted!['images'] as Map)['photo_00001'], {'exclude': true});
  });

  // With every photo left out nothing is left to decide, so the send bar must
  // not ask for decisions. It says that a photo has to stay in, and the line
  // goes once one stays.
  testWidgets(
      'leaving every photo out says one must stay in, not that areas need a decision',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    for (final name in ['photo_00000', 'photo_00001', 'photo_00002']) {
      await openImage(tester, name);
      await tester.tap(find.text('Leave this photo out'));
      await tester.pump();
      await tester.pageBack();
      await finishRoute(tester);
    }
    expect(
        find.text(
            'Keep at least one photo or video frame in, so the decisions can be sent.'),
        findsOneWidget);
    expect(
        find.text(
            'To send, decide every area that needs a decision and tick the notice.'),
        findsNothing);
    expect(sendButton(tester).onPressed, isNull);

    await openImage(tester, 'photo_00001');
    await tester.tap(find.text('Leave this photo out'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(
        find.text(
            'Keep at least one photo or video frame in, so the decisions can be sent.'),
        findsNothing);
    expect(sendButton(tester).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A flagged area of a left-out photo needs no decision, so it must not ask for
  // one: its status, its outline and its instruction say it is left out.
  testWidgets(
      'a flagged area of a left-out photo is left out, and does not ask for a decision',
      (tester) async {
    await mount(tester);
    await openImage(tester, 'photo_00002');
    expect(find.text('Choose what happens to this area.'), findsOneWidget);
    expect(find.text('Area 1: Needs a decision'), findsOneWidget);

    await tester.tap(find.text('Leave this photo out'));
    await tester.pump();
    expect(find.text('Choose what happens to this area.'), findsNothing);
    expect(find.textContaining('Needs a decision'), findsNothing);
    expect(find.text('Area 1: Left out'), findsOneWidget);
    await tester.pageBack();
    await finishRoute(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the original view exists only for images that have areas',
      (tester) async {
    await mount(tester);
    await openImage(tester, 'photo_00001');
    expect(find.text('Original'), findsNothing);
    expect(find.text('No covered areas in this image.'), findsOneWidget);
    await tester.pageBack();
    await finishRoute(tester);

    await openImage(tester, 'photo_00000');
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('Covered'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A 1024 by 768 picture with one masked area; its original is 320 by 240.
  Future<void> mountLargeImage(WidgetTester tester) => mount(
        tester,
        set: _set(images: [
          _image('photo_00000', 'IMG_1.jpg', [_region(0, 'masked')],
              width: 1024, height: 768),
        ]),
        imageBytes: (kind) =>
            kind == 'original' ? _originalPicture : _coveredPicture,
      );

  testWidgets(
      'the original is scaled with medium filtering or better, and only its view says it is soft',
      (tester) async {
    await mountLargeImage(tester);
    await openImage(tester, 'photo_00000');
    expect(find.text(_softLine), findsNothing);
    expect(filterOf(tester, 'photo_00000', original: false).index,
        greaterThanOrEqualTo(FilterQuality.medium.index));

    await tester.tap(find.text('Original'));
    await tester.pump();
    await settle(tester);
    expect(find.text(_softLine), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    expect(
      find.text(
          'A face stays covered unless the person shown gives permission to uncover it.'),
      findsNothing,
    );
    expect(filterOf(tester, 'photo_00000', original: true).index,
        greaterThanOrEqualTo(FilterQuality.medium.index));

    await tester.tap(find.text('Covered'));
    await tester.pump();
    await settle(tester);
    expect(find.text(_softLine), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'the outlines sit on the same part of the picture in both views, though the pictures differ in pixel size',
      (tester) async {
    // The two pictures really do differ in pixel size, so the test proves
    // something: the frame is the manifest's, not the picture's.
    expect(img.decodeJpg(_coveredPicture)!.width, 1024);
    expect(img.decodeJpg(_originalPicture)!.width, 320);

    await mountLargeImage(tester);
    await openImage(tester, 'photo_00000');
    final covered = layoutOf(tester, 'photo_00000', original: false);

    await tester.tap(find.text('Original'));
    await tester.pump();
    await settle(tester);
    final original = layoutOf(tester, 'photo_00000', original: true);

    for (final layout in [covered, original]) {
      // The picture fills the frame, and the outline is the region's fraction
      // of that frame: 0.1 to 0.5 across, 0.2 to 0.6 down.
      expect(layout.picture.left, closeTo(layout.frame.left, 0.5));
      expect(layout.picture.top, closeTo(layout.frame.top, 0.5));
      expect(layout.picture.width, closeTo(layout.frame.width, 0.5));
      expect(layout.picture.height, closeTo(layout.frame.height, 0.5));
      expect(layout.outline.left,
          closeTo(layout.frame.left + 0.1 * layout.frame.width, 0.5));
      expect(layout.outline.top,
          closeTo(layout.frame.top + 0.2 * layout.frame.height, 0.5));
      expect(layout.outline.width, closeTo(0.4 * layout.frame.width, 0.5));
      expect(layout.outline.height, closeTo(0.4 * layout.frame.height, 0.5));
    }
    // Both views use one frame, on the same place on screen.
    expect(original.frame.left, closeTo(covered.frame.left, 0.5));
    expect(original.frame.top, closeTo(covered.frame.top, 0.5));
    expect(original.frame.width, closeTo(covered.frame.width, 0.5));
    expect(original.frame.height, closeTo(covered.frame.height, 0.5));
    expect(original.outline.left, closeTo(covered.outline.left, 0.5));
    expect(original.outline.top, closeTo(covered.outline.top, 0.5));
    expect(original.outline.width, closeTo(covered.outline.width, 0.5));
    expect(original.outline.height, closeTo(covered.outline.height, 0.5));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'images load through the session with a bearer, naming their set, and no token in the address',
      (tester) async {
    await mount(tester);
    final images = requests
        .where((request) => request.url.path.startsWith('$_base/images/'))
        .toList();
    expect(images, isNotEmpty);
    for (final request in images) {
      expect(request.headers['Authorization'], startsWith('Bearer '));
      // The only query is the set the picture belongs to (contract 34).
      expect(request.url.queryParameters.keys, ['set']);
      expect(request.url.queryParameters['set'], _digestA);
      expect(request.url.toString(), isNot(contains('token')));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a review that is no longer awaiting offers no decisions',
      (tester) async {
    await mount(tester, set: _set(state: 'closed', images: const []));
    expect(find.text('This review is no longer open for decisions.'),
        findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A closed review can still carry the images it held before it closed. The
  // screen must show none of them, and offer no send.
  testWidgets('a closed review shows no pictures even when it still names them',
      (tester) async {
    await mount(tester, set: _set(state: 'closed'));
    expect(find.text('This review is no longer open for decisions.'),
        findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a notice version this app does not show blocks decisions',
      (tester) async {
    await mount(tester, set: _set(notice: 'mask-review-notice/2'));
    expect(
        find.text(
            'This review uses a notice that this version of the app does not show. Update the app to decide.'),
        findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed load says so and offers a retry', (tester) async {
    await mount(tester, setStatus: 500);
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A 409 means the review is no longer open for these decisions. Sending again
  // cannot help, so the review is read again and its closed state shows. It is
  // not a changed set, so the line about cleared choices does not show.
  testWidgets(
      'a send refused with 409 for another reason reads the review again and says it is closed',
      (tester) async {
    postStatus = 409;
    reviewAfterRefusal = _set(state: 'decided');
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);
    expect(find.text('This review is no longer open for decisions.'),
        findsOneWidget);
    expect(find.text(_choicesCleared), findsNothing,
        reason: 'no set changed, so no choice was cleared for that reason');
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsNothing);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Any other failure may be fixed by sending again, so the decisions stay. The
  // message names that action, so the send button must still be there to take
  // it: the screen has no reload control after a failed send.
  testWidgets(
      'a failed send that is not a refusal keeps the decisions and says it could not be sent',
      (tester) async {
    postStatus = 500;
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);
    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsOneWidget);
    expect(find.byType(ArtworkSpatialMaskReviewScreen), findsOneWidget);
    expect(sendButton(tester).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The refusal sends the artist to a reread. When that reread fails, the
  // decisions that were just refused must not stay on screen as sendable, and
  // the closed review's grid must not stay either.
  testWidgets(
      'a failed reread after a refused send leaves no decisions to send',
      (tester) async {
    postStatus = 409;
    reviewAfterRefusal = _set(state: 'decided');
    reviewStatusAfterRefusal = 500;
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);

    expect(posted, isNotNull, reason: 'the decisions were sent once');
    // Only the review route's POSTs count. A 5xx read also reports itself to
    // /api/diagnostics/error, a POST this test is not about.
    expect(
        requests.where((r) => r.method == 'POST' && r.url.path == _decisions),
        hasLength(1),
        reason: 'the refused decisions are not sent again');
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the grid of a review the Node has closed is not shown');
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A 422 decision-invalid is not a changed set: the backend checks the set
  // digest (409) before it validates any decision, so these decisions were made
  // on the set the Node holds, and that set is still the one on screen. Reading
  // it again would drop the artist's choices for nothing, and the same decisions
  // would be refused again. So the send is a failed send: the decisions stay,
  // the set is not read again, and no line about a changed set shows.
  testWidgets(
      'a send refused with 422 for decisions that do not fit keeps them, and the set is not read again',
      (tester) async {
    postStatus = 422;
    postRefusalBody = jsonEncode({
      'success': false,
      'code': 'SPATIAL_MASK_REVIEW_DECISION_INVALID',
      'field': 'images',
    });
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);

    expect(posted, isNotNull, reason: 'the decisions were sent once');
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        1,
        reason: 'the set is not read again: it did not change');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the set the artist decided on is still the one shown');
    expect(find.text(_choicesCleared), findsNothing,
        reason: 'no choice was dropped, so no line says so');
    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsOneWidget);
    expect(sendButton(tester).onPressed, isNotNull,
        reason: 'the decisions stay, so the send can be tried again');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The Node replaced the set while the artist was deciding: the send is refused
  // with the backend's code for that, and the artist is told why the choices
  // are gone.
  testWidgets(
      'a send refused because the set was replaced says the choices were cleared',
      (tester) async {
    postStatus = 409;
    postRefusalBody = jsonEncode({
      'success': false,
      'code': 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED',
    });
    reviewAfterRefusal = _set(manifestSha256: _digestB);
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);

    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the set is read again after the refusal');
    expect(find.text(_choicesCleared), findsOneWidget);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the set the Node holds now is the one shown');
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the choice made on the replaced set is not carried over');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The class of defect the review found: the Node replaces the set with one
  // that has the same image names and areas, so a decision made on the old set
  // still matches the new one by names and counts. The backend refuses it by
  // the digest, and the screen must not carry the choice to the new set.
  testWidgets(
      'a decision made on a set the Node replaced is refused, and the pictures after it name the new set',
      (tester) async {
    postStatus = 409;
    postRefusalBody = jsonEncode({
      'success': false,
      'code': 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED',
    });
    reviewAfterRefusal = _set(manifestSha256: _digestB);
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);

    expect(posted!['manifestSha256'], _digestA,
        reason: 'the choices were made on the first set and name it');
    final pictureDigests = [
      for (final request in requests)
        if (request.method == 'GET' &&
            request.url.path.startsWith('$_base/images/'))
          request.url.queryParameters['set'],
    ];
    expect(pictureDigests, isNotEmpty);
    expect(pictureDigests.first, _digestA);
    expect(pictureDigests.last, _digestB,
        reason: 'the pictures shown after the refusal are the new set\'s');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget);
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the choice made on the first set is not carried over');
    expect(find.text(_choicesCleared), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The Node replaced the set while the review was being read: the first read
  // names set A, but the pictures are refused for it (the set is B by then). The
  // picture refusal reads the review again, so the pictures shown are set B's,
  // and the artist is told why no choice carried over.
  testWidgets(
      'a picture refused for a replaced set reads the review again and shows the new set',
      (tester) async {
    laterSet = _set(manifestSha256: _digestB);
    await mount(tester, beforeReview: () async {
      imageSetNow = _digestB;
    });
    expect(find.byKey(const ValueKey('mask-tile-photo_00000')), findsOneWidget);
    expect(find.byType(Image), findsWidgets,
        reason: 'the pictures of the new set are shown');
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the set is read again after the refusal');
    final refused = requests.where((r) =>
        r.url.path.startsWith('$_base/images/') &&
        r.url.queryParameters['set'] == _digestA);
    expect(refused, isNotEmpty, reason: 'the first set\'s pictures were asked');
    expect(
        requests.where((r) =>
            r.url.path.startsWith('$_base/images/') &&
            r.url.queryParameters['set'] == _digestB),
        isNotEmpty,
        reason: 'the new set\'s pictures were asked for after the reread');
    expect(find.text(_choicesCleared), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The detail view of an image shows decisions of the set it was opened on. If
  // the Node replaces the set while it is open, the picture is refused, so the
  // detail view closes with the decisions it shows, and the review is read again.
  testWidgets(
      'a picture refused for a replaced set closes the open detail view and reads the review again',
      (tester) async {
    laterSet = _set(manifestSha256: _digestB);
    await mount(tester);
    await openImage(tester, 'photo_00000');
    expect(detailPicture('photo_00000', original: false), findsOneWidget);
    // The Node replaces the set while the artist has the image open.
    imageSetNow = _digestB;
    await tester.tap(find.text('Original'));
    await tester.pump();
    await finishRoute(tester);

    expect(detailPicture('photo_00000', original: true), findsNothing,
        reason: 'the detail view with the dropped decisions is closed');
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the set is read again after the refusal');
    expect(find.byKey(const ValueKey('mask-tile-photo_00000')), findsOneWidget);
    expect(find.text(_choicesCleared), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Ruling 40: a picture refused because the review changed under the screen reads
  // the review again, exactly as a refused send does, and shows what that read
  // says. A closed review shows its closed line, with no pictures and no send. No
  // line about cleared choices shows, since no set changed.
  final refusedForState = <({int status, String code, String why})>[
    (
      status: 409,
      code: 'SPATIAL_MASK_REVIEW_STATE_INVALID',
      why: 'the review is no longer open',
    ),
    (
      status: 409,
      code: 'SPATIAL_RECONSTRUCTION_CANCEL_REQUESTED',
      why: 'a cancel was asked',
    ),
    (
      status: 404,
      code: 'SPATIAL_MASK_REVIEW_IMAGE_NOT_FOUND',
      why: 'the picture is gone',
    ),
  ];
  for (final refusal in refusedForState) {
    testWidgets(
        'a picture refused because ${refusal.why} reads the review again and shows it closed',
        (tester) async {
      pictureRefusalStatus = refusal.status;
      pictureRefusalCode = refusal.code;
      laterSet = _set(state: 'closed');
      await mount(tester);
      expect(
          requests
              .where((r) => r.method == 'GET' && r.url.path == _base)
              .length,
          2,
          reason:
              'the review is read again once, however many pictures refused');
      expect(find.text('This review is no longer open for decisions.'),
          findsOneWidget);
      expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
      expect(tester.widgetList<Image>(find.byType(Image)), isEmpty);
      expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
      expect(find.text(_choicesCleared), findsNothing,
          reason: 'no set changed, so no choice was cleared for that reason');
      expect(find.text('The review could not be loaded. Try again.'),
          findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  // The read after a picture refusal answers with the same set. Its pictures are
  // refused again, and that is not read a third time (the Node gave that set the
  // refusal already): the screen offers a retry instead of looping. Retry reads
  // again, and the pictures come back once the Node serves them.
  testWidgets(
      'a picture refused again after the review read the same set is not read a third time',
      (tester) async {
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    laterSet = _set();
    await mount(tester);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the review is read once more, and no third time');
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(find.text(_choicesCleared), findsNothing);

    pictureRefusalCode = null;
    await tester.tap(find.text('Retry'));
    await tester.pump();
    await finishRoute(tester);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        3,
        reason: 'Retry reads the review again');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A picture refused for the review's state, then loaded on the same set, is a
  // new event when it is refused again: the review may have changed under the
  // screen since. The guard against repeats holds only until the picture loads.
  testWidgets(
      'a picture refused after its pictures loaded on the same set reads the review again',
      (tester) async {
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    pictureRefusalsLeft = 1;
    laterSet = _set();
    await mount(tester);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the first refusal reads the review once, on the same set');
    expect(
        find.text('The review could not be loaded. Try again.'), findsNothing);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the pictures of the same set loaded after the reread');

    // The Node now says the attempt was cancelled, and the artist opens a picture
    // that has loaded.
    pictureRefusalCode = 'SPATIAL_RECONSTRUCTION_CANCEL_REQUESTED';
    pictureRefusalsLeft = 1;
    laterSet = _set(state: 'closed');
    await openImage(tester, 'photo_00002');

    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        3,
        reason: 'the refusal of a loaded picture reads the review again');
    expect(find.text('This review is no longer open for decisions.'),
        findsOneWidget);
    expect(
        find.text('The review could not be loaded. Try again.'), findsNothing);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(find.text(_choicesCleared), findsNothing,
        reason: 'no set changed, so no choice was cleared for that reason');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A picture the Node keeps refusing on the same set is read once more and then
  // not again, however many other pictures load in the meantime. A guard that a
  // loaded picture of another name cleared would read the review in a loop.
  testWidgets(
      'a picture the Node keeps refusing on the same set is not read again while others load',
      (tester) async {
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    pictureRefusedName = 'photo_00002';
    laterSet = _set();
    await mount(tester);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the refused picture is read once more, and no third time');
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A refusal with another code is not the repeat of the one before it, even for
  // the same picture on the same set: the review changed in a different way.
  testWidgets(
      'a picture refused with another code than before reads the review again',
      (tester) async {
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    pictureRefusalsLeft = 1;
    laterSet = _set();
    await mount(
      tester,
      beforeReview: () async {
        // The second read's pictures are refused as cancelled, the third read
        // says the review is closed.
        if (reviewReads == 2) {
          pictureRefusalCode = 'SPATIAL_RECONSTRUCTION_CANCEL_REQUESTED';
          pictureRefusalsLeft = 1;
        }
        if (reviewReads == 3) laterSet = _set(state: 'closed');
      },
    );
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        3,
        reason: 'the cancelled refusal of the same picture is read again');
    expect(find.text('This review is no longer open for decisions.'),
        findsOneWidget);
    expect(
        find.text('The review could not be loaded. Try again.'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A read that replaces the decisions leaves the failed-send line behind only if
  // the line is kept: the line is about the decisions the send was made on.
  testWidgets(
      'a read that replaces the decisions clears the line that a send failed',
      (tester) async {
    postStatus = 500;
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);
    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsOneWidget);

    // The artist opens a picture the Node refuses once. The review is read again
    // on the same set, so the decisions made for the failed send are replaced.
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    pictureRefusalsLeft = 1;
    await openImage(tester, 'photo_00000');

    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the refused picture reads the review once more');
    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsNothing,
        reason: 'the failed send was made on decisions that are gone');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A picture loaded on the set is a new event for its own refusal, and only for
  // its own. The name of another picture may begin with its name, so the loaded
  // one must not clear the record of that other picture: the other is still a
  // repeat, and is not read a third time.
  testWidgets(
      'a loaded picture does not clear the repeat guard of a picture whose name begins with its name',
      (tester) async {
    pictureRefusalStatus = 409;
    pictureRefusalCode = 'SPATIAL_MASK_REVIEW_STATE_INVALID';
    pictureRefusedName = 'photo_00002|x';
    await mount(
      tester,
      set: _set(images: [
        _image('photo_00002', 'IMG_3.jpg', [_region(0, 'flagged')]),
        _image('photo_00002|x', 'IMG_4.jpg', [_region(0, 'flagged')]),
      ]),
    );
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        2,
        reason: 'the refused picture is read once more, and no third time');
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A set that awaits decisions but names no usable digest cannot be bound to
  // what the artist decides. It is unreadable (with a retry), not a closed review.
  testWidgets(
      'a review awaiting decisions that names no usable set digest is unreadable, not closed',
      (tester) async {
    await mount(tester, set: _set(manifestSha256: null));
    expect(find.text('The review could not be loaded. Try again.'),
        findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('This review is no longer open for decisions.'),
        findsNothing);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(
        requests.where((r) => r.url.path.startsWith('$_base/images/')), isEmpty,
        reason: 'no picture is asked for without a set to name');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A 422 for any other reason does not say the set changed, so the decisions
  // stay and the send can be tried again, as a failed send always could.
  testWidgets(
      'a send refused with 422 for another reason keeps the decisions and does not read the set again',
      (tester) async {
    postStatus = 422;
    postRefusalBody = jsonEncode({
      'success': false,
      'code': 'SPATIAL_MASK_REVIEW_SOMETHING_ELSE',
    });
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await confirmSend(tester);

    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsOneWidget);
    expect(
        requests.where((r) => r.method == 'GET' && r.url.path == _base).length,
        1,
        reason: 'the set is not read again for this refusal');
    expect(sendButton(tester).onPressed, isNotNull,
        reason: 'the decisions stay, so the send can be tried again');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the Slovenian notice and actions are translated',
      (tester) async {
    await mount(tester, locale: 'sl');
    expect(
        find.text(
            'Obraz ostane zakrit, dokler oseba na posnetku ne dovoli, da ga odkrijemo.'),
        findsOneWidget);
    expect(find.text('Pošlji odločitve'), findsOneWidget);
    expect(find.text('Preveri zakrita območja'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Waits, in real time, until the fake server has received a request that
  // matches [matches]. The session must end while that request is held.
  //
  // Each pass also pumps. Without the pump the send never reaches the fake
  // server: the two tests that wait this way failed when run alone. So the
  // outcome used to depend on what an earlier test had pumped. With the pump,
  // each test proves its claim on its own.
  Future<void> untilRequested(
      WidgetTester tester, bool Function(http.Request) matches) async {
    for (var i = 0; i < 500 && !requests.any(matches); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(requests.any(matches), isTrue, reason: 'the request was never made');
  }

  // Ends the signed-in session the way sign-out does: the epoch moves on
  // synchronously, so every response still in flight belongs to a past session.
  Future<void> endSession(WidgetTester tester) => tester
      .runAsync(() => api.clearAuth().timeout(const Duration(seconds: 5)));

  // Another account signs in the way the commit does: the token moves to that
  // account, then the identity is announced to its listeners.
  void switchAccount() {
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: 'someone-else', email: 'other@example.test'));
    AccountIdentity.notifyListenersChanged();
  }

  testWidgets('a review answered after the session ended is never shown',
      (tester) async {
    final gate = Completer<void>();
    await mount(tester, setGate: gate.future);
    await untilRequested(tester, (request) => request.url.path == _base);
    await endSession(tester);
    gate.complete();
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(
        requests
            .where((request) => request.url.path.startsWith('$_base/images/')),
        isEmpty,
        reason: 'no image is fetched for a review of a session that has ended');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an image answered after the session ended is never shown',
      (tester) async {
    final gate = Completer<void>();
    await mount(tester, imageGate: gate.future);
    await untilRequested(
        tester, (request) => request.url.path.startsWith('$_base/images/'));
    await endSession(tester);
    gate.complete();
    await settle(tester);
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty,
        reason: 'the bytes of a past session never reach an Image');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a send confirmed after the session ended is not posted',
      (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await endSession(tester);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(posted, isNull,
        reason: 'the decisions belong to the session that made them');
    expect(
        requests.where((request) =>
            request.method == 'POST' && request.url.path == _decisions),
        isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A same-account token refresh commits a new session epoch while the review
  // is open. The review belongs to the account, so it must keep working. The
  // refresh lands inside the review's own request, after the screen has taken
  // its session: that is the order the refresh has in the app.
  testWidgets('a token refresh for the same account keeps the review open',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await mount(tester, beforeReview: () async {
      await api.setAuthToken(AccountSessionFixture.jwt(
          accountId: 'mask-review-owner', email: 'owner@example.test'));
    });
    await settle(tester);

    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the review is still on screen after the refresh');
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await confirmSend(tester);
    expect(posted, isNotNull,
        reason: 'the decisions made after the refresh are sent');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Another account's session replaces the artist's while the review is open.
  // Only the token moves here: nothing announces the change, so the check on
  // send is what must refuse. The announced change is the tests further down.
  testWidgets('another account signing in ends the review', (tester) async {
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: 'someone-else', email: 'other@example.test'));
    await settle(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await settle(tester);
    expect(find.byType(AlertDialog), findsNothing,
        reason: 'no summary is offered for the previous account\'s review');
    expect(posted, isNull);
    expect(
        requests.where((request) =>
            request.method == 'POST' && request.url.path == _decisions),
        isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The announced switch removes what is on screen, not only the send. The
  // grid's images are the previous account's pictures, so they must be gone
  // and their bytes evicted from the image cache.
  testWidgets('an announced account switch removes every review image',
      (tester) async {
    await mount(tester);
    final cache = PaintingBinding.instance.imageCache;
    final providers = [
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        image.image,
    ];
    expect(providers, isNotEmpty);
    for (final provider in providers) {
      expect(cache.containsKey(provider), isTrue,
          reason: 'the precondition: the image is shown before the switch');
    }
    switchAccount();
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the grid is not shown to the account that signed in');
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty,
        reason: 'no picture of the previous account stays on screen');
    for (final provider in providers) {
      expect(cache.containsKey(provider), isFalse,
          reason: 'and its bytes are evicted with it');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The switch as a sign-in makes it: another account's credential is the commit
  // target, and its store is held. The owner's pictures must be gone before the
  // store returns. Announcing the change only once the store has returned would
  // leave them painted for the whole of the store.
  testWidgets(
      'another account whose sign-in is still storing removes the review pictures before the store returns',
      (tester) async {
    const other = 'someone-else';
    // The commit clears the previous credential when it stores, which needs the
    // secure-storage plugin; without a mock that clear fails and the sign-in is
    // refused before the switch can be observed.
    FlutterSecureStorage.setMockInitialValues({});
    // One token value for both the held save and the commit: the store holds
    // only the access token it is given.
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    await mount(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the precondition: the review is on screen');
    final providers = [
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        image.image,
    ];
    expect(providers, isNotEmpty);
    final cache = PaintingBinding.instance.imageCache;

    final commit = api.setAuthToken(otherToken);
    var committed = false;
    unawaited(commit.then((_) => committed = true, onError: (_) {}));
    // Polls rather than awaiting the store's completer: a future created in the
    // test zone does not resume inside runAsync, but each pass lets the commit
    // run, as untilRequested does for a request.
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);

    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');
    expect(api.authAccountKey, 'mask-review-owner',
        reason: 'the precondition: the new credential is not stored yet');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the previous account\'s grid is not shown during the store');
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsNothing);
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty,
        reason: 'no picture of the previous account stays on screen');
    for (final provider in providers) {
      expect(cache.containsKey(provider), isFalse,
          reason: 'and its bytes are evicted with it');
    }

    store.release.complete();
    await _untilTrue(tester, () => committed,
        reason: 'the switch completes once the credential is stored');
    expect(api.authAccountKey, other,
        reason: 'the other account is stored, and the switch is complete');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The switch is superseded: the owner signs in again while the other
  // account's store is still held. The announcement that began the switch has
  // blanked the review, and the superseded store never announces the change
  // back, so the review must come back when the owner's commit starts. Waiting
  // for the store to return would leave it blank, because the owner's commit
  // waits behind the held one.
  testWidgets(
      'the owner signing in again while another account is stored brings the review back',
      (tester) async {
    const other = 'someone-else';
    FlutterSecureStorage.setMockInitialValues({});
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    await mount(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the precondition: the review is on screen');

    var switched = false;
    unawaited(api
        .setAuthToken(otherToken)
        .then((_) => switched = true, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the switch removes the review while the other account stores');
    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');

    final ownerToken = AccountSessionFixture.jwt(
        accountId: 'mask-review-owner', email: 'owner@example.test');
    var restored = false;
    unawaited(api
        .setAuthToken(ownerToken)
        .then((_) => restored = true, onError: (_) {}));
    expect(api.pendingAuthAccountKey, 'mask-review-owner',
        reason: 'the precondition: the owner is the commit target again');
    expect(switched, isFalse, reason: 'the other account store is still held');
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the review is back before the held store returns');
    expect(api.isSessionOfAccount('mask-review-owner'), isTrue);

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held store has returned');
    expect(api.authAccountKey, 'mask-review-owner',
        reason: 'the owner is the live account after the superseded switch');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'and the review stays on screen');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The read is in flight when another account signs in, and it ends while
  // that account is signed in. Its result has no screen to go to, so the loading
  // flag is cleared and the failed state is shown; once the owner's session is
  // back, the screen offers Retry instead of a spinner or a closed review.
  testWidgets(
      'a review read that ends during another account\'s session is offered again',
      (tester) async {
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    final readGate = Completer<void>();
    await mount(tester, setGate: readGate.future);

    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the precondition: the switch blanks the review');

    readGate.complete();
    await settle(tester);

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: 'mask-review-owner', email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(
        find.text('The review could not be loaded. Try again.'), findsOneWidget,
        reason: 'the read that ended in the other session is offered again');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'and nothing from it is shown');

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The summary is open when another account signs in, and the owner signs in
  // again before the artist confirms it. The review is read again on the return,
  // so the decisions the summary was opened for are no longer the screen's own:
  // confirming it must not post them, even though the session is the owner's
  // by then. Before the send checked that the decisions were still the screen's,
  // the earlier decisions were posted.
  testWidgets(
      'a summary still open across an account switch does not post the earlier decisions',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final ownerToken = AccountSessionFixture.jwt(
        accountId: _owner, email: 'owner@example.test');
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'the precondition: the summary is open');

    final otherStore = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: otherStore);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => otherStore.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    otherStore.release.complete();
    await _untilTrue(tester,
        () => api.authAccountKey == other && !api.hasPendingAccountSwitch,
        reason: 'the other account is stored and live');
    await settle(tester);

    final ownerStore = HeldSessionCredentialStore(ownerToken);
    api.resetCredentialStoreForTesting(store: ownerStore);
    var ownerRestored = false;
    unawaited(api
        .setAuthToken(ownerToken)
        .then((_) => ownerRestored = true, onError: (_) {}));
    await _untilTrue(tester, () => ownerStore.entered.isCompleted,
        reason: "the owner's credential reaches the store");
    ownerStore.release.complete();
    await _untilTrue(tester, () => ownerRestored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    expect(reviewReads, greaterThanOrEqualTo(2),
        reason: 'the precondition: the review was read again on the return');
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'the precondition: the summary is still open on the return');

    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing,
        reason: 'confirming closes the summary');
    expect(posted, isNull,
        reason: 'the decisions of the earlier read are not posted');
    expect(
        requests.where((request) =>
            request.method == 'POST' && request.url.path == _decisions),
        isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The send is in flight when another account signs in, and the Node refuses
  // it while that account is signed in. The busy flag is the screen's own, so
  // it is cleared then; otherwise the decisions stay locked once the owner's
  // session is back, and the send can never be made again on this screen. The
  // decisions themselves do not survive the switch: the review is read again on
  // the return, so the artist makes them again, and that is what is checked.
  testWidgets(
      'a send refused during another account\'s session leaves the decisions sendable',
      (tester) async {
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    final gate = Completer<void>();
    postStatus = 422;
    await mount(tester, postGate: gate.future);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pump();
    await untilRequested(
        tester,
        (request) =>
            request.method == 'POST' && request.url.path == _decisions);

    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the precondition: the switch blanks the review');

    // The refusal is answered while the other account is signed in.
    gate.complete();
    await settle(tester);

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: 'mask-review-owner', email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the superseded switch shows the review again');
    // The decisions made before the switch belong to the set read then. The
    // review is read again on the return, so they are not kept: the artist
    // decides again, and the send is possible again.
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the decisions of the earlier read are not kept');
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNotNull,
        reason: 'the refused send ended, so the decisions can be sent again');

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The owner signs in again the way the commit announces it: the token moves
  // back, then the identity is announced to the listeners.
  void ownerBack() {
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: _owner, email: 'owner@example.test'));
    AccountIdentity.notifyListenersChanged();
  }

  // The send is in flight when another account signs in, and the owner is back
  // before the Node answers. The review is read again on the return, so the set
  // on screen is already the Node's new one when the refusal for the old set
  // arrives. The refusal must still end the send: the busy flag is the send's
  // own, and a refusal that finds another set on screen must not lock the send
  // bar for good. The line still says the choices were cleared, since the switch
  // dropped them.
  testWidgets(
      'a send refused for a set the Node replaced while the account was away leaves the decisions sendable',
      (tester) async {
    final gate = Completer<void>();
    postStatus = 409;
    postRefusalBody = jsonEncode({
      'success': false,
      'code': 'SPATIAL_MASK_REVIEW_SET_SUPERSEDED',
    });
    // The read on the return, and every read after the refusal, is the new set.
    laterSet = _set(manifestSha256: _digestB);
    reviewAfterRefusal = _set(manifestSha256: _digestB);
    await mount(tester, postGate: gate.future);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pump();
    await untilRequested(
        tester,
        (request) =>
            request.method == 'POST' && request.url.path == _decisions);

    switchAccount();
    await settle(tester);
    ownerBack();
    await settle(tester);
    expect(reviewReads, 2,
        reason: 'the precondition: the review was read again on the return');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the precondition: the new set is on screen');

    // The Node refuses the old set only now, with the owner signed in.
    gate.complete();
    await settle(tester);

    expect(find.text(_choicesCleared), findsOneWidget,
        reason: 'the switch dropped the choices made on the refused set');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the new set is still the one shown');
    // The send bar is not busy: a choice and the notice can be made again.
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(sendButton(tester).onPressed, isNotNull,
        reason: 'the refused send ended, so the decisions can be sent again');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A send that fails after the return read replaced the decisions it was made on
  // shows no failed line: the line is about the sent decisions, which are gone,
  // and it must not sit over the decisions the return read.
  testWidgets(
      'a send that fails after the decisions were replaced shows no failed line',
      (tester) async {
    final gate = Completer<void>();
    postStatus = 500;
    await mount(tester, postGate: gate.future);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pump();
    await untilRequested(
        tester,
        (request) =>
            request.method == 'POST' && request.url.path == _decisions);

    switchAccount();
    await settle(tester);
    ownerBack();
    await settle(tester);
    expect(reviewReads, 2,
        reason: 'the precondition: the review was read again on the return');
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the precondition: the review on screen is the new read');

    // The Node refuses the send only now, with the owner signed in.
    gate.complete();
    await settle(tester);

    expect(
        find.text('The decisions could not be sent. Try sending them again.'),
        findsNothing,
        reason: 'the failed send was made on decisions the return replaced');
    expect(find.widgetWithText(FilledButton, 'Send decisions'), findsOneWidget,
        reason: 'the send bar is shown for the decisions the return read');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The set the artist decided on is dropped while another account holds the
  // session, and the Node may have replaced it by the time the owner is back.
  // The review is read again, and the decision made on the earlier set is not
  // kept for the new one: it is not offered, and not sent.
  testWidgets(
      'a review read again after an account change does not keep the decisions made on the earlier set',
      (tester) async {
    laterSet = _set(manifestSha256: _digestB, images: [
      _image('photo_00000', 'IMG_1.jpg', [_region(0, 'masked')]),
      _image('photo_00002', 'IMG_3.jpg', [_region(0, 'flagged')]),
    ]);
    await mount(tester);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);
    expect(find.text('Needs a decision'), findsNothing,
        reason: 'the precondition: the flagged area is decided');
    expect(reviewReads, 1);

    switchAccount();
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason:
            'another account holds the session: nothing of the review shows');

    ownerBack();
    await settle(tester);
    expect(reviewReads, 2, reason: 'the review is read again for the owner');
    expect(find.text('Needs a decision'), findsOneWidget,
        reason:
            'the set read again is undecided, so the earlier decision is gone');
    expect(sendButton(tester).onPressed, isNull,
        reason: 'the decisions cannot be sent until they are made again');
    expect(posted, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The review opens while another account is the commit target, its save held,
  // so the owner's credential is still the live one. The screen must not read
  // for the other account, and no spinner may wait for a read that is not made.
  // When the owner signs in again, the review is read.
  testWidgets(
      'a review opened while another account is storing is read once the owner signs in again',
      (tester) async {
    const other = 'someone-else';
    FlutterSecureStorage.setMockInitialValues({});
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    await _untilTrue(tester, () => store.entered.isCompleted,
        reason: "the other account's credential reaches the store");
    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');
    expect(api.authAccountKey, _owner,
        reason: 'the precondition: the owner is still the live account');

    await mount(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(find.byType(InlineLoading), findsNothing,
        reason: 'no spinner waits for a read that is not made');
    expect(
        requests.where(
            (request) => request.method == 'GET' && request.url.path == _base),
        isEmpty,
        reason: 'no review is read while another account holds the session');

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the owner signed in again: the review is read');
    expect(reviewReads, 1);

    store.release.complete();
    await _untilTrue(tester, () => restored,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The route is built after another account has taken the session. It was
  // opened for the owner, so it stays bound to the owner: it reads nothing for
  // the other account, and reads once the owner is back. A review bound to the
  // live session at build time would have read as the other account instead.
  testWidgets(
      'a review built after another account took the session stays bound to the account that opened it',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.runAsync(() => api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: 'someone-else', email: 'other@example.test'))
        .timeout(const Duration(seconds: 5)));
    expect(api.authAccountKey, 'someone-else',
        reason: 'the precondition: the other account holds the session');

    await mount(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing);
    expect(
        requests.where(
            (request) => request.method == 'GET' && request.url.path == _base),
        isEmpty,
        reason: 'no review is read as the other account');

    await tester.runAsync(() => api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .timeout(const Duration(seconds: 5)));
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the owner is back: the review is read for the owner');
    expect(reviewReads, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The read is sent while the owner is signed in, and held. The session goes
  // to another account and back, and the screen reads again. The first read then
  // returns, with the set it read before the change. That set must not take the
  // place of the read that followed the change.
  testWidgets(
      'a read sent before an account change does not replace the read that followed it',
      (tester) async {
    final firstRead = Completer<void>();
    laterSet = _set(manifestSha256: _digestB, images: [
      _image('photo_00007', 'IMG_7.jpg', [_region(0, 'flagged')]),
    ]);
    await mount(tester,
        readGate: (read) => read == 1 ? firstRead.future : null);
    expect(reviewReads, 1);

    switchAccount();
    await settle(tester);
    ownerBack();
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00007')), findsOneWidget,
        reason: 'the read after the return shows the set it returned');

    firstRead.complete();
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'the earlier read does not put its set back on the screen');
    expect(find.byKey(const ValueKey('mask-tile-photo_00007')), findsOneWidget);
    expect(reviewReads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // A sign-out leaves the review with no session. The owner's next sign-in is a
  // session that starts from none, which the screen hears as a session start,
  // and the review is read again for it.
  testWidgets(
      'a review left by a sign-out is read again when the owner signs in again',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await mount(tester);
    expect(reviewReads, 1);

    await endSession(tester);
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsNothing,
        reason: 'signed out: nothing of the review shows');

    await tester.runAsync(() => api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: _owner, email: 'owner@example.test'))
        .timeout(const Duration(seconds: 10)));
    await settle(tester);
    expect(find.byKey(const ValueKey('mask-tile-photo_00002')), findsOneWidget,
        reason: 'the sign-in starts the session again: the review is read');
    expect(reviewReads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The image detail is a route above the review: the review's own rebuild
  // does not reach it, so the open image must leave on its own.
  testWidgets('an announced account switch closes an open image',
      (tester) async {
    await mount(tester);
    await openImage(tester, 'photo_00000');
    expect(find.text('IMG_1.jpg'), findsOneWidget,
        reason: 'the precondition: the image is open with its file name');
    expect(tester.widgetList<Image>(find.byType(Image)), isNotEmpty);
    switchAccount();
    await finishRoute(tester);
    expect(find.text('IMG_1.jpg'), findsNothing,
        reason: 'the previous account\'s file name leaves with the image');
    expect(tester.widgetList<Image>(find.byType(Image)), isEmpty,
        reason: 'the open picture is gone, not only the grid behind it');
    expect(find.byKey(const ValueKey('mask-tile-photo_00000')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The Node took the decisions, so the screen leaves even though the account
  // changed while the answer was on its way. The screen behind it refreshes
  // only for its own account; leaving here is what is always right.
  testWidgets('a decision the Node accepted leaves the review after a switch',
      (tester) async {
    final gate = Completer<void>();
    await mount(tester, postGate: gate.future);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pump();
    await untilRequested(
        tester,
        (request) =>
            request.method == 'POST' && request.url.path == _decisions);
    switchAccount();
    gate.complete();
    await settle(tester);
    await tester.pumpAndSettle();
    expect(posted, isNotNull, reason: 'the decisions were sent');
    expect(find.byType(ArtworkSpatialMaskReviewScreen), findsNothing,
        reason: 'the review is done, so it is left');
    expect(find.text('open review'), findsOneWidget,
        reason: 'the screen that opened it is back on top');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // The decisions are being sent, so the Node takes the body as it was sent. A
  // picture must not open while the body is on its way: a decision changed
  // then would be lost, or refused once the answer is in.
  testWidgets('an image cannot be opened while its decisions are being sent',
      (tester) async {
    final gate = Completer<void>();
    await mount(tester, postGate: gate.future);
    await tickNotice(tester);
    await openImage(tester, 'photo_00002');
    await tester.tap(find.text('Not a face: part of the artwork'));
    await tester.pump();
    await tester.pageBack();
    await finishRoute(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Send decisions').first);
    await tester.pump();
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    await tester.pump();
    await untilRequested(
        tester,
        (request) =>
            request.method == 'POST' && request.url.path == _decisions);

    // Only short pumps while the send is in flight: its progress bar never
    // settles, and a pumpAndSettle would run the fake clock past the request
    // timeout and fail the send.
    await tester.tap(find.byKey(const ValueKey('mask-tile-photo_00000')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('IMG_1.jpg'), findsNothing,
        reason: 'the image does not open while the decisions are sent');
    expect(find.text('Leave this photo out'), findsNothing);

    gate.complete();
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.byType(ArtworkSpatialMaskReviewScreen), findsNothing,
        reason: 'the Node accepted the decisions, so the review is left');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'leaving the screen evicts every review image from the image cache',
      (tester) async {
    await mount(tester);
    final cache = PaintingBinding.instance.imageCache;
    final providers = [
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        image.image,
    ];
    expect(providers, isNotEmpty);
    // The precondition: the images are held by the cache while on screen, so
    // the eviction below is what removes them.
    for (final provider in providers) {
      expect(cache.containsKey(provider), isTrue,
          reason: 'the image is held while the screen shows it');
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    for (final provider in providers) {
      expect(cache.containsKey(provider), isFalse,
          reason: 'the image is evicted when the screen is disposed');
    }
  });
}

/// Pumps until [done] holds, for at most about five seconds of real time. Each
/// pass runs real time first, so work the test started in its own zone can
/// finish. A future created in the test zone does not resume inside runAsync,
/// so the test polls for the state it waits on instead.
Future<void> _untilTrue(
  WidgetTester tester,
  bool Function() done, {
  required String reason,
}) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
  }
  expect(done(), isTrue, reason: reason);
}
