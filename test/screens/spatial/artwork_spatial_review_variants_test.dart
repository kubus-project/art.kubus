import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/widgets/common/kubus_date_picker.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/spatial_upload_draft.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_review_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/auth_credential_store.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/held_session_credential_store.dart';
import '../../support/spatial_page_test_harness.dart';

/// Stands in for the spatial viewer: it asks for the private bytes exactly as
/// the real viewer does and shows what came back.
class _FakeViewer extends StatefulWidget {
  const _FakeViewer({
    required this.privateBytes,
    required this.onResult,
    required this.acknowledge,
  });

  final Future<Uint8List> Function() privateBytes;
  final ValueChanged<bool> onResult;
  final void Function(ValueChanged<bool>) acknowledge;

  @override
  State<_FakeViewer> createState() => _FakeViewerState();
}

class _FakeViewerState extends State<_FakeViewer> {
  String _text = 'loading';

  @override
  void initState() {
    super.initState();
    widget.privateBytes().then((bytes) {
      if (!mounted) return;
      setState(() => _text = 'loaded ${bytes.length}');
      widget.acknowledge(widget.onResult);
    }, onError: (Object _) {
      if (!mounted) return;
      setState(() => _text = 'viewer failed');
      widget.onResult(false);
    });
  }

  @override
  Widget build(BuildContext context) => Text(_text);
}

