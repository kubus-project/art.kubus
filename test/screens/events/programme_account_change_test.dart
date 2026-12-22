// Review round 3: an account change empties the programme providers, so the
// open event or exhibition page has to load again. The providers here are the
// real ones, with their real clearing.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/services/share/share_types.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_session_fixture.dart';
import '../../support/product_surface_harness.dart';

const _id = 'a6efce55-ed20-494a-a40f-67cbe051c8c8';

enum _Kind { event, exhibition }

/// One answer of the detail read: a title, or a 404 when null.
typedef _Answer = Future<String?> Function(int call);

class _Page {
  _Page(this.kind, this.profile, this.takeover, this.l10n);

  final _Kind kind;
  final ProfileProvider profile;
  final PublicEntityTakeoverProvider takeover;
  final AppLocalizations l10n;
  int readyCount = 0;
}

int _reads = 0;

void _install(_Kind kind, _Answer answer) {
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  SharedPreferences.setMockInitialValues(<String, Object>{});
  _reads = 0;
  final detail = '/api/${kind.name}s/$_id';
  BackendApiService().setHttpClient(MockClient((request) async {
    if (request.url.path != detail) {
      return http.Response('{"success":true,"data":{}}', 200);
    }
    final title = await answer(++_reads);
    if (title == null) return http.Response('{"success":false}', 404);
    return http.Response(
      jsonEncode({
        'success': true,
        'data': {
          kind.name: {
            'id': _id,
            'title': title,
            'status': 'published',
            'timeZone': 'Europe/Ljubljana',
            'description': List.filled(120, 'Ink on paper.').join('\n'),
          },
        },
      }),
      200,
    );
  }));
}

UserProfile _user(String id, {String name = 'Reader'}) => UserProfile.fromJson({
      'id': 'profile-$id',
      'userId': id,
      'displayName': name,
    });

Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<_Page> _open(
  WidgetTester tester,
  _Kind kind,
  _Answer answer, {
  String? signedInAs,
  Size size = const Size(390, 844),
}) async {
  _install(kind, answer);
  addTearDown(() {
    AccountSessionFixture.end();
    AccountIdentity.resetForTesting();
    BackendApiService().setHttpClient(createPlatformHttpClient());
  });
  final profile = ProfileProvider();
  final takeover = PublicEntityTakeoverProvider();
  final type =
      kind == _Kind.event ? ShareEntityType.event : ShareEntityType.exhibition;
  takeover.seed(
    initialUri: Uri.parse('/en/${kind.name}s/$_id'),
    target: ShareDeepLinkTarget(type: type, id: _id, localeCode: 'en'),
  );
  if (signedInAs != null) {
    AccountSessionFixture.start(accountId: signedInAs);
    profile.setCurrentUser(_user(signedInAs));
  }
  final onError = FlutterError.onError;
  await pumpProductSurface(
    tester,
    child: kind == _Kind.event
        ? const EventDetailScreen(eventId: _id)
        : const ExhibitionDetailScreen(exhibitionId: _id),
    profileProvider: profile,
    size: size,
    extraProviders: [
      ChangeNotifierProvider<PublicEntityTakeoverProvider>.value(
          value: takeover),
    ],
  );
  // The harness keeps its own handler, under which a failing expect hangs.
  FlutterError.onError = onError;
  final element = tester.element(find.byType(Scaffold).first);
  final page = _Page(kind, profile, takeover, AppLocalizations.of(element)!);
  if (takeover.isReady) page.readyCount = 1;
  var ready = takeover.isReady;
  takeover.addListener(() {
    if (takeover.isReady && !ready) page.readyCount++;
    ready = takeover.isReady;
  });
  await _settle(tester);
  return page;
}

/// A sign-in, a restored session or a switch: the new token, the identity
/// announcement that empties the providers, then the account's profile.
void _signIn(_Page page, String id) {
  AccountSessionFixture.start(accountId: id);
  unawaited(AccountIdentity.notifyChanged());
  page.profile.setCurrentUser(_user(id));
}

