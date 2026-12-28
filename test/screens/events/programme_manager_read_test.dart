// The manager of a record reads it as themself; everybody else reads it as a
// guest. The server here answers by the Authorization header.
import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/programme_session_server.dart';

var _sequence = 0;

enum _Kind { event, exhibition }

class _Page {
  _Page(this.id, this.profile, this.l10n, this.server);
  final String id;
  final ProfileProvider profile;
  final AppLocalizations l10n;
  final ProgrammeSessionServer server;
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
  _Kind kind,
  ProgrammeSessionServer server, {
  String? signedInAs = programmeOwner,
  bool preview = false,
}) async {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  SharedPreferences.setMockInitialValues(<String, Object>{});
  server.install();
  addTearDown(() {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
  final id = 'managed-${++_sequence}';
  final record = <String, dynamic>{
    'id': id,
    'title': 'Quiet currents',
    'status': server.status,
    'myRole': 'owner',
  };
  final profile = ProfileProvider();
  if (signedInAs != null) {
    AccountSessionFixture.start(accountId: signedInAs);
    profile.setCurrentUser(_user(signedInAs));
  }
  final onError = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: kind == _Kind.event
        ? EventDetailScreen(
            eventId: id,
            initialEvent: preview ? KubusEvent.fromJson(record) : null)
        : ExhibitionDetailScreen(
            exhibitionId: id,
            initialExhibition: preview ? Exhibition.fromJson(record) : null),
    profileProvider: profile,
  );
  FlutterError.onError = onError;
  final element = tester.element(find.byType(Scaffold).first);
  await _settle(tester);
  return _Page(id, profile, AppLocalizations.of(element)!, server);
}

void _signIn(_Page page, String id) {
  AccountSessionFixture.start(accountId: id);
  unawaited(AccountIdentity.notifyChanged());
  page.profile.setCurrentUser(_user(id));
}

void _expectRecord(_Page page) {
  expect(find.textContaining('Quiet currents'), findsWidgets);
  expect(find.text(page.l10n.commonRetry), findsNothing);
}

/// The manager's tools: in the sheet for an exhibition, on the page for an
/// event.
Future<void> _expectTools(
    WidgetTester tester, _Kind kind, _Page page, Matcher matcher) async {
  if (kind == _Kind.event) {
    expect(find.text(page.l10n.eventDetailLinkExhibition, skipOffstage: false),
        matcher);
    return;
  }
  await tester.tap(find.byTooltip(page.l10n.commonActions));
  await _settle(tester);
  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(BottomSheet), matching: finder);
  expect(inSheet(find.text(page.l10n.commonEdit)), matcher);
  expect(inSheet(find.text(page.l10n.commonDelete)), matcher);
  expect(
      inSheet(find.byWidgetPredicate((w) =>
          w is Text &&
          (w.data == page.l10n.commonPublish ||
              w.data == page.l10n.commonUnpublish))),
      matcher);
  await tester.tapAt(const Offset(5, 5));
  await _settle(tester);
}

void main() {
  for (final kind in _Kind.values) {
    group('${kind.name} page, the manager', () {
      testWidgets('opens a draft by its address', (tester) async {
        final page = await _open(tester, kind, ProgrammeSessionServer());
        _expectRecord(page);
        await _expectTools(tester, kind, page, findsOneWidget);
        expect(find.textContaining('Unlisted annex', skipOffstage: false),
            findsWidgets);
      });

      testWidgets('opens a draft from the creator or a list', (tester) async {
        final page =
            await _open(tester, kind, ProgrammeSessionServer(), preview: true);
        _expectRecord(page);
        await _expectTools(tester, kind, page, findsOneWidget);
      });

      testWidgets('keeps the tools of a published record', (tester) async {
        final page = await _open(
            tester, kind, ProgrammeSessionServer(status: 'published'));
        await _expectTools(tester, kind, page, findsOneWidget);
      });

      testWidgets('is not found for a guest, and found after signing in',
          (tester) async {
        final page = await _open(tester, kind, ProgrammeSessionServer(),
            signedInAs: null);
        expect(find.textContaining('Quiet currents'), findsNothing);
        _signIn(page, programmeOwner);
        await _settle(tester);
        _expectRecord(page);
        await _expectTools(tester, kind, page, findsOneWidget);
      });

      testWidgets('a refused session shows the public page', (tester) async {
        final page = await _open(tester, kind,
            ProgrammeSessionServer(status: 'published', refuses: 401));
        _expectRecord(page);
      });

      testWidgets('keeps the preview when the exact read fails',
          (tester) async {
        await _open(tester, kind, ProgrammeSessionServer(failsFor: (_) => true),
            preview: true);
        expect(find.textContaining('Quiet currents'), findsWidgets);
      });

      testWidgets('keeps the preview when the session is refused',
          (tester) async {
        await _open(tester, kind, ProgrammeSessionServer(refuses: 401),
            preview: true);
        expect(find.textContaining('Quiet currents'), findsWidgets);
      });
    });
  }

  testWidgets('exhibition page: a draft from "mine" keeps its tools offline',
      (tester) async {
    final server = ProgrammeSessionServer(failsFor: (_) => true);
    final page = await _open(tester, _Kind.exhibition, server, preview: true);
    // The list the preview was opened from.
    server.mine = page.id;
    await tester
        .element(find.byType(ExhibitionDetailScreen))
        .read<ExhibitionsProvider>()
        .loadExhibitions(mine: true, refresh: true);
    await _settle(tester);
    await _expectTools(tester, _Kind.exhibition, page, findsOneWidget);
  });

  testWidgets('exhibition page: still there after unpublish and refresh',
      (tester) async {
    final server = ProgrammeSessionServer(status: 'published');
    final page = await _open(tester, _Kind.exhibition, server);
    Future<void> act(String label) async {
      await tester.tap(find.byTooltip(page.l10n.commonActions));
      await _settle(tester);
      await tester.tap(find.descendant(
          of: find.byType(BottomSheet), matching: find.text(label)));
      await _settle(tester);
    }

    await act(page.l10n.commonUnpublish);
    expect(server.status, 'draft');
    await act(page.l10n.exhibitionDetailRefreshTooltip);
    _expectRecord(page);
    await _expectTools(tester, _Kind.exhibition, page, findsOneWidget);
  });
}
