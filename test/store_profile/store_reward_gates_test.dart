import 'dart:convert';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/attestation.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/poap_eligibility.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/account_session_fixture.dart';

const _wallet = 'WalletLinkedStoreClaim111111111111111111111111111';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('record-only attendance confirmation remains non-minting', () {
    final confirmation = AttendanceConfirmDto.fromApi(<String, dynamic>{
      'attendanceRecorded': true,
      'subject': <String, dynamic>{'markerId': 'marker-1'},
    });

    expect(confirmation.attendanceRecorded, isTrue);
    expect(confirmation.attestations, hasLength(1));
    final attendance = confirmation.attestations.single;
    expect(attendance.type, AttestationType.attendance);
    expect(attendance.mint.eligible, isFalse);
    expect(attendance.mint.policy, AttestationMintPolicy.none);
    expect(attendance.mint.status, 'not_minted');
  });

  test('claimable event and exhibition badges follow the build gate', () {
    expect(
      PoapEligibility.canClaimReward(claimed: false, eligible: true),
      AppConfig.web3Enabled,
    );
    expect(
      PoapEligibility.canClaimReward(claimed: true, eligible: true),
      isFalse,
    );
    for (final context in [
      PoapEligibilityContext.eventPage,
      PoapEligibilityContext.exhibitionPage,
    ]) {
      final decision = PoapEligibility.decide(
        context: context,
        claimed: false,
        canClaim: true,
        reason: null,
        isSignedIn: true,
      );
      expect(decision.canClaim, AppConfig.web3Enabled, reason: '$context');
    }
  });

  test(
      'linked-wallet event and exhibition claim requests follow the build gate',
      () async {
    AccountSessionFixture.start(
      accountId: 'store-linked-account',
      wallet: _wallet,
    );
    final api = BackendApiService();
    final requestPaths = <String>[];
    api.setHttpClient(
      MockClient((request) async {
        requestPaths.add(request.url.path);
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <String, Object?>{
              'eventId': 'event-1',
              'exhibitionId': 'exhibition-1',
              'claimed': true,
              'canClaim': false,
              'poap': <String, Object?>{
                'id': 'attendance-badge',
                'code': 'attendance-badge',
                'title': 'Attendance record',
                'rewardKub8': 24,
                'rarity': 'common',
                'eventId': 'event-1',
                'exhibitionId': 'exhibition-1',
                'isPoap': true,
              },
            },
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json',
          },
        );
      }),
    );
    final events = EventsProvider(api: api);
    final exhibitions = ExhibitionsProvider(api: api);

    try {
      final eventResult = await events.claimEventPoap('event-1');
      final exhibitionResult =
          await exhibitions.claimExhibitionPoap('exhibition-1');

      expect(eventResult != null, AppConfig.web3Enabled);
      expect(exhibitionResult != null, AppConfig.web3Enabled);
      if (AppConfig.web3Enabled) {
        expect(
          requestPaths,
          <String>[
            '/api/events/event-1/poap/claim',
            '/api/exhibitions/exhibition-1/poap/claim',
          ],
        );
      } else {
        expect(requestPaths, isEmpty);
      }
    } finally {
      events.dispose();
      exhibitions.dispose();
      AccountSessionFixture.end();
      api.setHttpClient(createPlatformHttpClient());
    }
  });
}
