// An account change in the middle of something: a preview, a dialog, a claim,
// a scan proof or a load that was started for the account before.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/attendance_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/programme_session_server.dart';

var _sequence = 0;
const _marker = 'marker-1';

class _Page {
  _Page(this.profile, this.l10n);
  final ProfileProvider profile;
  final AppLocalizations l10n;
}

UserProfile _user(String id) => UserProfile.fromJson(
    {'id': 'profile-$id', 'userId': id, 'displayName': 'Reader'});

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<_Page> _open(
  WidgetTester tester,
  String kind,
  ProgrammeSessionServer server, {
  bool preview = false,
  bool scanned = false,
  String? routeProof,
  bool presented = false,
}) async {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  SharedPreferences.setMockInitialValues(<String, Object>{});
  BackendApiService().resetCredentialStoreForTesting();
  server.install();
  addTearDown(() {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
  final id = 'midway-${++_sequence}';
  final profile = ProfileProvider();
  AccountSessionFixture.start(accountId: programmeOwner);
  profile.setCurrentUser(_user(programmeOwner));
  final attendance = AttendanceProvider()
    ..bindAuthContext(identityOwner: profile, walletAddress: null);
  final onError = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: kind == 'event'
        ? EventDetailScreen(
            eventId: id,
            programmePresentation: presented,
            initialEvent: preview
                ? KubusEvent(id: id, title: 'Unlisted preview', status: 'draft')
                : null,
          )
        : ExhibitionDetailScreen(
            exhibitionId: id,
            initialExhibition: preview
                ? Exhibition(id: id, title: 'Unlisted preview', status: 'draft')
                : null,
            attendanceMarkerId: scanned || routeProof != null ? _marker : null,
            handoffToken: scanned ? 'handoff-token-0123456789' : null,
            claimProofToken: routeProof,
          ),
    profileProvider: profile,
    size: const Size(390, 1800),
    extraProviders: [
      ChangeNotifierProvider<AttendanceProvider>.value(value: attendance),
    ],
  );
  FlutterError.onError = onError;
  final element = tester.element(find.byType(Scaffold).first);
  await _settle(tester);
  return _Page(profile, AppLocalizations.of(element)!);
}

void _switchTo(_Page page, String id) {
  AccountSessionFixture.start(accountId: id);
  unawaited(AccountIdentity.notifyChanged());
  page.profile.setCurrentUser(_user(id));
}

void _signOut(_Page page) {
  AccountSessionFixture.end();
  AccountIdentity.notifyListenersChanged();
  page.profile.signOut();
}

/// Lets a held answer arrive and stops while its toast would still be up.
Future<void> _land(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await _settle(tester);
}

http.Response _json(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

Map<String, dynamic> _badge({required bool claimed}) => {
      'poap': {'id': 'badge', 'code': 'badge', 'title': 'Badge'},
      'claimed': claimed,
      'eligibility': {'canClaim': !claimed},
    };

/// The badge and the two proof routes of a scanned exhibition.
class _Scan {
  final proofs = <String?>[];
  final claims = <String?>[];
  Completer<void>? holdProof;
  Completer<void>? holdClaim;

  FutureOr<http.Response?> answer(http.Request request, String? reader) async {
    final path = request.url.path;
    if (path.endsWith('/poap')) return _json(_badge(claimed: false));
    if (path == '/api/attestations/scan-proofs') {
      proofs.add(reader);
      if (reader == programmeOwner) await holdProof?.future;
      return _json({'claimProofToken': 'proof-of-$reader'});
    }
    if (path.endsWith('/poap/claim')) {
      claims.add((request.body.isEmpty
          ? const <String, dynamic>{}
          : jsonDecode(request.body)
              as Map<String, dynamic>)['claimProofToken'] as String?);
      final held = holdClaim;
      if (held == null) return _json(_badge(claimed: false));
      await held.future;
      return _json(_badge(claimed: true));
    }
    return null;
  }
}

Future<void> _claim(WidgetTester tester, _Page page) => _tap(tester,
    find.text(page.l10n.exhibitionDetailPoapClaimAction, skipOffstage: false));

/// Holds the next write of the reader, so that the account can change under it.
class _HeldWrite {
  final release = Completer<void>();
  bool armed = false;
  int held = 0;

  Future<http.Response?> answer(http.Request request) async {
    if (!armed || request.method == 'GET') return null;
    if (request.url.path.contains('view') ||
        request.url.path.contains('analytics')) {
      return null;
    }
    held++;
    await release.future;
    return _json(<String, dynamic>{});
  }
}

/// Changes the account under the held write and lets the answer land.
Future<void> _landForNext(
    WidgetTester tester, _Page page, _HeldWrite write) async {
  expect(write.held, 1, reason: 'the write was not made');
  _switchTo(page, 'account-b');
  await _settle(tester);
  write.release.complete();
  await _land(tester);
  for (final text in [
    page.l10n.commonSavedToast,
    page.l10n.commonActionFailedToast,
    page.l10n.exhibitionDetailArtworksLinkedToast,
    page.l10n.exhibitionDetailLinkArtworksFailedToast,
  ]) {
    expect(find.text(text), findsNothing, reason: text);
  }
}

Future<void> _pickFirst(WidgetTester tester, _Page page) async {
  await _tap(tester, find.byType(KubusCheckSquare).first);
  await _tap(tester, find.widgetWithText(FilledButton, page.l10n.commonLink));
}

class _FailingShare extends SharePlatform {
  final release = Completer<void>();
  int calls = 0;

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls++;
    await release.future;
    throw StateError('no share target');
  }
}

/// A scanned exhibition the reader is standing at.
Future<(_Page, _Scan)> _openAtTheDoor(WidgetTester tester,
    Future<void>? Function(http.Request, String?) hold) async {
  final scan = _Scan();
  final server = ProgrammeSessionServer(status: 'published')
    ..extra = (request, reader) async {
      await hold(request, reader);
      final path = request.url.path;
      if (path.endsWith('/attendance/challenge')) {
        return _json({
          'markerId': _marker,
          'alreadyAttended': false,
          'challengeToken': 'challenge',
          'expiresAt': DateTime.now()
              .add(const Duration(hours: 1))
              .toUtc()
              .toIso8601String(),
        });
      }
      if (path.endsWith('/attendance/confirm')) {
        return _json({'attendanceRecorded': true, 'viewedAdded': true});
      }
      return scan.answer(request, reader);
    };
  final page = await _open(tester, 'exhibition', server, scanned: true);
  tester
      .element(find.byType(ExhibitionDetailScreen))
      .read<AttendanceProvider>()
      .updateProximity(
          markerId: _marker,
          lat: 46,
          lng: 14,
          distanceMeters: 0,
          activationRadiusMeters: 50,
          requiresProximity: false);
  await _settle(tester);
  return (page, scan);
}

void main() {
  testWidgets('a confirmation that lands after a switch says nothing',
      (tester) async {
    final held = Completer<void>();
    var confirms = 0;
    final (page, scan) = await _openAtTheDoor(tester, (request, reader) {
      if (!request.url.path.endsWith('/attendance/confirm')) return null;
      confirms++;
      return held.future;
    });
    await _tap(
        tester, find.text(page.l10n.exhibitionDetailAttendanceConfirmAction));
    expect(confirms, 1);
    _switchTo(page, 'account-b');
    await _settle(tester);
    held.complete();
    await _land(tester);
    for (final text in [
      page.l10n.exhibitionDetailAttendanceUnableToConfirmToast,
      page.l10n.exhibitionDetailAttendanceConfirmedToast,
    ]) {
      expect(find.text(text), findsNothing, reason: text);
    }
    expect(scan.claims, isEmpty);
  });

  testWidgets('a confirmed visit claims nothing for the next account',
      (tester) async {
    final held = Completer<void>();
    var armed = false;
    var reads = 0;
    final (page, scan) = await _openAtTheDoor(tester, (request, reader) {
      if (!armed ||
          reader != programmeOwner ||
          !request.url.path.endsWith('/poap')) {
        return null;
      }
      reads++;
      return held.future;
    });
    armed = true;
    await _tap(
        tester, find.text(page.l10n.exhibitionDetailAttendanceConfirmAction));
    expect(reads, 1);
    _switchTo(page, 'account-b');
    await _settle(tester);
    held.complete();
    await _settle(tester);
    expect(scan.claims, isEmpty);
  });

  testWidgets('removing a programme event says nothing to the next account',
      (tester) async {
    final write = _HeldWrite();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) => write.answer(request);
    final page = await _open(tester, 'exhibition', server);
    write.armed = true;
    await _tap(tester,
        find.byTooltip(page.l10n.exhibitionDetailProgramRemoveEvent).first);
    await _landForNext(tester, page, write);
  });

  testWidgets('unlinking an exhibition says nothing to the next account',
      (tester) async {
    final write = _HeldWrite();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) => write.answer(request);
    final page = await _open(tester, 'event', server);
    write.armed = true;
    await _tap(
        tester, find.byTooltip(page.l10n.eventDetailUnlinkExhibition).first);
    await _landForNext(tester, page, write);
  });

  testWidgets('linking events says nothing to the next account',
      (tester) async {
    final write = _HeldWrite();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) {
        if (request.method == 'GET' && request.url.path == '/api/events') {
          return _json({
            'events': [
              {'id': 'talk', 'title': 'Talk', 'myRole': 'owner'},
            ],
          });
        }
        return write.answer(request);
      };
    final page = await _open(tester, 'exhibition', server);
    await _tap(tester, find.text(page.l10n.exhibitionDetailProgramLinkEvent));
    write.armed = true;
    await _pickFirst(tester, page);
    await _landForNext(tester, page, write);
  });

  testWidgets('linking exhibitions says nothing to the next account',
      (tester) async {
    final write = _HeldWrite();
    final server = ProgrammeSessionServer(status: 'published')
      ..mine = 'annex-two'
      ..extra = (request, reader) => write.answer(request);
    final page = await _open(tester, 'event', server);
    await _tap(tester, find.text(page.l10n.eventDetailLinkExhibition));
    write.armed = true;
    await _pickFirst(tester, page);
    await _landForNext(tester, page, write);
  });

  testWidgets('linking artworks says nothing to the next account',
      (tester) async {
    final write = _HeldWrite();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) {
        if (request.method == 'GET' &&
            request.url.path.startsWith('/api/collab/') &&
            request.url.path.endsWith('/members')) {
          return _json({
            'members': [
              {'userId': programmeOwner, 'role': 'owner'},
            ],
          });
        }
        return write.answer(request);
      };
    final page = await _open(tester, 'exhibition', server);
    tester
        .element(find.byType(ExhibitionDetailScreen))
        .read<ArtworkProvider>()
        .addOrUpdateArtwork(Artwork(
          id: 'work',
          title: 'Work',
          artist: 'Reader',
          description: '',
          position: const LatLng(46, 14),
          rewards: 0,
          createdAt: DateTime(2026),
          metadata: const {'creatorId': programmeOwner},
        ));
    await _tap(tester, find.byTooltip(page.l10n.commonActions));
    await _tap(
        tester,
        find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(page.l10n.commonLink)));
    write.armed = true;
    await _pickFirst(tester, page);
    await _landForNext(tester, page, write);
  });

  testWidgets('a failed calendar export says nothing to the next account',
      (tester) async {
    final share = _FailingShare();
    final original = SharePlatform.instance;
    SharePlatform.instance = share;
    addTearDown(() => SharePlatform.instance = original);
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) {
        final segments = request.url.pathSegments;
        if (segments.length != 3 || segments[1] != 'events') return null;
        return _json({
          'event': {
            'id': segments[2],
            'title': 'Quiet currents',
            'status': 'published',
            'timeZone': 'Europe/Ljubljana',
            'startsAt': '2027-03-01T18:00:00Z',
            'endsAt': '2027-03-01T20:00:00Z',
          },
        });
      };
    final page = await _open(tester, 'event', server, presented: true);
    await _tap(tester, find.byTooltip(page.l10n.commonMore));
    await _tap(tester,
        find.widgetWithText(KubusOptionRow, page.l10n.eventAddToCalendar));
    expect(share.calls, 1);
    _switchTo(page, 'account-b');
    await _settle(tester);
    share.release.complete();
    await _land(tester);
    expect(find.text(page.l10n.commonActionFailedToast), findsNothing);
  });

  for (final kind in const ['event', 'exhibition']) {
    testWidgets('$kind page: a draft preview does not outlive its account',
        (tester) async {
      final guest = Completer<void>();
      final server = ProgrammeSessionServer()
        ..extra = (request, reader) async {
          if (reader == null) await guest.future;
          return null;
        };
      final page = await _open(tester, kind, server, preview: true);
      expect(find.textContaining('Quiet currents'), findsWidgets);
      _signOut(page);
      await _settle(tester);
      expect(find.textContaining('Unlisted preview'), findsNothing);
      expect(find.textContaining('Quiet currents'), findsNothing);
      guest.complete();
      await _settle(tester);
    });

    testWidgets('$kind page: a placeholder has no Save or Share',
        (tester) async {
      final read = Completer<void>();
      final server = ProgrammeSessionServer(status: 'published')
        ..extra = (request, reader) async {
          if (request.url.pathSegments.length == 3) await read.future;
          return null;
        };
      final page = await _open(tester, kind, server);
      final saveAction = find.byKey(ValueKey<String>(
        kind == 'event' ? 'event-save-action' : 'exhibition-save-action',
      ));
      final saveButton = find.descendant(
        of: saveAction,
        matching: find.byType(ElevatedButton, skipOffstage: false),
      );
      expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNull,
          reason: page.l10n.commonSave);
      if (kind == 'exhibition') {
        await _tap(tester, find.byTooltip(page.l10n.commonActions));
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
            find.descendant(
                of: find.byType(BottomSheet),
                matching: find.text(page.l10n.commonShare)),
            findsNothing);
      } else {
        await _tap(tester, find.byTooltip(page.l10n.commonMore));
        expect(find.text(page.l10n.commonShare), findsNothing);
      }
      read.complete();
      await _settle(tester);
    });

    testWidgets('$kind page: the promotion sheet closes with the account',
        (tester) async {
      final page = await _open(tester, kind,
          ProgrammeSessionServer(status: 'published')..promotionsOpen = true);
      if (kind == 'event') {
        await _tap(tester, find.text(page.l10n.eventDetailPromoteLabel));
      } else {
        await _tap(tester, find.byTooltip(page.l10n.commonActions));
        await _tap(
            tester,
            find.descendant(
                of: find.byType(BottomSheet),
                matching: find.text(page.l10n.exhibitionDetailPromoteTooltip)));
      }
      expect(find.byType(BottomSheet), findsOneWidget);
      _switchTo(page, 'account-b');
      await _settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      // A store build has no payment link, so no promotion sheet to close.
    }, skip: !AppConfig.web3Enabled);

    testWidgets('$kind page: a collaboration dialog closes with the account',
        (tester) async {
      final server = ProgrammeSessionServer(status: 'published')
        ..extra = (request, reader) =>
            request.url.path.startsWith('/api/collab/') &&
                    request.url.path.endsWith('/members')
                ? _json({
                    'members': [
                      {'userId': 'other', 'role': 'viewer'},
                    ],
                  })
                : null;
      final page = await _open(tester, kind, server);
      await _tap(tester,
          find.byTooltip(page.l10n.commonRemove, skipOffstage: false).first);
      expect(
          find.text(page.l10n.collabPanelRemoveConfirmTitle), findsOneWidget);
      _switchTo(page, 'account-b');
      await _settle(tester);
      expect(find.text(page.l10n.collabPanelRemoveConfirmTitle), findsNothing);
    });
  }

  testWidgets('the delete confirmation closes with the account',
      (tester) async {
    final page = await _open(
        tester, 'exhibition', ProgrammeSessionServer(status: 'published'));
    await _tap(tester, find.byTooltip(page.l10n.commonActions));
    await _tap(tester, find.text(page.l10n.commonDelete));
    final title = find.text(page.l10n.exhibitionDetailDeleteDialogTitle);
    expect(title, findsOneWidget);
    _switchTo(page, 'account-b');
    await _settle(tester);
    expect(title, findsNothing);
  });

  testWidgets('a delete that finishes after a switch says nothing',
      (tester) async {
    final held = Completer<void>();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) async {
        if (request.method != 'DELETE') return null;
        await held.future;
        return _json(<String, dynamic>{});
      };
    final page = await _open(tester, 'exhibition', server);
    await _tap(tester, find.byTooltip(page.l10n.commonActions));
    await _tap(tester, find.text(page.l10n.commonDelete));
    await _tap(
        tester, find.widgetWithText(FilledButton, page.l10n.commonDelete));
    _switchTo(page, 'account-b');
    await _settle(tester);
    held.complete();
    await _land(tester);
    expect(find.text(page.l10n.exhibitionDetailDeletedToast), findsNothing);
  });

  testWidgets('an unpublish that finishes after a switch says nothing',
      (tester) async {
    final held = Completer<void>();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) async {
        if (request.method != 'PUT') return null;
        await held.future;
        return _json(<String, dynamic>{});
      };
    final page = await _open(tester, 'exhibition', server);
    await _tap(tester, find.byTooltip(page.l10n.commonActions));
    await _tap(
        tester,
        find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text(page.l10n.commonUnpublish)));
    expect(server.requests.where((r) => r.method == 'PUT'), hasLength(1));
    _switchTo(page, 'account-b');
    await _settle(tester);
    held.complete();
    await _land(tester);
    expect(find.text(page.l10n.commonSavedToast), findsNothing);
    expect(find.text(page.l10n.commonActionFailedToast), findsNothing);
  });

  testWidgets('the event link dialog does not open for the next account',
      (tester) async {
    final mine = Completer<void>();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = (request, reader) async {
        if (request.url.path != '/api/exhibitions') return null;
        if (reader == programmeOwner) await mine.future;
        return _json({'exhibitions': <Object>[]});
      };
    final page = await _open(tester, 'event', server);
    await _tap(tester, find.text(page.l10n.eventDetailLinkExhibition));
    _switchTo(page, 'account-b');
    await _settle(tester);
    mine.complete();
    await _settle(tester);
    expect(find.text(page.l10n.selectExhibitionsDialogTitle), findsNothing);
  });

  testWidgets('the route\'s proof is not offered for the next account',
      (tester) async {
    final scan = _Scan();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = scan.answer;
    final page =
        await _open(tester, 'exhibition', server, routeProof: 'route-proof');
    await _claim(tester, page);
    expect(scan.claims, ['route-proof']);
    _switchTo(page, 'account-b');
    await _settle(tester);
    await _claim(tester, page);
    expect(scan.claims, ['route-proof', null]);
  });

  testWidgets('a sign-out and back keeps the scan proof', (tester) async {
    final scan = _Scan();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = scan.answer;
    final page = await _open(tester, 'exhibition', server, scanned: true);
    await _claim(tester, page);
    _signOut(page);
    await _settle(tester);
    _switchTo(page, programmeOwner);
    await _settle(tester);
    await _claim(tester, page);
    expect(scan.proofs, [programmeOwner]);
    expect(scan.claims.last, 'proof-of-$programmeOwner');
  });

  testWidgets('a late scan proof is not used by the next account',
      (tester) async {
    final scan = _Scan()..holdProof = Completer<void>();
    final server = ProgrammeSessionServer(status: 'published')
      ..extra = scan.answer;
    final page = await _open(tester, 'exhibition', server, scanned: true);
    await _claim(tester, page);
    _switchTo(page, 'account-b');
    await _settle(tester);
    scan.holdProof!.complete();
    await _settle(tester);
    await _claim(tester, page);
    expect(scan.claims, ['proof-of-account-b']);
  });

  for (final kind in const ['event', 'exhibition']) {
    testWidgets('$kind page: a late claim is not reported to the next account',
        (tester) async {
      final scan = _Scan()..holdClaim = Completer<void>();
      final server = ProgrammeSessionServer(status: 'published')
        ..extra = scan.answer;
      final page = await _open(tester, kind, server);
      await _claim(tester, page);
      expect(scan.claims, hasLength(1));
      _switchTo(page, 'account-b');
      await _settle(tester);
      scan.holdClaim!.complete();
      await _land(tester);
      for (final text in [
        page.l10n.eventDetailPoapClaimSuccessToast,
        page.l10n.eventDetailPoapClaimFailedToast,
        page.l10n.exhibitionDetailPoapClaimSuccessToast,
        page.l10n.exhibitionDetailPoapClaimFailedToast,
        page.l10n.exhibitionDetailPoapClaimedStatus,
      ]) {
        expect(find.text(text), findsNothing, reason: text);
      }
    });
  }
}