void _signOut(_Page page) {
  AccountSessionFixture.end();
  AccountIdentity.notifyListenersChanged();
  page.profile.signOut();
}

Finder _title(String title) => find.textContaining(title);

void _expectRecord(_Page page, String title) {
  expect(_title(title), findsWidgets);
  expect(find.text(page.l10n.commonRetry), findsNothing);
}

ScrollPosition _scroll(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

void main() {
  for (final kind in _Kind.values) {
    group('${kind.name} page, account change', () {
      testWidgets('a session restored during the first load', (tester) async {
        final first = Completer<String?>();
        final second = Completer<String?>();
        final page = await _open(
            tester, kind, (call) => call == 1 ? first.future : second.future);
        _signIn(page, 'account-a');
        await tester.pump();
        first.complete('Old answer');
        await _settle(tester);
        expect(find.text(page.l10n.commonRetry), findsNothing);
        second.complete('Quiet currents');
        await _settle(tester);
        _expectRecord(page, 'Quiet currents');
        expect(_title('Old answer'), findsNothing);
        expect(page.readyCount, 1);
      });

      testWidgets('a sign-in from a loaded page keeps the reader in place',
          (tester) async {
        final second = Completer<String?>();
        final page = await _open(
            tester,
            kind,
            (call) =>
                call == 1 ? Future.value('Quiet currents') : second.future,
            // Short enough that both pages scroll.
            size: const Size(390, 480));
        _expectRecord(page, 'Quiet currents');
        _scroll(tester).jumpTo(150);
        await tester.pump();
        _signIn(page, 'account-a');
        await _settle(tester);
        second.complete('Quiet currents');
        await _settle(tester);
        expect(_reads, 2);
        expect(_scroll(tester).pixels, 150);
        _scroll(tester).jumpTo(0);
        await tester.pump();
        _expectRecord(page, 'Quiet currents');
        expect(page.readyCount, 1);
      });

      testWidgets('a sign-out loads the public record', (tester) async {
        final page = await _open(tester, kind,
            (call) async => call == 1 ? 'My draft' : 'Quiet currents',
            signedInAs: 'account-a');
        _expectRecord(page, 'My draft');
        _signOut(page);
        await _settle(tester);
        _expectRecord(page, 'Quiet currents');
        expect(_title('My draft'), findsNothing);
        expect(_reads, 2);
      });

      testWidgets('a switch drops the late answer for the first account',
          (tester) async {
        final forA = Completer<String?>();
        final page = await _open(tester, kind,
            (call) => call == 1 ? forA.future : Future.value('Record for B'),
            signedInAs: 'account-a');
        _signIn(page, 'account-b');
        await _settle(tester);
        _expectRecord(page, 'Record for B');
        forA.complete('Record for A');
        await _settle(tester);
        _expectRecord(page, 'Record for B');
        expect(_title('Record for A'), findsNothing);
        expect(page.readyCount, 1);
      });

      testWidgets('not found for a guest is asked again after sign-in',
          (tester) async {
        final page = await _open(
            tester, kind, (call) async => call == 1 ? null : 'My draft');
        expect(_title('My draft'), findsNothing);
        _signIn(page, 'account-a');
        await _settle(tester);
        _expectRecord(page, 'My draft');
      });

      testWidgets('a failed reload offers Retry, which loads', (tester) async {
        final page = await _open(tester, kind, (call) async {
          if (call == 2) throw http.ClientException('offline');
          return 'Quiet currents';
        });
        _signIn(page, 'account-a');
        await _settle(tester);
        await tester.tap(find.text(page.l10n.commonRetry));
        await _settle(tester);
        _expectRecord(page, 'Quiet currents');
      });

      testWidgets('the same account refreshing its profile reads nothing',
          (tester) async {
        final page = await _open(tester, kind, (call) async => 'Quiet currents',
            signedInAs: 'account-a');
        page.profile.setCurrentUser(_user('account-a', name: 'New name'));
        await _settle(tester);
        expect(_reads, 1);
      });
    });
  }
}
