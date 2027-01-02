import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_mask_review_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_source_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/spatial_page_test_harness.dart';

void main() {
  final api = BackendApiService();
  const base = '/api/publications/spatial/drafts/artwork-1';
  const photo = 'file-photo';
  const clip = 'file-clip';

  Map<String, dynamic> file(String id, String name) => {
        'id': id,
        'fileName': name,
        'format': name.endsWith('.mp4') ? 'mp4' : 'jpeg',
        'sizeBytes': 10,
        'receivedBytes': 10,
        'sha256': id.padRight(64, 'a').substring(0, 64),
        'state': 'ready',
      };

  http.Response ok(Object data) =>
      http.Response(jsonEncode({'success': true, 'data': data}), 200);

  http.Response sources() => ok({
        'maxSourceBytes': 2147483648,
        'chunkSizeBytes': 4194304,
        'maxFiles': 256,
        'workspace': {
          'id': 'workspace-1',
          'revision': 4,
          'files': [file(photo, 'front.jpg'), file(clip, 'orbit.mp4')],
        },
      });

  Map<String, dynamic> attempt(String state,
          {Map<String, dynamic>? feedback, String? candidate}) =>
      {
        'id': 'attempt-1',
        'attempt': 1,
        'state': state,
        'stage': null,
        'cancelRequested': false,
        'problemCode': state == 'needs_more_views' ? 'sfm_failed' : null,
        'candidateDraftId': candidate,
        'feedback': feedback ?? const <String, dynamic>{},
      };

  // The page reads a processing offer before it lets an attempt start. It is
  // answered here, so each test's own backend keeps describing only the sources
  // and the attempt.
  void serve(Future<http.Response> Function(http.Request) handler) {
    api.setHttpClient(MockClient((request) async {
      if (request.method == 'GET' &&
          request.url.path == '$base/reconstructions/processing-offer') {
        expect(request.url.queryParameters['workspaceId'], 'workspace-1');
        return ok({
          'version': 'processing/2',
          'operatorName': 'Mira Processing',
          'restricted': true,
          'sourceRevision': 4,
          'sourceDigest': 'a' * 64,
          'binding': 'binding-4',
        });
      }
      return handler(request);
    }));
  }

  const permission = 'I agree that Mira Processing processes these photos and '
      'clips on their computer.';

  // The attempt cannot start before the artist ticks the permission.
  Future<void> allowProcessing(WidgetTester tester) async {
    await tapSpatialControl(tester, find.textContaining(permission));
    await tester.pump();
  }

  const started4 = {
    'workspaceId': 'workspace-1',
    'expectedRevision': 4,
    'processingPermission': {
      'accepted': true,
      'version': 'processing/2',
      'binding': 'binding-4',
    },
  };

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  // Requests complete on real async work, as in the upload screen tests.
  Future<void> mount(WidgetTester tester, {String? posterUrl}) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'spatial-source-owner',
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ArtworkSpatialSourceScreen(
            artworkId: 'artwork-1',
            accountKey: api.authAccountKey,
            posterUrl: posterUrl,
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  // Unmounting cancels the status poll an active attempt schedules.
  Future<void> unmount(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A fresh credential store per test, so one test's pending storage read
    // cannot hold up the next test's requests.
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'spatial-source-owner'));
  });

  tearDown(() => api.setAuthTokenForTesting(null));

  testWidgets('starts an attempt over the revision shown and locks the files',
      (tester) async {
    Map<String, dynamic>? current;
    Object? started;
    serve((request) async {
      if (request.url.path == '$base/sources') return sources();
      if (request.url.path == '$base/reconstructions' &&
          request.method == 'POST') {
        started = jsonDecode(request.body);
        current = attempt('queued');
        return ok(current!);
      }
      expect(request.url.path, '$base/reconstructions');
      return ok({'remoteProcessingEnabled': true, 'reconstruction': current});
    });
    await mount(tester);
    final priceLabel = find.text('Free during the pilot');
    final priceDetail = find.text(
        'Processing needs only your kubus account: no wallet, no payment.');
    expect(priceLabel, findsOneWidget);
    expect(priceDetail, findsOneWidget);
    expect(tester.getTopLeft(priceDetail).dy,
        greaterThan(tester.getBottomLeft(priceLabel).dy));
    expect(
      tester.widget<Text>(priceDetail).textSpan!.style,
      KubusFamilyType.of(tester.element(priceDetail)).body,
    );
    // More pictures can still be added while an attempt can be started.
    expect(find.text('Choose files or resume upload'), findsOneWidget);
    await allowProcessing(tester);
    await tester.ensureVisible(find.text('Create reconstruction'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Create reconstruction'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(started, started4);
    expect(find.text('Queued for processing.'), findsOneWidget);
    expect(find.text('Cancel reconstruction'), findsOneWidget);
    expect(find.text('Files are locked while a reconstruction runs.'),
        findsOneWidget);
    // Locked: no way to add a file or to delete one is offered.
    expect(find.text('Choose files or resume upload'), findsNothing);
    expect(find.text('Delete this source file'), findsNothing);
    expect(find.text('Delete source files now'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a token refresh for the same account keeps the source screen',
      (tester) async {
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    Object? started;
    serve((request) async {
      if (request.url.path == '$base/sources') return sources();
      if (request.url.path == '$base/reconstructions' &&
          request.method == 'POST') {
        started = jsonDecode(request.body);
        return ok(attempt('queued'));
      }
      return ok({'remoteProcessingEnabled': true, 'reconstruction': null});
    });
    await mount(tester);
    expect(find.textContaining('Free during the pilot'), findsOneWidget);

    // A same-account refresh commits a new session epoch while the screen is
    // open. An upload or an attempt of the same account must not stop.
    await tester.runAsync(() => api.setAuthToken(
          AccountSessionFixture.jwt(
              accountId: 'spatial-source-owner', email: 'owner@example.test'),
        ));
    await settle(tester);
    expect(find.textContaining('Free during the pilot'), findsOneWidget,
        reason: 'the screen is still the same account\'s after the refresh');

    await allowProcessing(tester);
    await tester.ensureVisible(find.text('Create reconstruction'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Create reconstruction'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(started, started4);
    await unmount(tester);
  });

  testWidgets('shows Waiting for a node while no provider has capacity',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': attempt('waiting_for_node'),
          }));
    await mount(tester);
    expect(find.textContaining('Waiting for a node'), findsOneWidget);
    expect(find.text('Create reconstruction'), findsNothing);
    await unmount(tester);
  });

  testWidgets('asks for more views and says which files were usable',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': attempt('needs_more_views', feedback: {
              'usableViews': 12,
              'requiredViews': 24,
              'inputs': [
                {'fileId': photo, 'usable': true, 'usableViews': 12},
                {
                  'fileId': clip,
                  'usable': false,
                  'usableViews': 0,
                  'reason': 'frames_too_blurry',
                },
              ],
            }),
          }));
    await mount(tester);
    expect(find.textContaining('12 of the 24 needed'), findsOneWidget);
    expect(find.text('Add more views and retry'), findsOneWidget);
    expect(find.text('Usable views: 12'), findsOneWidget);
    expect(find.text('Not usable'), findsOneWidget);
    await unmount(tester);
  });

  for (final feedback in <Map<String, dynamic>>[
    // The backend sends no counts for an sfm_failed attempt.
    {
      'usableViews': null,
      'requiredViews': null,
      'inputs': [
        {'fileId': photo, 'usable': true, 'usableViews': 1},
        {'fileId': clip, 'usable': true, 'usableViews': 1},
      ],
    },
    // Only one of the two numbers is known: still no invented figure.
    {'usableViews': 3, 'requiredViews': null},
    {'usableViews': null, 'requiredViews': 24},
    const <String, dynamic>{},
  ]) {
    testWidgets('does not invent view counts when $feedback', (tester) async {
      serve((request) async => request.url.path.endsWith('/sources')
          ? sources()
          : ok({
              'remoteProcessingEnabled': true,
              'reconstruction': attempt('needs_more_views', feedback: feedback),
            }));
      await mount(tester);
      expect(find.textContaining('Too few views'), findsNothing);
      expect(find.textContaining('0 of the'), findsNothing);
      expect(find.textContaining('of the 24 needed'), findsNothing);
      expect(
        find.textContaining(
            'Add more photos or clips with good overlap, taken from different '
            'angles'),
        findsOneWidget,
      );
      expect(find.text('Add more views and retry'), findsOneWidget);
      await unmount(tester);
    });
  }

  testWidgets('the Slovenian generic copy appears when counts are null',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': attempt('needs_more_views'),
          }));
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'spatial-source-owner',
        child: MaterialApp(
          locale: const Locale('sl'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ArtworkSpatialSourceScreen(
              artworkId: 'artwork-1', accountKey: api.authAccountKey),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    expect(find.textContaining('Dodaj več fotografij ali posnetkov'),
        findsOneWidget);
    expect(find.textContaining('0 od'), findsNothing);
    await unmount(tester);
  });

  testWidgets('renders kubus bold italic in the waiting status',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': attempt('waiting_for_node'),
          }));
    await mount(tester);
    final text = tester.widget<Text>(find.byWidgetPredicate((widget) =>
        widget is Text &&
        (widget.textSpan?.toPlainText() ?? '')
            .startsWith('Waiting for a node')));
    final brand = <TextSpan>[];
    text.textSpan!.visitChildren((span) {
      if (span is TextSpan && span.text == 'kubus') brand.add(span);
      return true;
    });
    expect(brand, hasLength(1));
    expect(brand.single.style?.fontStyle, FontStyle.italic);
    expect(brand.single.style?.fontWeight, FontWeight.w800);
    await unmount(tester);
  });

  for (final code in [
    'face_review_required',
    'provider_face_review_required'
  ]) {
    testWidgets('explains $code and marks the flagged file', (tester) async {
      final semantics = tester.ensureSemantics();
      serve((request) async => request.url.path.endsWith('/sources')
          ? sources()
          : ok({
              'remoteProcessingEnabled': true,
              'reconstruction': {
                ...attempt('needs_more_views', feedback: {
                  'inputs': [
                    {'fileId': photo, 'usable': true, 'usableViews': 3},
                    {
                      'fileId': clip,
                      'usable': false,
                      'reason': 'face_review',
                    },
                  ],
                }),
                'problemCode': code,
              },
            }));
      await mount(tester);
      expect(find.textContaining("may show a person's face"), findsOneWidget);
      expect(find.textContaining('Too few views'), findsNothing);
      expect(find.text('May show a face'), findsOneWidget);
      expect(find.text('Usable views: 3'), findsOneWidget);
      expect(find.text('Not usable'), findsNothing);
      // The ListTile merges its subtree into one node, so the label is
      // asserted on the Semantics widget that carries it.
      expect(
          find.byWidgetPredicate((widget) =>
              widget is Semantics &&
              widget.properties.label ==
                  "orbit.mp4: may show a person's face. Remove or replace this file."),
          findsOneWidget);
      expect(find.text('Add more views and retry'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      semantics.dispose();
      await unmount(tester);
    });
  }

  testWidgets('failed attempt with provider face review offers a neutral retry',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              ...attempt('failed', feedback: {
                'inputs': [
                  {
                    'fileId': clip,
                    'usable': false,
                    'reason': 'face_review',
                  },
                ],
              }),
              'problemCode': 'provider_face_review_required',
            },
          }));
    await mount(tester);
    expect(find.textContaining("may show a person's face"), findsOneWidget);
    expect(find.textContaining('not sent'), findsNothing);
    expect(find.text('May show a face'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Add more views and retry'), findsNothing);
    await unmount(tester);
  });

  testWidgets('keeps the generic text for an unknown reason', (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': attempt('needs_more_views', feedback: {
              'inputs': [
                {'fileId': clip, 'usable': false, 'reason': 'something_new'},
              ],
            }),
          }));
    await mount(tester);
    // No counts were sent, so none are invented ("0 of the 24 needed").
    expect(find.textContaining('Too few views'), findsNothing);
    expect(find.textContaining('good overlap'), findsOneWidget);
    expect(find.text('Not usable'), findsOneWidget);
    expect(find.text('May show a face'), findsNothing);
    await unmount(tester);
  });

  testWidgets('keeps uploads available while remote processing is paused',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({'remoteProcessingEnabled': false, 'reconstruction': null}));
    await mount(tester);
    expect(
        find.textContaining('Remote reconstruction is paused'), findsOneWidget);
    expect(find.text('Create reconstruction'), findsNothing);
    expect(find.text('Choose files or resume upload'), findsOneWidget);
    await unmount(tester);
  });

  for (final (switchAccount, drawn) in [
    (false, true),
    (true, true),
    (true, false)
  ]) {
    testWidgets(
        'the source filename disappears on ${switchAccount ? 'account switch' : 'sign-out'} ${drawn ? 'during' : 'just before'} delete confirmation',
        (tester) async {
      installEmptySecureStorage();
      var deletions = 0;
      serve((request) async {
        if (request.method == 'DELETE') deletions++;
        if (request.url.path == '$base/sources') return sources();
        return ok({'remoteProcessingEnabled': true, 'reconstruction': null});
      });
      await mount(tester);
      await tapSpatialControl(
          tester, find.text('Delete this source file').first);
      if (drawn) {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.widgetWithText(Dialog, 'front.jpg'), findsOneWidget);
      }

      if (switchAccount) {
        api.setAuthTokenForTesting(
            AccountSessionFixture.jwt(accountId: 'another-owner'));
        AccountIdentity.notifyListenersChanged();
      } else {
        await tester.runAsync(() => api.clearAuth());
      }
      await tester.pump();
      if (!drawn) await tester.pump();
      expect(find.text('front.jpg'), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(
          find.text(
              'Sign in to the account that opened this screen to continue.'),
          findsOneWidget);
      expect(deletions, 0);
      await unmount(tester);
    });
  }

  for (final processingEnabled in [true, false]) {
    testWidgets(
        'opens a ready candidate for preview and submission with remote processing ${processingEnabled ? 'enabled' : 'paused'}',
        (tester) async {
      serve((request) async {
        if (request.url.path.endsWith('/sources')) return sources();
        if (request.url.path.endsWith('/attempt-1/candidate')) {
          return ok({
            'id': 'draft-9',
            'artworkId': 'artwork-1',
            'origin': 'reconstruction',
            'fileName': 'reconstruction.ply',
            'format': 'ply',
            'sizeBytes': 64,
            'receivedBytes': 64,
            'sha256': 'b' * 64,
            'state': 'ready',
            'chunkSizeBytes': 4194304,
          });
        }
        if (request.url.path.endsWith('/reconstructions')) {
          return ok({
            'remoteProcessingEnabled': processingEnabled,
            'reconstruction': attempt('ready', candidate: 'draft-9'),
          });
        }
        return http.Response('{}', 404);
      });
      await mount(tester, posterUrl: 'https://example.test/cover.jpg');
      expect(find.textContaining('the published model does not change'),
          findsOneWidget);
      expect(find.text('Create reconstruction'),
          processingEnabled ? findsOneWidget : findsNothing);
      await tester.ensureVisible(find.text('Preview and submit'));
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(find.text('Preview and submit'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await settle(tester);
      expect(find.byType(ArtworkSpatialReviewScreen), findsOneWidget);
      // The artwork's poster travels with the candidate to the review screen, so
      // its viewer has something to show when the preview cannot load.
      expect(
          tester
              .widget<ArtworkSpatialReviewScreen>(
                  find.byType(ArtworkSpatialReviewScreen))
              .posterUrl,
          'https://example.test/cover.jpg');
      await unmount(tester);
    });
  }

  Map<String, dynamic> maskAttempt(
    String state, {
    String? stage,
    String? problemCode,
    Map<String, dynamic>? maskReview,
    bool cancelRequested = false,
  }) =>
      {
        'id': 'attempt-1',
        'attempt': 1,
        'state': state,
        'stage': stage,
        'cancelRequested': cancelRequested,
        'problemCode': problemCode,
        'candidateDraftId': null,
        'feedback': const <String, dynamic>{},
        'maskReview': maskReview ??
            {
              'required': true,
              'state': null,
              'counts': null,
              'decidedAt': null
            },
      };

  // The review of an ended attempt that had one: the view reports it closed.
  const Map<String, dynamic> closedReview = {
    'required': true,
    'state': 'closed',
    'counts': null,
    'decidedAt': null,
  };

  // The attempt card's review action opens the review, and the attempt is read
  // again when the artist comes back.
  testWidgets('polling pauses during mask review and refreshes on return',
      (tester) async {
    var sourceReads = 0;
    var statusReads = 0;
    serve((request) async {
      if (request.url.path.endsWith('/sources')) {
        sourceReads++;
        return sources();
      }
      if (request.url.path ==
          '/api/spatial/reconstructions/attempt-1/mask-review') {
        return ok({
          'state': 'closed',
          'noticeVersion': 'mask-review-notice/1',
          'images': <Object>[],
        });
      }
      statusReads++;
      return ok({
        'remoteProcessingEnabled': true,
        'reconstruction': maskAttempt('preparing',
            stage: 'awaiting_mask_review',
            maskReview: {
              'required': true,
              'state': 'awaiting',
              'counts': {'images': 3, 'regions': 2, 'flagged': 1},
              'decidedAt': null,
            }),
      });
    });
    await mount(tester);
    expect(
        find.textContaining(
            'Some covered areas need checking before processing continues.'),
        findsOneWidget);
    expect(
        find.textContaining('Preparing your photos and clips'), findsNothing);
    expect(find.text('Check covered areas'), findsOneWidget);
    expect(find.text('Cancel reconstruction'), findsOneWidget);
    expect(find.byType(InlineLoading), findsNothing);
    await tester.ensureVisible(find.text('Check covered areas'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Check covered areas'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    final review = find.byType(ArtworkSpatialMaskReviewScreen);
    expect(review, findsOneWidget);
    expect((sourceReads, statusReads), (1, 1));
    await tester.pump(const Duration(seconds: 11));
    await settle(tester);
    expect((sourceReads, statusReads), (1, 1));
    Navigator.of(tester.element(review)).pop();
    await tester.pumpAndSettle();
    await settle(tester);
    expect((sourceReads, statusReads), (2, 2));
    await unmount(tester);
  });

  testWidgets('a failed refresh keeps what was read, with Retry above it',
      (tester) async {
    var failing = false;
    serve((request) async {
      if (failing) return http.Response('{"success":false}', 409);
      if (request.url.path.endsWith('/sources')) return sources();
      return ok({
        'remoteProcessingEnabled': true,
        'reconstruction': maskAttempt('preparing',
            stage: 'awaiting_mask_review',
            maskReview: {
              'required': true,
              'state': 'awaiting',
              'counts': {'images': 3, 'regions': 2, 'flagged': 1},
              'decidedAt': null,
            }),
      });
    });
    await mount(tester);
    expect(find.text('Cancel reconstruction'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);

    // Coming back to the app reads again.
    failing = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Cancel reconstruction'), findsOneWidget);
    expect(find.text('Check covered areas'), findsOneWidget);
    expect(tester.getTopLeft(find.text('This did not load.')).dy,
        lessThan(tester.getTopLeft(find.text('Check covered areas')).dy));

    failing = false;
    await tester.ensureVisible(find.text('Retry'));
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('Cancel reconstruction'), findsOneWidget);
    await unmount(tester);
  });

  for (final attempt in <({String name, Map<String, dynamic> reconstruction})>[
    (
      name: 'a closed review of a failed attempt',
      reconstruction: {
        'state': 'failed',
        'problemCode': 'mask_review_expired',
        'maskReview': {
          'required': true,
          'state': 'closed',
          'counts': null,
          'decidedAt': null,
        },
      },
    ),
    (
      name: 'an awaiting review of a failed attempt',
      reconstruction: {
        'state': 'failed',
        'problemCode': 'mask_review_expired',
        'maskReview': {
          'required': true,
          'state': 'awaiting',
          'counts': null,
          'decidedAt': null,
        },
      },
    ),
  ]) {
    testWidgets('${attempt.name} has no review action and says it expired',
        (tester) async {
      serve((request) async => request.url.path.endsWith('/sources')
          ? sources()
          : ok({
              'remoteProcessingEnabled': true,
              'reconstruction': {
                ...maskAttempt('failed'),
                ...attempt.reconstruction,
              },
            }));
      await mount(tester);
      expect(
          find.textContaining(
              'No one checked the covered areas in time, so this attempt was closed.'),
          findsOneWidget);
      expect(find.text('Check covered areas'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      await unmount(tester);
    });
  }

  testWidgets('a review of a node that is too old says to update the node',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              ...maskAttempt('failed'),
              'problemCode': 'mask_review_unsupported',
            },
          }));
    await mount(tester);
    expect(
        find.textContaining(
            'This kubus Node cannot check covered areas yet. Update it'),
        findsOneWidget);
    expect(find.text('Check covered areas'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a review set that is too large says to use fewer photos',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              ...maskAttempt('failed'),
              'problemCode': 'mask_review_too_large',
            },
          }));
    await mount(tester);
    expect(
        find.textContaining(
            'There are too many photos with covered areas to check in one go. Use fewer photos, then try again.'),
        findsOneWidget);
    expect(find.text('Check covered areas'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    await unmount(tester);
  });

  // Ruling 19: a cancel that is pending takes the review out of reach, even
  // while the review itself still says awaiting. The attempt reads as
  // cancelling, with no review action and no cancel button.
  testWidgets('a cancel pending on an awaiting review offers no review action',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': maskAttempt('preparing',
                stage: 'awaiting_mask_review',
                cancelRequested: true,
                maskReview: {
                  'required': true,
                  'state': 'awaiting',
                  'counts': null,
                  'decidedAt': null,
                }),
          }));
    await mount(tester);
    expect(
        find.textContaining('Cancelling. The kubus Node is stopping the job.'),
        findsOneWidget);
    expect(find.text('Check covered areas'), findsNothing);
    expect(
        find.textContaining('Some covered areas need checking'), findsNothing);
    expect(find.text('Cancel reconstruction'), findsNothing);
    await unmount(tester);
  });

  // Ruling 19: a review is closed for every attempt that has ended or is
  // ending, including one that needs more views. None of them offers an action,
  // whatever the review still says.
  for (final attempt in ['needs_more_views', 'failed', 'cancelled']) {
    for (final review in ['closed', 'awaiting']) {
      testWidgets('a $review review of a $attempt attempt offers no action',
          (tester) async {
        serve((request) async => request.url.path.endsWith('/sources')
            ? sources()
            : ok({
                'remoteProcessingEnabled': true,
                'reconstruction': maskAttempt(attempt, maskReview: {
                  'required': true,
                  'state': review,
                  'counts': null,
                  'decidedAt': null,
                }),
              }));
        await mount(tester);
        expect(find.text('Check covered areas'), findsNothing);
        expect(find.textContaining('Some covered areas need checking'),
            findsNothing);
        await unmount(tester);
      });
    }
  }

  testWidgets('a decided review reads as preparing, with no review action',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': maskAttempt('preparing',
                stage: 'applying_mask_review',
                maskReview: {
                  'required': true,
                  'state': 'decided',
                  'counts': null,
                  'decidedAt': '2026-11-28T10:00:00Z',
                }),
          }));
    await mount(tester);
    expect(
        find.textContaining('Preparing your photos and clips'), findsOneWidget);
    expect(find.text('Check covered areas'), findsNothing);
    await unmount(tester);
  });

  // With a review, a face code names faces that were not confirmed as covered.
  // There is no file to remove, so the remove-or-replace advice must not show.
  // The backend stores a face code as needs_more_views; failed is read too.
  for (final code in const [
    'face_review_required',
    'provider_face_review_required',
  ]) {
    for (final state in const ['needs_more_views', 'failed']) {
      testWidgets(
          'with a review, a $code $state attempt says the faces could not be confirmed as covered',
          (tester) async {
        serve((request) async => request.url.path.endsWith('/sources')
            ? sources()
            : ok({
                'remoteProcessingEnabled': true,
                'reconstruction': {
                  ...maskAttempt(state,
                      problemCode: code, maskReview: closedReview),
                },
              }));
        await mount(tester);
        expect(
            find.textContaining(
                'Some faces could not be confirmed as covered, so processing stopped.'),
            findsOneWidget);
        expect(find.textContaining("may show a person's face"), findsNothing);
        expect(find.textContaining('Remove or replace'), findsNothing);
        expect(find.textContaining('Processing failed.'), findsNothing);
        await unmount(tester);
      });

      // The deployment requires the review, but this attempt never had one (the
      // view reports no state). Its files are the ones to change, so the old
      // advice stays, whatever the deployment requires.
      testWidgets(
          'without a review, a $code $state attempt keeps the remove-or-replace advice',
          (tester) async {
        serve((request) async => request.url.path.endsWith('/sources')
            ? sources()
            : ok({
                'remoteProcessingEnabled': true,
                'reconstruction': {
                  ...maskAttempt(state, problemCode: code),
                },
              }));
        await mount(tester);
        expect(find.textContaining("may show a person's face"), findsOneWidget);
        expect(find.textContaining('Remove or replace'), findsOneWidget);
        expect(
            find.textContaining('Some faces could not be confirmed as covered'),
            findsNothing);
        await unmount(tester);
      });
    }
  }

  // With a review, a file is never marked for removal, even when the Node
  // attaches the reason. The mark and the attempt's advice follow one test.
  testWidgets(
      'with a review, a face reason on a file does not say remove or replace',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              ...maskAttempt('needs_more_views',
                  problemCode: 'face_review_required',
                  maskReview: closedReview),
              'feedback': {
                'inputs': [
                  {'fileId': photo, 'usable': true, 'usableViews': 3},
                  {
                    'fileId': clip,
                    'usable': false,
                    'reason': 'face_review',
                  },
                ],
              },
            },
          }));
    await mount(tester);
    expect(find.textContaining('Remove or replace'), findsNothing);
    expect(find.text('May show a face'), findsNothing);
    expect(find.text('Not usable'), findsOneWidget);
    await unmount(tester);
  });

  // Without a review the file is marked, even with the gate on: the attempt's
  // advice names the marked files, so the mark must be there to match it.
  testWidgets(
      'without a review, a face reason on a file says remove or replace, with the gate on',
      (tester) async {
    serve((request) async => request.url.path.endsWith('/sources')
        ? sources()
        : ok({
            'remoteProcessingEnabled': true,
            'reconstruction': {
              ...maskAttempt('needs_more_views',
                  problemCode: 'face_review_required'),
              'feedback': {
                'inputs': [
                  {'fileId': photo, 'usable': true, 'usableViews': 3},
                  {
                    'fileId': clip,
                    'usable': false,
                    'reason': 'face_review',
                  },
                ],
              },
            },
          }));
    await mount(tester);
    expect(find.textContaining('Remove or replace'), findsOneWidget);
    expect(find.text('May show a face'), findsOneWidget);
    expect(find.text('Not usable'), findsNothing);
    await unmount(tester);
  });

  // A cancel the artist asked for ends the review's actions, even while the
  // backend still reports the review as awaiting a decision.
  testWidgets(
      'a review of an attempt being cancelled is not offered for decisions',
      (tester) async {
    serve((request) async {
      if (request.url.path.endsWith('/sources')) return sources();
      return ok({
        'remoteProcessingEnabled': true,
        'reconstruction': {
          ...maskAttempt('preparing',
              stage: 'awaiting_mask_review',
              maskReview: {
                'required': true,
                'state': 'awaiting',
                'counts': null,
                'decidedAt': null
              }),
          'cancelRequested': true,
        },
      });
    });
    await mount(tester);
    expect(find.textContaining('Cancelling'), findsOneWidget);
    expect(find.text('Check covered areas'), findsNothing);
    await unmount(tester);
  });
}
