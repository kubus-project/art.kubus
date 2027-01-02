import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_drafts_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _wallet = 'WalletDraftSubmit1111111111111111111111111111111';

Uint8List _png1x1() {
  return base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    BackendApiService.disableHttpFailureDiagnosticsForTesting = true;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService().setAuthTokenForTesting('token');
  });

  tearDown(() {
    BackendApiService().setHttpClient(createPlatformHttpClient());
    BackendApiService().setAuthTokenForTesting(null);
    AccountIdentity.resetForTesting();
  });

  test('a draft upload cannot publish after its account changes', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final uploadResponse = Completer<http.Response>();
    final uploadStarted = Completer<void>();
    var createCalls = 0;
    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/upload') {
          if (!uploadStarted.isCompleted) uploadStarted.complete();
          return uploadResponse.future;
        }
        if (request.url.path == '/api/artworks') createCalls += 1;
        return http.Response(
          jsonEncode(
              <String, Object?>{'success': true, 'data': <String, Object?>{}}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    // As in the app: built for a visitor, who then signs in.
    final provider = ArtworkDraftsProvider();
    addTearDown(provider.dispose);
    AccountIdentity.setAccountKey('account-a');
    final draftId = provider.createDraft();
    provider.updateBasics(
        draftId: draftId, title: 'Title', description: 'Text');
    provider.setCover(
        draftId: draftId, bytes: _png1x1(), fileName: 'cover.png');

    final submit = provider.submitDraft(
      draftId: draftId,
      walletAddress: _wallet,
      l10n: l10n,
    );
    await uploadStarted.future;
    AccountIdentity.setAccountKey('account-b');
    AccountIdentity.notifyListenersChanged();
    uploadResponse.complete(http.Response(
      jsonEncode(<String, Object?>{
        'success': true,
        'data': <String, Object?>{'relativeUrl': '/uploads/cover.png'},
      }),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    ));

    expect(await submit, isNull);
    expect(provider.getDraft(draftId), isNull);
    expect(createCalls, 0);
  });

  test(
      'drafts outlive sign-in, a wallet link and an expired session, and go '
      'when another person takes over', () {
    final provider = ArtworkDraftsProvider();
    addTearDown(provider.dispose);
    final draftId = provider.createDraft();

    AccountIdentity.setAccountKey('account-a');
    expect(provider.getDraft(draftId), isNotNull);
    // A first wallet on the same account announces a change too.
    AccountIdentity.notifyListenersChanged();
    expect(provider.getDraft(draftId), isNotNull);

    provider.updateBasics(draftId: draftId, title: 'Morning wall');
    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    AccountIdentity.setAccountKey('account-a');
    expect(provider.getDraft(draftId)?.title, 'Morning wall');

    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    final visitorDraft = provider.createDraft();
    AccountIdentity.setAccountKey('account-b');
    expect(provider.getDraft(draftId), isNull);
    expect(provider.getDraft(visitorDraft), isNotNull,
        reason: 'written signed out, by the person who then signs in');
  });

  test('submitDraft keeps publish failed UX when artwork creation throws',
      () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    var uploadCalls = 0;
    var createCalls = 0;

    BackendApiService().setHttpClient(
      MockClient((request) async {
        if (request.url.path == '/api/upload') {
          uploadCalls += 1;
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{
                'relativeUrl': '/uploads/artworks/cover.png',
              },
            }),
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }

        if (request.url.path == '/api/artworks') {
          createCalls += 1;
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': 'write failed',
            }),
            422,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }

        return http.Response('unexpected ${request.url.path}', 500);
      }),
    );

    final provider = ArtworkDraftsProvider();
    final draftId = provider.createDraft();
    provider.updateBasics(
      draftId: draftId,
      title: 'Draft title',
      description: 'Draft description',
    );
    provider.setCover(
      draftId: draftId,
      bytes: _png1x1(),
      fileName: 'cover.png',
    );

    final artwork = await provider.submitDraft(
      draftId: draftId,
      walletAddress: _wallet,
      l10n: l10n,
    );

    final draft = provider.getDraft(draftId);
    expect(artwork, isNull);
    expect(uploadCalls, 1);
    expect(createCalls, 1);
    expect(draft?.isSubmitting, isFalse);
    expect(draft?.submitError, l10n.artworkDraftPublishFailed);
  });

  group('authorship on submit', () {
    // Submits a minimal draft and returns the JSON body sent to POST
    // /api/artworks, so the request is what is asserted, not a mock.
    Future<Map<String, dynamic>> submitWith(
      void Function(ArtworkDraftsProvider provider, String draftId) arrange, {
      String wallet = _wallet,
      List<String>? uploadPaths,
    }) async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      Map<String, dynamic>? sent;
      BackendApiService().setHttpClient(
        MockClient((request) async {
          if (request.url.path == '/api/upload') {
            uploadPaths?.add(request.url.path);
            return http.Response(
              jsonEncode(<String, Object?>{
                'success': true,
                'data': <String, Object?>{
                  'relativeUrl': '/uploads/artworks/cover.png',
                },
              }),
              200,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            );
          }
          if (request.url.path == '/api/artworks') {
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode(<String, Object?>{
                'success': false,
                'error': 'stop here',
              }),
              422,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            );
          }
          return http.Response('unexpected ${request.url.path}', 500);
        }),
      );
      final provider = ArtworkDraftsProvider();
      final draftId = provider.createDraft();
      provider.updateBasics(
        draftId: draftId,
        title: 'Draft title',
        description: 'Draft description',
      );
      provider.setCover(
        draftId: draftId,
        bytes: _png1x1(),
        fileName: 'cover.png',
      );
      arrange(provider, draftId);
      await provider.submitDraft(
        draftId: draftId,
        walletAddress: wallet,
        l10n: l10n,
      );
      expect(sent, isNotNull, reason: 'the create request must be sent');
      return sent!;
    }

    test('a walletless account publishes under its session, no wallet field',
        () async {
      final body = await submitWith(
        (p, id) => p.updateBasics(
          draftId: id,
          artistName: 'Damjan Stevovic',
          authoredBySelf: true,
        ),
        wallet: '',
      );
      expect(body['title'], 'Draft title');
      expect(body['authoredBySelf'], isTrue);
      expect(body.containsKey('walletAddress'), isFalse);
    });

    test('an explicit artist is sent', () async {
      final body = await submitWith((p, id) =>
          p.updateBasics(draftId: id, artistName: 'Francesco Robba'));
      expect(body['artistName'], 'Francesco Robba');
    });

    test('surrounding whitespace is trimmed', () async {
      final body = await submitWith((p, id) =>
          p.updateBasics(draftId: id, artistName: '  Francesco Robba  '));
      expect(body['artistName'], 'Francesco Robba');
    });

    test('a blank artist sends no author at all', () async {
      for (final blank in <String?>[null, '', '   ']) {
        final body = await submitWith((p, id) {
          if (blank != null) p.updateBasics(draftId: id, artistName: blank);
        });
        expect(body.containsKey('artistName'), isFalse,
            reason: 'blank ${blank == null ? 'untouched' : "'$blank'"}');
        // The uploader is a separate role and is never offered as the artist.
        expect(jsonEncode(body), isNot(contains('Uploader Person')));
      }
    });

    test('I am the creator sends the bare flag and never an account id',
        () async {
      final body = await submitWith((p, id) => p.updateBasics(
            draftId: id,
            artistName: 'Uploader Person',
            authoredBySelf: true,
          ));
      expect(body['authoredBySelf'], isTrue);
      expect(body['artistName'], 'Uploader Person');
      for (final key in body.keys) {
        expect(key.toLowerCase(), isNot(contains('authorprofile')));
        expect(key.toLowerCase(), isNot(contains('userid')));
        expect(key.toLowerCase(), isNot(contains('profileid')));
      }
    });

    test('an unticked draft sends no authoredBySelf entry', () async {
      final body = await submitWith((p, id) =>
          p.updateBasics(draftId: id, artistName: 'Recorded Artist'));
      expect(body.containsKey('authoredBySelf'), isFalse);
    });

    test('uploader and artist stay separate roles', () async {
      final body = await submitWith((p, id) =>
          p.updateBasics(draftId: id, artistName: 'Recorded Artist'));
      expect(body['artistName'], 'Recorded Artist');
      // The uploading account is carried by the wallet, never by artistName.
      expect(body['walletAddress'], _wallet);
      expect(body['artistName'], isNot(_wallet));
    });

    test('a previous reward-bearing draft cannot send a store reward',
        () async {
      final uploadPaths = <String>[];
      final body = await submitWith(
        (p, id) {
          p.updateOptionalFeatures(
            draftId: id,
            poapMode: ArtworkPoapMode.kubusPoap,
            poapRewardAmount: 24,
            poapEventId: 'legacy-reward-event',
            poapClaimUrl: 'https://rewards.example.test/legacy',
            poapTitle: 'Legacy reward title',
            poapDescription: 'Legacy reward description',
            poapClaimDurationDays: 30,
          );
          p.setPoapImage(
            draftId: id,
            bytes: _png1x1(),
            fileName: 'legacy-reward.png',
          );
        },
        uploadPaths: uploadPaths,
      );

      if (AppConfig.web3Enabled) {
        expect(body['poapMode'], 'KUBUS_POAP');
        expect(body['poapRewardAmount'], 24);
        expect(body['poapTitle'], 'Legacy reward title');
        // The claim window opens when the draft is sent and stays 30 days.
        final from = DateTime.parse(body['poapValidFrom'] as String);
        expect(DateTime.now().toUtc().difference(from).inMinutes, 0);
        final to = DateTime.parse(body['poapValidTo'] as String);
        expect(to.difference(from).inDays, 30);
        expect(uploadPaths, <String>['/api/upload', '/api/upload']);
      } else {
        expect(
          body.keys.where((key) => key.toLowerCase().contains('poap')),
          isEmpty,
        );
        expect(uploadPaths, <String>['/api/upload']);
      }
    });

    test('a store build does not request token fee estimates', () async {
      final actions = <String>[];
      BackendApiService().setHttpClient(
        MockClient((request) async {
          if (request.url.path == '/api/fees/estimate') {
            actions.add(request.url.queryParameters['action'] ?? '');
          }
          return http.Response(
            jsonEncode(<String, Object?>{
              'success': true,
              'data': <String, Object?>{'minCost': 1, 'maxCost': 2},
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json',
            },
          );
        }),
      );

      final provider = ArtworkDraftsProvider();
      await provider.estimatePoapFees(ArtworkPoapMode.kubusPoap);
      await provider.estimatePoapFees(ArtworkPoapMode.existingPoap);

      if (AppConfig.web3Enabled) {
        expect(actions, <String>['kubus_poap_create', 'poap_claim']);
      } else {
        expect(actions, isEmpty);
      }
    });

    test('existing attendance records remain usable without a store reward',
        () async {
      final body = await submitWith((p, id) => p.updateOptionalFeatures(
            draftId: id,
            poapMode: ArtworkPoapMode.existingPoap,
            poapEventId: 'existing-attendance-event',
            poapClaimUrl: 'https://records.example.test/attendance/1',
          ));

      expect(body['poapMode'], 'EXISTING_POAP');
      expect(body['poapEventId'], 'existing-attendance-event');
      expect(body['poapClaimUrl'], 'https://records.example.test/attendance/1');
      if (!AppConfig.web3Enabled) {
        expect(body.containsKey('poapRewardAmount'), isFalse);
      }
    });
  });

  group('draft state', () {
    test('a new draft starts with a blank author, never prefilled', () {
      final provider = ArtworkDraftsProvider();
      final draft = provider.getDraft(provider.createDraft())!;
      expect(draft.artistName, isEmpty);
    });

    test('the author survives unrelated draft updates and step changes', () {
      final provider = ArtworkDraftsProvider();
      final id = provider.createDraft();
      provider.updateBasics(draftId: id, artistName: 'Francesco Robba');
      provider.updateBasics(draftId: id, title: 'T', category: 'Sculpture');
      provider.updateLocation(draftId: id, enabled: false);
      provider.setStep(id, 2);
      provider.setStep(id, 0);
      expect(provider.getDraft(id)!.artistName, 'Francesco Robba');
    });
  });
}