void main() {
  late BackendApiService api;
  // GET and POST responses are reused by URL, so every test gets its own id.
  var runs = 0;
  late String draftId;
  String base() => '/api/publications/spatial/drafts/artwork-1/$draftId';
  final fullBytes = Uint8List.fromList(List<int>.filled(64, 1));
  final lightBytes = Uint8List.fromList(List<int>.filled(16, 2));
  // The lightweight size, but other bytes: its digest must refuse it.
  final otherLightBytes = Uint8List.fromList(List<int>.filled(16, 3));
  final changedFullBytes = Uint8List.fromList(List<int>.filled(96, 4));
  final changedLightBytes = Uint8List.fromList(List<int>.filled(20, 5));

  String sha(Uint8List bytes) => crypto.sha256.convert(bytes).toString();

  // The candidate digest as the backend writes it for a candidate with a
  // companion: the digest of both variants' sha256 values, keys sorted (contract
  // 36). The read gives it, and a submission names it.
  String candidateDigestOf(String full, String light) => crypto.sha256
      .convert(utf8.encode(jsonEncode({'full': full, 'lightweight': light})))
      .toString();
  final candidateDigest = candidateDigestOf(sha(fullBytes), sha(lightBytes));
  final changedCandidateDigest =
      candidateDigestOf(sha(changedFullBytes), sha(changedLightBytes));
  // The candidate digest the backend holds now: a read gives it, and a
  // submission naming another one is refused.
  var candidateDigestNow = candidateDigest;
  // When set, a read names no candidate digest at all.
  var omitCandidateDigest = false;
  List<dynamic> missingGrantPermissions = <dynamic>[];
  Map<String, Object> requiredScopes = <String, Object>{
    'capture': true,
    'reproduction': true,
    'third_party_processing': true,
    'create_3d': true,
    'public_display': true,
    'public_distribution': true,
    'decentralized_replication': true,
    'download_export': true,
    'commercial_reuse': false,
  };
  Object? grantValidFrom;
  Object? grantValidUntil;
  String grantStatus = 'active';
  bool openEndedGrant = false;
  String? priorCapturedAt;
  bool omitCaptureDate = false;
  String? priorMarkerId = 'marker-1';
  String priorState = 'information_required';
  String? priorDeliveryState;
  List<Map<String, dynamic>> reviewMarkers = <Map<String, dynamic>>[
    {'id': 'marker-1', 'name': 'Wall'}
  ];
  Map<String, dynamic>? currentDraft;
  Map<String, dynamic>? staleDraftRead;
  var metadataReads = 0;
  List<ValueChanged<bool>>? heldAcknowledgements;

  void acknowledge(ValueChanged<bool> onResult) {
    final held = heldAcknowledgements;
    if (held == null) {
      onResult(true);
    } else {
      held.add(onResult);
    }
  }

  Map<String, dynamic> draftJson(String id, Uint8List bytes) => {
        'id': id,
        'artworkId': 'artwork-1',
        'origin': 'reconstruction',
        'fileName': 'reconstruction.ply',
        'format': 'ply',
        'sizeBytes': bytes.length,
        'receivedBytes': bytes.length,
        'sha256': sha(bytes),
        'state': 'ready',
        'chunkSizeBytes': 4194304,
      };

  SpatialUploadDraft candidate({
    bool withLightweight = true,
    String origin = 'reconstruction',
  }) =>
      SpatialUploadDraft.fromJson({
        ...draftJson(draftId, fullBytes),
        'origin': origin,
        if (withLightweight)
          'lightweight': draftJson('$draftId-light', lightBytes),
      });

  http.Response ok(Object data) =>
      http.Response(jsonEncode({'success': true, 'data': data}), 200);

  // An earlier submission asked for information, so the form is open again and
  // the artist can submit. The marker and the capture date come from it.
  Map<String, dynamic> reviewDetails() => {
        'submission': {
          'id': 'submission-1',
          'revision': 1,
          'state': priorState,
          if (priorDeliveryState != null) 'deliveryState': priorDeliveryState,
          'markerId': priorMarkerId,
          if (!omitCaptureDate)
            'capturedAt': priorCapturedAt ??
                DateTime.now()
                    .toUtc()
                    .subtract(const Duration(days: 1))
                    .toIso8601String(),
          'capturedBy': 'The artist',
          'transform': null,
        },
        'markers': reviewMarkers,
        'attributions': <Object>[],
        'artworkTitle': 'Mural',
        'ownerAccountId': 'review-owner',
        'requiredScopes': requiredScopes,
        'missingGrantPermissions': missingGrantPermissions,
        'candidateDigest': omitCandidateDigest ? null : candidateDigestNow,
        'grant': {
          'validFrom': grantValidFrom ??
              DateTime.now()
                  .toUtc()
                  .subtract(const Duration(days: 365))
                  .toIso8601String(),
          'validUntil': openEndedGrant
              ? null
              : grantValidUntil ??
                  DateTime.now()
                      .toUtc()
                      .add(const Duration(days: 365))
                      .toIso8601String(),
          'status': grantStatus,
        },
      };

  late List<Map<String, dynamic>> posts;
  late List<Uri> previews;
  var failPreview = false;
  var sendOtherLightBytes = false;
  // Holds the full variant's answer back, so a test can finish it after the
  // artist has moved to the lightweight variant.
  Completer<void>? holdFull;
  // Holds the submission's answer back, so an account can change while the
  // backend is still accepting it.
  Completer<void>? holdSubmission;
  var failLightweight = false;
  var failFull = false;
  // How many times the review's details were read.
  var detailReads = 0;
  final Set<int> failedDetailReads = <int>{};
  // Fails every read of the review once a submission has been sent, so the
  // screen cannot read the state the backend moved to.
  var failReadsAfterPost = false;
  // Refuses the submission the way the backend does for a submission that does
  // not name both variants as reviewed: HTTP 422 with the machine code.
  var refuseSubmission = false;

  setUp(() {
    api = BackendApiService();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // A fresh credential store per test, so one test's pending storage read
    // cannot hold up the next test's requests.
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(
        AccountSessionFixture.jwt(accountId: 'review-owner'));
    draftId = 'variants-${runs++}';
    posts = <Map<String, dynamic>>[];
    previews = <Uri>[];
    failPreview = false;
    sendOtherLightBytes = false;
    holdFull = null;
    holdSubmission = null;
    failLightweight = false;
    failFull = false;
    refuseSubmission = false;
    failReadsAfterPost = false;
    candidateDigestNow = candidateDigest;
    omitCandidateDigest = false;
    missingGrantPermissions = <dynamic>[];
    requiredScopes = <String, Object>{
      'capture': true,
      'reproduction': true,
      'third_party_processing': true,
      'create_3d': true,
      'public_display': true,
      'public_distribution': true,
      'decentralized_replication': true,
      'download_export': true,
      'commercial_reuse': false,
    };
    grantValidFrom = null;
    grantValidUntil = null;
    grantStatus = 'active';
    openEndedGrant = false;
    priorCapturedAt = null;
    omitCaptureDate = false;
    priorMarkerId = 'marker-1';
    priorState = 'information_required';
    priorDeliveryState = null;
    reviewMarkers = <Map<String, dynamic>>[
      {'id': 'marker-1', 'name': 'Wall'}
    ];
    detailReads = 0;
    failedDetailReads.clear();
    currentDraft = null;
    staleDraftRead = null;
    metadataReads = 0;
    heldAcknowledgements = null;
    api.setHttpClient(MockClient((request) async {
      const preparedPath = '/api/publications/spatial/drafts/artwork-1';
      if (request.method == 'GET' &&
          (request.url.path == preparedPath ||
              request.url.path ==
                  '$preparedPath/reconstructions/attempt-1/candidate')) {
        metadataReads++;
        final draft = staleDraftRead ?? currentDraft!;
        staleDraftRead = null;
        return ok(draft);
      }
      if (request.url.path == '${base()}/submission') {
        if (request.method == 'GET') detailReads += 1;
        if (request.method == 'POST') {
          posts.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (holdSubmission != null) await holdSubmission!.future;
          if (refuseSubmission) {
            return http.Response(
                jsonEncode({
                  'success': false,
                  'error': 'SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED',
                  'errorCode': 'SPATIAL_DRAFT_VARIANTS_NOT_REVIEWED',
                }),
                422,
                headers: {'content-type': 'application/json'});
          }
          // Every submission names the candidate it reviewed, with or without a
          // companion (contract 36). Another one, or none, is refused and nothing
          // is stored, as the backend does.
          final sent = posts.last;
          if (sent['candidateDigest'] != candidateDigestNow) {
            return http.Response(
                jsonEncode({
                  'success': false,
                  'error': 'SPATIAL_DRAFT_CANDIDATE_CHANGED',
                  'errorCode': 'SPATIAL_DRAFT_CANDIDATE_CHANGED',
                }),
                409,
                headers: {'content-type': 'application/json'});
          }
        }
        if (request.method == 'GET' &&
            failedDetailReads.contains(detailReads)) {
          return http.Response('nope', 500);
        }
        if (request.method == 'GET' && failReadsAfterPost && posts.isNotEmpty) {
          return http.Response('nope', 500);
        }
        return ok(reviewDetails());
      }
      if (request.url.path == '${base()}/preview') {
        previews.add(request.url);
        final light = request.url.queryParameters['variant'] == 'lightweight';
        if (!light && holdFull != null) await holdFull!.future;
        if (failPreview || (light ? failLightweight : failFull)) {
          return http.Response('nope', 500);
        }
        if (light && sendOtherLightBytes) {
          return http.Response.bytes(otherLightBytes, 200);
        }
        final current = currentDraft;
        if (current != null) {
          return http.Response.bytes(
              light ? changedLightBytes : changedFullBytes, 200);
        }
        return http.Response.bytes(light ? lightBytes : fullBytes, 200);
      }
      return http.Response('{}', 404);
    }));
  });

  tearDown(() {
    api.setAuthTokenForTesting(null);
    SpatialDeviceClass.debugSignals = null;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
  }

  // [accountKey] is the account the opening screen belongs to. The screens that
  // open this review pass theirs; a test opens it for the signed-in account
  // unless it says otherwise.
  Future<void> mount(WidgetTester tester, SpatialUploadDraft draft,
      {String? accountKey,
      String? reconstructionId,
      Widget Function(Widget page)? around}) async {
    // Tall enough that the preview, the form and the submit are all on screen,
    // so no test has to scroll back up to a control it already used.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'review-owner',
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: (around ??
              (page) => page)(ChangeNotifierProvider<KubusNodeProvider?>.value(
            value: KubusNodeProvider(),
            child: ArtworkSpatialReviewScreen(
              draft: draft,
              accountKey: accountKey ?? api.authAccountKey,
              reconstructionId: reconstructionId,
              posterUrl: 'https://example.test/poster.jpg',
              viewerBuilder: (content, node, privateBytes, poster, onResult) =>
                  _FakeViewer(
                      privateBytes: privateBytes,
                      onResult: onResult,
                      acknowledge: acknowledge),
            ),
          )),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  // Pushes the screen from a root route, as the source screen does, so a
  // submission that succeeds can pop back to it.
  Future<void> mountPushed(
      WidgetTester tester, SpatialUploadDraft draft) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'review-owner',
        child: ChangeNotifierProvider<KubusNodeProvider?>.value(
          value: KubusNodeProvider(),
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => ArtworkSpatialReviewScreen(
                          draft: draft,
                          accountKey: api.authAccountKey,
                          posterUrl: 'https://example.test/poster.jpg',
                          viewerBuilder:
                              (content, node, privateBytes, poster, onResult) =>
                                  _FakeViewer(
                                      privateBytes: privateBytes,
                                      onResult: onResult,
                                      acknowledge: acknowledge),
                        ),
                      ),
                    ),
                    child: const Text('open variants'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open variants'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
    await tester.pumpAndSettle();
  }

  /// The family text box stands under its label.
  Finder fieldNamed(String label) => find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is CreatorTextBox && widget.label == label,
        ),
        matching: find.byType(TextFormField),
      );

  Future<void> tapFinder(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(finder);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) =>
      tapFinder(tester, find.text(text));

  /// Fills the required fields and confirms managed processing when needed.
  Future<void> completeForm(
    WidgetTester tester, {
    bool confirmRights = true,
    bool confirmProcessing = true,
  }) async {
    final summary = fieldNamed('Private rights summary');
    await tester.ensureVisible(summary);
    await tester.enterText(summary, 'Permission on file');
    final document = fieldNamed('Private permission record reference');
    await tester.ensureVisible(document);
    await tester.enterText(document, 'REC-1');
    await settle(tester);
    if (confirmRights) {
      // R62.3 replaces the checkbox tile with the family square row.
      await tapFinder(
          tester, find.byKey(const ValueKey('spatial-review-rights-check')));
    }
    final processingConsent = find.text(
        'I separately approve managed processing for this reconstruction.');
    if (confirmRights &&
        confirmProcessing &&
        processingConsent.evaluate().isNotEmpty) {
      await tapText(tester,
          'I separately approve managed processing for this reconstruction.');
    }
  }

  // R63.1: these finders follow the family action while keeping every submit
  // precondition and delivery assertion below unchanged.
  Finder submitButton() => find.byKey(const ValueKey('spatial-review-submit'));

  bool submitEnabled(WidgetTester tester) =>
      tester.widget<KubusButton>(submitButton()).onPressed != null;

  String selectedVariant(WidgetTester tester) => tester
      .widget<CreatorChoice<String>>(
        find.byKey(const ValueKey('spatial-review-variant-lightweight')),
      )
      .selected;

  bool fieldReadOnly(WidgetTester tester, String label) => tester
      .widget<TextField>(find.descendant(
          of: fieldNamed(label), matching: find.byType(TextField)))
      .readOnly;

  // Waits, in real time, until the fake backend has received a submission.
  // Each pass also pumps, as untilRequested does in the mask review screen's
  // test, so the submit is not left waiting on a pump that an earlier step
  // happened to give it.
  Future<void> untilPosted(WidgetTester tester) async {
    for (var i = 0; i < 300 && posts.isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(posts, isNotEmpty, reason: 'the submission was sent');
  }

  const explainerLine =
      'The lightweight preview keeps the base colour but drops colour that '
      'changes with the viewing angle. Phones and the homepage load it.';
  const whyLine =
      'Open both previews, full quality and lightweight, before you submit.';
  const candidateChangedLine =
      'This reconstruction changed after you opened it. Open both versions '
      'again, then submit.';
  const variantsLine =
      'The review covers both variants: full quality (64 B) and lightweight '
      'preview (16 B).';

  Future<void> unmount(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  testWidgets('without a marker the way to the map is the shell\'s own',
      (tester) async {
    reviewMarkers = <Map<String, dynamic>>[];
    priorMarkerId = null;
    final opened = <KubusPlace>[];
    await mount(tester, candidate(),
        around: (page) => DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () {},
              navigateToRoute: (_) {},
              openPlace: opened.add,
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: page,
            ));
    await tester.tap(find.text('Open the map'));
    await tester.pump();
    expect(opened, [KubusPlace.map]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a first review read failure shows only load message and Retry',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    failedDetailReads.add(1);
    final draft = candidate();
    await mount(tester, draft);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text(draft.fileName), findsNothing,
        reason: 'a first failed read has no candidate details to show');
    expect(find.text('Open private preview'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
    expect(submitButton(), findsNothing);
    await unmount(tester);
  });

  testWidgets('a failed refresh keeps loaded review details with Retry',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    failedDetailReads.add(2);
    final draft = candidate();
    await mount(tester, draft);
    expect(find.text(draft.fileName), findsOneWidget,
        reason: 'the first read loaded the review');

    final l10n = AppLocalizations.of(
        tester.element(find.byType(ArtworkSpatialReviewScreen)))!;
    await tapText(tester, l10n.spatialReviewRefresh);
    await settle(tester);

    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text(draft.fileName), findsOneWidget);
    expect(find.text('Open private preview'), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
    expect(submitButton(), findsOneWidget,
        reason: 'a failed refresh keeps the details that were already loaded');
    await unmount(tester);
  });

  testWidgets(
      'reconstruction processing needs separate candidate-bound consent and sends all three claims',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate());
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    await completeForm(tester, confirmRights: false, confirmProcessing: false);

    expect(submitEnabled(tester), isFalse);
    expect(
        find.textContaining(
            'The GPU provider can decrypt only the prepared, masked set'),
        findsOneWidget);

    // R62.3 retains the rights decision on its family square row.
    await tapFinder(
        tester, find.byKey(const ValueKey('spatial-review-rights-check')));
    expect(submitEnabled(tester), isFalse,
        reason: 'public download consent does not grant managed processing');
    await tapText(tester,
        'I separately approve managed processing for this reconstruction.');
    expect(submitEnabled(tester), isTrue);
    await tapFinder(tester, submitButton());

    final body = posts.single;
    expect(body['scopes']['third_party_processing'], isTrue);
    expect((body['claims'] as List), hasLength(3));
    expect((body['claims'] as List).map((claim) => claim['layer']).toList(),
        ['underlying_work', 'source_media', 'spatial_representation']);
    for (final claim in body['claims'] as List) {
      expect(claim['scopes']['third_party_processing'], isTrue);
    }
    expect(body['candidateDigest'], candidateDigest);
    await unmount(tester);
  });

  testWidgets('the review is a family page with its squares on the edge',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 390, deviceMemoryGb: 8);
    await mount(tester, candidate());
    tester.view.physicalSize = const Size(390, 2400);
    await tester.pump();
    expectFamilyPage();
    await tapText(tester, 'Open private preview');
    final squares = find.byType(KubusCheckSquare);
    expect(squares, findsWidgets);
    for (var i = 0; i < squares.evaluate().length; i++) {
      expect(tester.getTopLeft(squares.at(i)).dx,
          moreOrLessEquals(21, epsilon: .5));
    }
    await unmount(tester);
  });

  testWidgets('the squares stand when the system text is set smaller',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = .85;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate());
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    await completeForm(tester, confirmRights: false, confirmProcessing: false);
    expect(tester.takeException(), isNull);
    expect(find.byType(KubusCheckSquare), findsWidgets);
    await unmount(tester);
  });

  testWidgets('prepared upload never infers managed processing permission',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    openEndedGrant = true;
    requiredScopes = <String, Object>{
      'capture': true,
      'reproduction': true,
      'third_party_processing': false,
      'create_3d': true,
      'public_display': true,
      'public_distribution': true,
      'decentralized_replication': true,
      'download_export': true,
      'commercial_reuse': false,
    };
    await mount(tester, candidate(origin: 'upload'));
    expect(
        find.text(
            'I separately approve managed processing for this reconstruction.'),
        findsNothing);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    await completeForm(tester);

    expect(submitEnabled(tester), isTrue);
    await tapFinder(tester, submitButton());
    final body = posts.single;
    expect(body['scopes']['third_party_processing'], isFalse);
    expect(body['validUntil'], isNull);
    for (final claim in body['claims'] as List) {
      expect(claim['scopes']['third_party_processing'], isFalse);
    }
    await unmount(tester);
  });

  testWidgets('invalid grant dates fail closed without throwing',
      (tester) async {
    grantValidFrom = 123;
    await mount(tester, candidate());

    expect(
        find.text('An active permission record is required before submission.'),
        findsOneWidget);
    expect(find.text('Private rights summary'), findsNothing);
    await unmount(tester);

    grantValidFrom = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 30))
        .toIso8601String();
    grantValidUntil = 'not-a-date';
    await mount(tester, candidate());
    expect(
        find.text('An active permission record is required before submission.'),
        findsOneWidget);
    expect(find.text('Private rights summary'), findsNothing);
    await unmount(tester);
  });

  testWidgets('capture date must fall within the grant interval',
      (tester) async {
    grantValidFrom = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 30))
        .toIso8601String();
    priorCapturedAt = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 60))
        .toIso8601String();
    candidateDigestNow = sha(fullBytes);
    await mount(tester, candidate(withLightweight: false));
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    await unmount(tester);
  });

  testWidgets('capture time on the first grant day is preserved',
      (tester) async {
    final today = DateTime.now();
    final captureDay = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 1));
    priorCapturedAt =
        DateTime(captureDay.year, captureDay.month, captureDay.day, 10, 30)
            .toUtc()
            .toIso8601String();
    grantValidFrom =
        DateTime(captureDay.year, captureDay.month, captureDay.day, 12)
            .toUtc()
            .toIso8601String();
    grantValidUntil =
        DateTime(captureDay.year, captureDay.month, captureDay.day + 2)
            .toUtc()
            .toIso8601String();
    candidateDigestNow = sha(fullBytes);
    await mount(tester, candidate(withLightweight: false));
    await completeForm(tester);

    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget,
        reason: 'the only available preview is the full file');

    expect(submitEnabled(tester), isFalse,
        reason: 'the recorded 10:30 capture precedes the noon grant start');
    // R62.4 presents date and time as one field-shaped family button.
    await tapFinder(tester, find.byKey(const ValueKey('spatial-review-date')));
    await tapText(tester, 'OK');
    Finder numberIn(String box) => find.descendant(
        of: find.byKey(Key(box)), matching: find.byType(EditableText));
    await tester.enterText(numberIn('time_hour'), '13');
    await tester.enterText(numberIn('time_minute'), '30');
    await tapText(tester, 'OK');

    expect(find.textContaining('1:30 PM'), findsOneWidget);
    expect(submitEnabled(tester), isTrue,
        reason: 'the selected 13:30 capture is within the grant');
    await tapFinder(tester, submitButton());
    expect(
        posts.single['capturedAt'],
        DateTime(captureDay.year, captureDay.month, captureDay.day, 13, 30)
            .toUtc()
            .toIso8601String());
    await unmount(tester);
  });

  testWidgets('cancelling time selection keeps the existing capture value',
      (tester) async {
    final today = DateTime.now();
    final captureDay = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 1));
    priorCapturedAt =
        DateTime(captureDay.year, captureDay.month, captureDay.day, 10, 30)
            .toUtc()
            .toIso8601String();
    candidateDigestNow = sha(fullBytes);
    await mount(tester, candidate(withLightweight: false));
    final originalDateText =
        MaterialLocalizations.of(tester.element(find.byType(Scaffold)))
            .formatMediumDate(captureDay);
    expect(find.textContaining(originalDateText), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey('spatial-review-date')));
    final todayCell = find.descendant(
        of: find.byType(KubusDateWindow), matching: find.text('${today.day}'));
    await tapFinder(tester, todayCell.last);
    await tapText(tester, 'OK');
    await tapText(tester, 'Cancel');

    expect(find.textContaining(originalDateText), findsOneWidget);
    expect(find.textContaining('10:30 AM'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a grant with missing rights cannot open submission form',
      (tester) async {
    missingGrantPermissions = <dynamic>['ipfs'];
    await mount(tester, candidate());

    expect(
        find.text('An active permission record is required before submission.'),
        findsOneWidget);
    expect(find.text('Private rights summary'), findsNothing);
    // R62.3 uses the keyed family action when the grant is ready.
    expect(find.byKey(const ValueKey('spatial-review-submit')), findsNothing);
    await unmount(tester);
  });

  testWidgets('a revoked grant cannot open submission form', (tester) async {
    grantStatus = 'withdrawn';
    await mount(tester, candidate());

    expect(
        find.text('An active permission record is required before submission.'),
        findsOneWidget);
    expect(find.text('Private rights summary'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a narrow public scope cannot open submission form',
      (tester) async {
    requiredScopes = <String, Object>{
      'capture': true,
      'reproduction': true,
      'third_party_processing': true,
      'create_3d': true,
      'public_display': true,
      'public_distribution': true,
      'decentralized_replication': true,
      'download_export': false,
      'commercial_reuse': false,
    };
    await mount(tester, candidate());

    expect(
        find.text('An active permission record is required before submission.'),
        findsOneWidget);
    expect(find.text('Private rights summary'), findsNothing);
    await unmount(tester);
  });

  testWidgets(
      'submit stays disabled until both variants are opened, and says why',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate());
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text(whyLine), findsOneWidget);
    expect(find.text(variantsLine), findsOneWidget);

    await tapText(tester, 'Open private preview');
    // A desktop device opens the full file on its own. Both sizes stay on the
    // control, with the explanation under it.
    expect(find.text('loaded 64'), findsOneWidget);
    // R62.2 exposes the selected candidate on the family choice control.
    expect(selectedVariant(tester), 'full');
    expect(find.text(explainerLine), findsOneWidget);
    expect(submitEnabled(tester), isFalse);
    expect(find.text(whyLine), findsOneWidget);

    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    expect(find.text(whyLine), findsNothing);
    await unmount(tester);
  });

  testWidgets('a token refresh for the same account keeps the review open',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting(store: AuthCredentialStore(web: true));
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget);

    // A same-account refresh commits a new session epoch mid-review. The
    // review still belongs to the same account, so it must keep working.
    await tester.runAsync(() => api.setAuthToken(
          AccountSessionFixture.jwt(
              accountId: 'review-owner', email: 'owner@example.test'),
        ));
    await settle(tester);
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  // The screen is built while another account's sign-in is being stored: the
  // artist's session has ended and the commit target is the other account.
  // Nothing may be read for the other account, and the review is read once the
  // artist's session is stored again. Before the fix the review was never read, and
  // the screen stayed without its details.
  testWidgets(
      'a review built during another account\'s switch reads its details once the owner signs in again',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    installEmptySecureStorage();
    const other = 'someone-else';
    final otherToken = AccountSessionFixture.jwt(
        accountId: other, email: 'other@example.test');
    final store = HeldSessionCredentialStore(otherToken);
    api.resetCredentialStoreForTesting(store: store);
    unawaited(api.setAuthToken(otherToken).then((_) {}, onError: (_) {}));
    for (var i = 0; i < 500 && !store.entered.isCompleted; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(store.entered.isCompleted, isTrue,
        reason: "the other account's credential reaches the store");
    expect(api.pendingAuthAccountKey, other,
        reason: 'the precondition: the other account is the commit target');
    expect(api.authAccountKey, isEmpty,
        reason: "another account's sign-in ends the owner's session first");

    await mount(tester, candidate(), accountKey: 'review-owner');
    expect(detailReads, 0, reason: 'no review is read for another account');
    expect(find.text('Mural'), findsNothing,
        reason: 'the review is not shown during the switch');

    var restored = false;
    unawaited(api
        .setAuthToken(AccountSessionFixture.jwt(
            accountId: 'review-owner', email: 'owner@example.test'))
        .then((_) => restored = true, onError: (_) {}));
    await settle(tester);
    expect(detailReads, 0,
        reason: 'nothing is read before a session is stored');

    store.release.complete();
    for (var i = 0; i < 500 && !restored; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(restored, isTrue,
        reason: 'the owner is stored once the held save has returned');
    await settle(tester);
    expect(detailReads, 1,
        reason: 'the owner signed in again: the review is read');
    expect(find.text('Mural'), findsOneWidget,
        reason: 'and its details are shown');
    await unmount(tester);
  });

  // The preview is the account's own reconstruction. An announced switch to
  // another account must take it off the screen, not only refuse new requests.
  // The review is bound to the account of the screen that opened it, not to
  // whoever holds the session when its route is built. A route opened for one
  // account and built after the session has moved to another must show none of
  // the candidate, and read nothing for the account that holds the session.
  testWidgets(
      'a review opened for another account shows nothing of the candidate and reads nothing',
      (tester) async {
    final draft = candidate();
    await mount(tester, draft, accountKey: 'someone-else');
    expect(find.text(draft.fileName), findsNothing,
        reason: 'the candidate is not shown to the signed-in account');
    expect(detailReads, 0, reason: 'no review is read for the other account');
    expect(previews, isEmpty);
    await unmount(tester);
  });

  testWidgets('an announced account switch removes the preview from the screen',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget,
        reason: 'the precondition: the preview is on screen');

    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: 'someone-else', email: 'other@example.test'));
    AccountIdentity.notifyListenersChanged();
    await settle(tester);
    expect(find.text('loaded 64'), findsNothing,
        reason: 'the previous account\'s preview is not shown');
    expect(find.text(explainerLine), findsNothing);
    expect(submitButton(), findsNothing);
    await unmount(tester);
  });

  // The backend took the submission, so the screen leaves even though the
  // account changed while the answer was on its way.
  testWidgets(
      'a submission the backend accepted leaves the screen after a switch',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    final gate = Completer<void>();
    holdSubmission = gate;
    await mountPushed(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);

    await tapText(tester, 'Submit for review');
    await tester.runAsync(() async {
      for (var i = 0; i < 300 && posts.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(posts, isNotEmpty, reason: 'the submission was sent');
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(
        accountId: 'someone-else', email: 'other@example.test'));
    AccountIdentity.notifyListenersChanged();
    gate.complete();
    await settle(tester);
    await tester.pumpAndSettle();
    expect(find.byType(ArtworkSpatialReviewScreen), findsNothing,
        reason: 'the submission is done, so the screen is left');
    expect(find.text('open variants'), findsOneWidget);
    await unmount(tester);
  });

  // The backend refuses a submission that does not name both variants as
  // reviewed. The artist is told to open both again, and the variants opened
  // before the refusal stop counting, so the same submit is not sent unchanged.
  testWidgets('a submission refused for its variants says to open both again',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    refuseSubmission = true;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);

    await tapText(tester, 'Submit for review');
    await tester.runAsync(() async {
      for (var i = 0; i < 300 && posts.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await settle(tester);
    expect(posts, hasLength(1), reason: 'the submission was sent once');
    expect(
        find.text(
            'The review was not sent. Open both previews, full quality and lightweight, then submit again.'),
        findsOneWidget);
    expect(
        find.text(
            'Open both previews, full quality and lightweight, before you submit.'),
        findsOneWidget,
        reason: 'the gate says what is missing');
    expect(submitEnabled(tester), isFalse,
        reason: 'the variants opened before the refusal no longer count');

    // Opening both again, the way the artist would, enables the submit.
    await tapText(tester, 'Full quality (64 B)');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  testWidgets('a constrained device must open the full variant before submit',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');

    // The lightweight file opens first on a constrained device. The full file
    // keeps its explanation that it is the larger download.
    expect(find.text('loaded 16'), findsOneWidget);
    expect(selectedVariant(tester), 'lightweight');
    expect(
        find.byTooltip('Load the full-quality model. It is a larger download.'),
        findsOneWidget);
    // The tooltip shows only on hover or long press. A screen reader hears the
    // same sentence in the accessible label of the full option.
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(
        find.bySemanticsLabel(
            RegExp('Load the full-quality model. It is a larger download.')),
        findsOneWidget);
    semantics.dispose();
    expect(submitEnabled(tester), isFalse);

    await tapText(tester, 'Full quality (64 B)');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  testWidgets('only a current renderer acknowledgement counts a variant',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    final results = <ValueChanged<bool>>[];
    heldAcknowledgements = results;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(results, hasLength(1));

    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(results, hasLength(2));
    expect(submitEnabled(tester), isFalse,
        reason: 'downloading both variants does not count as viewing them');

    results[0](true);
    results[1](true);
    await tester.pump();
    expect(submitEnabled(tester), isFalse,
        reason: 'the full variant acknowledgement came from an obsolete view');

    await tapText(tester, 'Full quality (64 B)');
    expect(results, hasLength(3));
    results[2](false);
    await tester.pump();
    expect(find.text('This did not load.'), findsOneWidget);
    expect(submitEnabled(tester), isFalse);

    heldAcknowledgements = null;
    await tapText(tester, 'Full quality (64 B)');
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  testWidgets('bytes that fail the digest check do not count as opened',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    sendOtherLightBytes = true;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');

    expect(find.text('viewer failed'), findsOneWidget);
    await tapText(tester, 'Full quality (64 B)');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isFalse);

    sendOtherLightBytes = false;
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  // On a desktop device the full variant is shown first, and its answer is
  // held. The artist moves to the lightweight variant, which verifies and is
  // shown. Then the full bytes arrive and verify too. The artist never saw the
  // full variant, so it is not reviewed: the submit stays closed. Nothing on
  // the form rebuilds after the late answer, so the gate is read again once the
  // preview is closed and reopened.
  testWidgets(
      'a late success of the variant that is no longer shown does not count as opened',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    holdFull = Completer<void>();
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);

    holdFull!.complete();
    await settle(tester);
    await tapText(tester, 'Close preview');
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(submitEnabled(tester), isFalse);
    expect(find.text(whyLine), findsOneWidget);

    // Looking at the full variant now counts it, and the gate opens.
    await tapText(tester, 'Full quality (64 B)');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  // The same rule for a failure: the full variant's late failure is not shown,
  // and it does not block the submit once the artist opens that variant.
  testWidgets(
      'a late failure of the variant that is no longer shown is not shown on screen',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    holdFull = Completer<void>();
    failFull = true;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(find.text('loaded 16'), findsOneWidget);

    holdFull!.complete();
    await settle(tester);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.text('loaded 16'), findsOneWidget);
    // Only the lightweight variant was opened, so the submit stays closed.
    expect(submitEnabled(tester), isFalse);

    failFull = false;
    await tapText(tester, 'Full quality (64 B)');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  testWidgets('a failed variant can be retried from its own option',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(nativeMobile: true);
    failPreview = true;
    await mount(tester, candidate());
    await tapText(tester, 'Open private preview');

    expect(find.text('viewer failed'), findsOneWidget);
    expect(find.text('This did not load.'), findsOneWidget);

    // The transport retries a failed request on its own, so count only the
    // requests the retry tap adds.
    final failedRequests = previews.length;
    failPreview = false;
    // Tapping the variant already on screen asks for its bytes again.
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(previews.length, greaterThan(failedRequests));
    expect(previews.last.queryParameters['variant'], 'lightweight');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(find.text('This did not load.'), findsNothing);
    await unmount(tester);
  });

  // The refused submission cleared the count of the variant on screen too. The
  // artist must be able to count it again by tapping it, not only by switching
  // away and back.
  testWidgets(
      'after a refusal, the variant on screen counts again when it is tapped',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    refuseSubmission = true;
    // The backend answers the submission only when the test lets it, so the
    // refusal lands after the screen has settled on its send.
    final gate = Completer<void>();
    holdSubmission = gate;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);

    // Sending rebuilds the viewer, which fetches the variant on screen again
    // and counts it. The refusal comes after that and clears the counts.
    await tapText(tester, 'Submit for review');
    await untilPosted(tester);
    await settle(tester);
    gate.complete();
    await settle(tester);
    expect(submitEnabled(tester), isFalse);

    final before = previews.length;
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(previews.length, greaterThan(before),
        reason: 'the variant on screen is fetched and counted again');
    expect(find.text('loaded 16'), findsOneWidget);
    expect(submitEnabled(tester), isFalse,
        reason: 'the full variant is not opened yet');

    await tapText(tester, 'Full quality (64 B)');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await unmount(tester);
  });

  // The backend accepted the submission, and the screen could not read the
  // review again. The form was built from the read before the submission, so it
  // must not stay open for a second submit.
  testWidgets(
      'a failed reread after an accepted submission takes the form away',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    failReadsAfterPost = true;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);

    await tapText(tester, 'Submit for review');
    await untilPosted(tester);
    await settle(tester);
    expect(posts, hasLength(1));
    expect(find.text('This did not load.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(submitButton(), findsNothing,
        reason: 'the submit of the read before the submission is not offered');
    await unmount(tester);
  });

  // While the submission is sent its fields are read-only: an edit would not
  // be in the request, and it would be lost once the backend accepts it.
  testWidgets('the submission fields are read-only while it is sent',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    final gate = Completer<void>();
    holdSubmission = gate;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(fieldReadOnly(tester, 'Private rights summary'), isFalse,
        reason: 'the precondition: the fields are editable before a submit');

    await tapText(tester, 'Submit for review');
    await untilPosted(tester);
    await settle(tester);
    expect(fieldReadOnly(tester, 'Public capture credit (optional)'), isTrue);
    expect(fieldReadOnly(tester, 'Private rights summary'), isTrue);
    expect(
        fieldReadOnly(tester, 'Private permission record reference'), isTrue);

    gate.complete();
    await settle(tester);
    await unmount(tester);
  });

  testWidgets(
      'the request names both variants once both were opened and '
      'confirmed', (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate());
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    await completeForm(tester);

    expect(submitEnabled(tester), isTrue);
    expect(find.text(variantsLine), findsOneWidget);
    await tapFinder(tester, submitButton());

    expect(posts, hasLength(1));
    final body = posts.single;
    expect(body['variantsReviewed'], ['full', 'lightweight']);
    expect(body['candidateDigest'], candidateDigest,
        reason: 'the candidate both variants were opened for is named');
    expect(body['markerId'], 'marker-1');
    expect(body['expectedSubmissionId'], 'submission-1');
    expect(body['expectedRevision'], 1);
    await unmount(tester);
  });

  // The backend's digest of a candidate without a companion is its full
  // variant's sha256 alone (contract 36, backend `candidateDigestOf`).
  final fullOnlyDigest = sha(fullBytes);

  testWidgets(
      'a candidate without a lightweight companion requires its full preview and names its digest',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    candidateDigestNow = fullOnlyDigest;
    await mount(tester, candidate(withLightweight: false));

    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text(explainerLine), findsNothing);
    expect(
        find.textContaining('The review covers both variants'), findsNothing);
    await completeForm(tester);

    expect(find.text('Open the preview first.'), findsOneWidget);
    expect(submitEnabled(tester), isFalse,
        reason: 'Ruling Q4 requires the available preview to be opened');
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget);
    expect(submitEnabled(tester), isTrue);
    await tapFinder(tester, submitButton());

    expect(posts, hasLength(1));
    expect(posts.single.containsKey('variantsReviewed'), isFalse);
    expect(posts.single['candidateDigest'], fullOnlyDigest,
        reason: 'the backend refuses a submission that names no candidate');
    expect(find.text(candidateChangedLine), findsNothing);
    await unmount(tester);
  });

  // A candidate without a companion that the Node replaced after the read is
  // refused like any other: nothing is stored, the candidate is read again, and
  // the artist is told it changed.
  testWidgets(
      'a candidate without a companion that changed after it was read is refused',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    candidateDigestNow = fullOnlyDigest;
    await mount(tester, candidate(withLightweight: false));
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 64'), findsOneWidget,
        reason: 'the submission names the full candidate the artist opened');

    currentDraft = draftJson(draftId, changedFullBytes);
    candidateDigestNow = sha(changedFullBytes);
    final readsBefore = detailReads;
    await tapFinder(tester, submitButton());
    await tester.runAsync(() async {
      for (var i = 0; i < 300 && posts.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await settle(tester);

    expect(posts, hasLength(1), reason: 'the submission was sent once');
    expect(posts.single['candidateDigest'], fullOnlyDigest,
        reason: 'it names the candidate that was read, not the one now held');
    expect(detailReads, greaterThan(readsBefore),
        reason: 'the candidate is read again after the refusal');
    expect(metadataReads, 1, reason: 'read the current prepared draft');
    expect(find.text(candidateChangedLine), findsOneWidget);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 96'), findsOneWidget);
    expect(submitEnabled(tester), isFalse,
        reason: 'confirmation belongs to the previous candidate');
    // R62.3 retains both decisions on the family square rows.
    await tapFinder(
        tester, find.byKey(const ValueKey('spatial-review-rights-check')));
    await tapFinder(
        tester, find.byKey(const ValueKey('spatial-review-processing-check')));
    expect(submitEnabled(tester), isTrue);
    await tapFinder(tester, submitButton());
    expect(posts, hasLength(2));
    expect(posts.last['candidateDigest'], sha(changedFullBytes));
    await unmount(tester);
  });

  // A candidate read that names no digest gives the submission nothing to name,
  // so it is not sent, even without a companion.
  testWidgets(
      'a candidate without a companion that names no digest is not submitted',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    omitCandidateDigest = true;
    await mount(tester, candidate(withLightweight: false));
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse,
        reason: 'the submit stays closed without a digest to name');
    await tapFinder(tester, submitButton());
    expect(posts, isEmpty);
    await unmount(tester);
  });

  // The submission names the candidate both variants were opened for. The Node
  // replaces the candidate under the same draft id after that: the backend refuses
  // the submission, the opened marks go, the candidate is read again, and the
  // artist is told to open both versions again (contract 36).
  testWidgets(
      'a candidate that changed after both variants were opened is refused, and the artist is told to open both again',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    await mount(tester, candidate(), reconstructionId: 'attempt-1');
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');
    expect(submitEnabled(tester), isTrue);

    currentDraft = {
      ...draftJson(draftId, changedFullBytes),
      'lightweight': draftJson('$draftId-light', changedLightBytes),
    };
    // The metadata read sees the full model just before its companion is ready.
    staleDraftRead = draftJson(draftId, changedFullBytes);
    candidateDigestNow = changedCandidateDigest;
    final readsBefore = detailReads;
    await tapText(tester, 'Submit for review');
    await tester.runAsync(() async {
      for (var i = 0; i < 300 && posts.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await settle(tester);

    expect(posts, hasLength(1), reason: 'the submission was sent once');
    expect(posts.single['candidateDigest'], candidateDigest,
        reason: 'it names the candidate that was opened, not the one now held');
    expect(detailReads, greaterThan(readsBefore),
        reason: 'the candidate is read again after the refusal');
    expect(find.text(candidateChangedLine), findsOneWidget);
    expect(metadataReads, 1);
    expect(submitButton(), findsNothing,
        reason: 'the draft and details reads did not agree on the candidate');
    await tapText(tester, 'Retry');
    expect(metadataReads, 2, reason: 'read current reconstruction metadata');
    expect(find.text(whyLine), findsOneWidget,
        reason: 'both variants must be opened again');
    expect(submitEnabled(tester), isFalse,
        reason: 'the marks of the earlier candidate do not count');
    expect(find.text('Close preview'), findsNothing);
    expect(find.text('Lightweight preview (16 B)'), findsNothing);
    await tapText(tester, 'Open private preview');
    expect(find.text('loaded 96'), findsOneWidget);
    expect(submitEnabled(tester), isFalse);
    await tapText(tester, 'Lightweight preview (20 B)');
    expect(find.text('loaded 20'), findsOneWidget);
    expect(submitEnabled(tester), isFalse,
        reason:
            'both previews are open, but the new candidate is not confirmed');
    // R62.3 retains both decisions on the family square rows.
    await tapFinder(
        tester, find.byKey(const ValueKey('spatial-review-rights-check')));
    await tapFinder(
        tester, find.byKey(const ValueKey('spatial-review-processing-check')));
    expect(submitEnabled(tester), isTrue);
    await tapFinder(tester, submitButton());
    expect(posts, hasLength(2));
    expect(posts.last['candidateDigest'], changedCandidateDigest);
    await unmount(tester);
  });

  // A candidate read that names no digest gives the opened variants nothing to be
  // bound to. The bytes still show, but they do not count, so the submit stays
  // closed however both are opened.
  testWidgets(
      'a candidate read that names no digest does not count the variants as opened',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    omitCandidateDigest = true;
    await mount(tester, candidate());
    await completeForm(tester);
    await tapText(tester, 'Open private preview');
    await tapText(tester, 'Lightweight preview (16 B)');

    expect(find.text('loaded 16'), findsOneWidget,
        reason: 'the bytes still show, they just do not count');
    expect(submitEnabled(tester), isFalse);
    expect(find.text(whyLine), findsOneWidget);
    expect(posts, isEmpty);
    await unmount(tester);
  });

  testWidgets('refresh status preserves edited marker, date, and credit',
      (tester) async {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440, deviceMemoryGb: 8);
    reviewMarkers = <Map<String, dynamic>>[
      {'id': 'marker-1', 'name': 'Wall'},
      {'id': 'marker-2', 'name': 'Ground'}
    ];
    await mount(tester, candidate());

    // R62.2 replaces the marker dropdown with square choices.
    await tapText(tester, 'Ground');
    // The calendar opens on the month of the capture, which was yesterday.
    final captured = DateTime.now().subtract(const Duration(days: 1));
    final chosen =
        DateTime(captured.year, captured.month, captured.day == 1 ? 2 : 1);
    await tapFinder(tester, find.byKey(const ValueKey('spatial-review-date')));
    final cell = find.descendant(
        of: find.byType(KubusDateWindow), matching: find.text('${chosen.day}'));
    await tapFinder(tester, cell.last);
    await tapText(tester, 'OK');
    await tapText(tester, 'OK');
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final credit =
        tester.widget<TextFormField>(fieldNamed(l10n.spatialReviewAttribution));
    await tester.enterText(find.byWidget(credit), 'Edited credit');
    await tester.pump();

    await tapText(tester, 'Refresh status');

    expect(find.text('Ground'), findsOneWidget);
    expect(
        find.textContaining(
            MaterialLocalizations.of(tester.element(find.byType(Scaffold)))
                .formatMediumDate(chosen)),
        findsOneWidget);
    final refreshedCredit =
        tester.widget<TextFormField>(fieldNamed(l10n.spatialReviewAttribution));
    expect(refreshedCredit.controller!.text, 'Edited credit');
    await unmount(tester);
  });

  testWidgets('submit names the first missing marker or capture date',
      (tester) async {
    reviewMarkers = <Map<String, dynamic>>[];
    priorMarkerId = null;
    omitCaptureDate = true;
    await mount(tester, candidate());
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('This work has no marker yet. Add one on the map first.'),
        findsOneWidget);
    await unmount(tester);
  });

  testWidgets('submit explains that the marker must be chosen', (tester) async {
    priorMarkerId = null;
    reviewMarkers = <Map<String, dynamic>>[
      {'id': 'marker-1', 'name': 'Wall'},
      {'id': 'marker-2', 'name': 'Ground'}
    ];
    await mount(tester, candidate());
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('Choose the marker.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('submit explains a missing capture date', (tester) async {
    omitCaptureDate = true;
    await mount(tester, candidate());
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('Set the capture date.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('submit explains that the confirmation is missing',
      (tester) async {
    await mount(tester, candidate());
    await completeForm(tester, confirmRights: false);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('Tick the confirmation.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('submit explains a capture date outside the permission period',
      (tester) async {
    grantValidFrom = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 5))
        .toIso8601String();
    grantValidUntil =
        DateTime.now().toUtc().add(const Duration(days: 400)).toIso8601String();
    priorCapturedAt = DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 10))
        .toIso8601String();
    await mount(tester, candidate());
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('The capture date is outside the permission period.'),
        findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a single-file candidate must be previewed before submission',
      (tester) async {
    candidateDigestNow = sha(fullBytes);
    await mount(tester, candidate(withLightweight: false));
    await completeForm(tester);

    expect(submitEnabled(tester), isFalse);
    expect(find.text('Open the preview first.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('leaving an edited review asks and keeps the fields on Cancel',
      (tester) async {
    await mountPushed(tester, candidate());
    await completeForm(tester);

    await tapFinder(tester, find.byTooltip('Back'));
    await settle(tester);

    expect(find.text('Leave without saving?'), findsOneWidget);
    await tapText(tester, 'Keep editing');
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final summary =
        tester.widget<TextFormField>(fieldNamed(l10n.spatialReviewEvidence));
    expect(summary.controller!.text, 'Permission on file');
    await unmount(tester);
  });

  testWidgets('withdrawn submission has a withdrawn status', (tester) async {
    priorState = 'withdrawn';
    priorDeliveryState = 'held';
    await mount(tester, candidate());

    expect(find.text('Withdrawn'), findsOneWidget);
    expect(find.text('Publication on hold'), findsNothing);
    await unmount(tester);
  });
}
