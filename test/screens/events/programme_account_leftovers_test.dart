// What one account left behind on an open event or exhibition page: a held
// scroll position, a scan proof and an open dialog.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/programme_session_server.dart';

var _sequence = 0;
const _marker = 'marker-1';

class _Page {
  _Page(this.id, this.profile, this.l10n, this.attendance);
  final String id;
  final ProfileProvider profile;
  final AppLocalizations l10n;
  final AttendanceProvider attendance;
}

UserProfile _user(String id, {String name = 'Reader'}) => UserProfile.fromJson(
    {'id': 'profile-$id', 'userId': id, 'displayName': name});

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<_Page> _open(
  WidgetTester tester,
  String kind,
  ProgrammeSessionServer server, {
  Size size = const Size(390, 844),
  bool scanned = false,
}) async {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  SharedPreferences.setMockInitialValues(<String, Object>{});
  server.install();
  addTearDown(() {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
  final id = 'left-${++_sequence}';
  final profile = ProfileProvider();
  AccountSessionFixture.start(accountId: programmeOwner);
  profile.setCurrentUser(_user(programmeOwner));
  final attendance = AttendanceProvider()
    ..bindAuthContext(identityOwner: profile, walletAddress: null);
  final onError = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: kind == 'event'
        ? EventDetailScreen(eventId: id)
        : ExhibitionDetailScreen(
            exhibitionId: id,
            attendanceMarkerId: scanned ? _marker : null,
            handoffToken: scanned ? 'handoff-token-0123456789' : null,
          ),
    profileProvider: profile,
    size: size,
    extraProviders: [
      ChangeNotifierProvider<AttendanceProvider>.value(value: attendance),
    ],
  );
  FlutterError.onError = onError;
  final element = tester.element(find.byType(Scaffold).first);
  await _settle(tester);
  return _Page(id, profile, AppLocalizations.of(element)!, attendance);
}

void _switchTo(_Page page, String id) {
  AccountSessionFixture.start(accountId: id);
  unawaited(AccountIdentity.notifyChanged());
  page.profile.setCurrentUser(_user(id));
}

ScrollPosition _scroll(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Future<void> _refresh(WidgetTester tester, String kind, _Page page) async {
  await tester.tap(find.byTooltip(
      kind == 'event' ? page.l10n.commonMore : page.l10n.commonActions));
  await _settle(tester);
  await tester.tap(find.text(kind == 'event'
      ? page.l10n.commonRefresh
      : page.l10n.exhibitionDetailRefreshTooltip));
  await _settle(tester);
}

http.Response _json(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

/// The badge and the two proof routes of a scanned exhibition.
class _Scan {
  final proofs = <String?>[];
  final claims = <String?>[];
  final challenges = <String?>[];

  http.Response? answer(http.Request request, String? reader) {
    final path = request.url.path;
    if (path.endsWith('/poap')) {
      return _json({
        'poap': {'id': 'badge', 'code': 'badge', 'title': 'Badge'},
        'claimed': false,
        'eligibility': {'canClaim': true},
      });
    }
    if (path == '/api/attestations/scan-proofs') {
      proofs.add(reader);
      return _json({'claimProofToken': 'proof-of-$reader'});
    }
    if (path.endsWith('/poap/claim')) {
      claims.add((jsonDecode(request.body)
          as Map<String, dynamic>)['claimProofToken'] as String?);
      return _json({
        'poap': {'id': 'badge', 'code': 'badge', 'title': 'Badge'},
        'claimed': false,
        'eligibility': {'canClaim': true},
      });
    }
    if (path.endsWith('/attendance/challenge')) {
      challenges.add(reader);
      return _json({'alreadyAttended': false});
    }
    return null;
  }
}

Future<void> _claim(WidgetTester tester, _Page page) async {
  final button =
      find.text(page.l10n.exhibitionDetailPoapClaimAction, skipOffstage: false);
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await _settle(tester);
}

void _arrive(_Page page) => page.attendance.updateProximity(
      markerId: _marker,
      lat: 46.05,
      lng: 14.5,
      distanceMeters: 2,
      activationRadiusMeters: 50,
      requiresProximity: true,
    );

void main() {
  for (final kind in const ['event', 'exhibition']) {
    testWidgets('$kind page: a failed reload does not move the reader later',
        (tester) async {
      var offline = false;
      final server =
          ProgrammeSessionServer(status: 'published', failsFor: (_) => offline);
      final page =
          await _open(tester, kind, server, size: const Size(390, 480));
      _scroll(tester).jumpTo(150);
      await tester.pump();
      // Another account id without an announcement: the record stays.
      offline = true;
      page.profile.setCurrentUser(_user('account-b'));
      await _settle(tester);
      _scroll(tester).jumpTo(0);
      await _settle(tester);
      offline = false;
      await _refresh(tester, kind, page);
      expect(_scroll(tester).pixels, 0);
    });
  }

  testWidgets('a second account asks for its own scan proof', (tester) async {
    final scan = _Scan();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = scan.answer;
    final page = await _open(tester, 'exhibition', server,
        scanned: true, size: const Size(390, 1800));
    await _claim(tester, page);
    expect(scan.proofs, [programmeOwner]);

    page.profile.setCurrentUser(_user(programmeOwner, name: 'New name'));
    await _settle(tester);
    await _claim(tester, page);
    expect(scan.proofs, [programmeOwner]);

    _switchTo(page, 'account-b');
    await _settle(tester);
    await _claim(tester, page);
    expect(scan.proofs, [programmeOwner, 'account-b']);
    expect(scan.claims.last, 'proof-of-account-b');
  });

  testWidgets('a second account asks for its own attendance challenge',
      (tester) async {
    final scan = _Scan();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = scan.answer;
    final page = await _open(tester, 'exhibition', server,
        scanned: true, size: const Size(390, 1800));
    _arrive(page);
    await _settle(tester);
    expect(scan.challenges, [programmeOwner]);

    _switchTo(page, 'account-b');
    page.attendance
        .bindAuthContext(identityOwner: page.profile, walletAddress: null);
    await _settle(tester);
    _arrive(page);
    await _settle(tester);
    expect(scan.challenges, [programmeOwner, 'account-b']);
  });

  testWidgets('the visit stays offered while the map rests', (tester) async {
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = _Scan().answer;
    final page = await _open(tester, 'exhibition', server,
        scanned: true, size: const Size(390, 1800));
    Future<void> seen(Duration ago) async {
      _arrive(page);
      page.attendance.stateFor(_marker).proximity = AttendanceProximitySnapshot(
        lat: 46.05,
        lng: 14.5,
        distanceMeters: 2,
        activationRadiusMeters: 50,
        requiresProximity: true,
        timestampMs: DateTime.now().subtract(ago).millisecondsSinceEpoch,
        observedAt: DateTime.now().subtract(ago),
        markerPosition: const LatLng(46.05, 14.5),
      );
      page.attendance.notifyListeners();
      await _settle(tester);
    }

    final button = find.text(page.l10n.exhibitionDetailAttendanceConfirmAction,
        skipOffstage: false);
    await seen(const Duration(minutes: 5));
    expect(button, findsOneWidget);
    await seen(const Duration(minutes: 16));
    expect(button, findsNothing);
  });

  testWidgets('the actions sheet closes when the account changes',
      (tester) async {
    final page = await _open(
        tester, 'exhibition', ProgrammeSessionServer(status: 'published'));
    await tester.tap(find.byTooltip(page.l10n.commonActions));
    await _settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    page.profile.setCurrentUser(_user(programmeOwner, name: 'New name'));
    await _settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    _switchTo(page, 'account-b');
    await _settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('event page: the link dialog closes when the account changes',
      (tester) async {
    final server = ProgrammeSessionServer(status: 'published')
      ..mine = 'annex-two';
    final page =
        await _open(tester, 'event', server, size: const Size(390, 1800));
    await tester.tap(find.text(page.l10n.eventDetailLinkExhibition));
    await _settle(tester);
    expect(find.text(page.l10n.selectExhibitionsDialogTitle), findsOneWidget);
    _switchTo(page, 'account-b');
    await _settle(tester);
    expect(find.text(page.l10n.selectExhibitionsDialogTitle), findsNothing);
  });

  testWidgets(
      'exhibition page: the link dialog closes when the account changes',
      (tester) async {
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) => request.url.path == '/api/events'
          ? _json({
              'events': [
                {'id': 'mine', 'title': 'Unlisted talk', 'myRole': 'owner'},
              ],
            })
          : null;
    final page =
        await _open(tester, 'exhibition', server, size: const Size(390, 1800));
    final link = find.text(page.l10n.exhibitionDetailProgramLinkEvent,
        skipOffstage: false);
    await tester.ensureVisible(link);
    await tester.pump();
    await tester.tap(link);
    await _settle(tester);
    expect(find.text(page.l10n.selectEventsDialogTitle), findsOneWidget);
    _switchTo(page, 'account-b');
    await _settle(tester);
    expect(find.text(page.l10n.selectEventsDialogTitle), findsNothing);
  });
}
