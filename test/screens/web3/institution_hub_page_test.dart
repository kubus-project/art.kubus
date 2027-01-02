import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/screens/web3/institution/event_manager.dart';
import 'package:art_kubus/screens/web3/institution/institution_analytics.dart';
import 'package:art_kubus/screens/web3/institution/institution_hub.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/common/kubus_cube.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/verification/institution_verification_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';
import '../../support/institution_hub_harness.dart';
import '../../support/qa_font_loader.dart';
import '../../support/verification_fixtures.dart';

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(InstitutionHub)))!;

Finder _key(String key) => find.byKey(ValueKey<String>(key));

Future<void> _open(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await settleHub(tester);
}

Map<String, Object?> _asked(
  String id,
  String name, {
  String status = 'submitted',
  String? reason,
}) =>
    {
      'id': id,
      'name': name,
      'kind': 'gallery',
      'status': status,
      if (reason != null) 'decisionReason': reason,
    };

/// The server takes marker writes from a signing wallet only, so a store build
/// does not offer their management.
final _markers = AppConfig.markerWritesEnabled ? findsOneWidget : findsNothing;

void main() {
  installEmptySecureStorage();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('a member reads one page: head, institution, cubes, rows',
      (tester) async {
    await pumpHub(tester, verification: await memberOf([cukrarna]));
    final l10n = _l10n(tester);

    expect(
      find.byWidgetPredicate(
        (w) => w is KubusSquareTitle && w.title == l10n.hubTitle,
      ),
      findsOneWidget,
    );
    expect(find.text('Cukrarna'), findsOneWidget);
    expect(find.text(l10n.hubApprovedInstitution), findsOneWidget);
    for (final label in [
      l10n.institutionHubTabExhibitions,
      l10n.hubCubeEvents,
      l10n.hubCubeReach,
      l10n.hubCubeNew,
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text(l10n.hubMarkers), _markers);
    expect(find.text('6'), _markers);
    expect(find.text(l10n.homeBoardUpdates), findsOneWidget,
        reason: 'N22 the institution bell names the Updates page');
    expect(find.text(l10n.hubPromote('Cukrarna')),
        AppConfig.web3Enabled ? findsOneWidget : findsNothing);
    for (final key in ['hub-help', 'hub-invites', 'hub-settings']) {
      expect(_key(key), findsOneWidget, reason: key);
    }
    // Nothing on now, after every read answered: the section is left out.
    expect(find.text(l10n.homeBoardNow), findsNothing);
    expect(find.text(l10n.hubLoadFailed), findsNothing);
  });

  testWidgets('each cube opens its page', (tester) async {
    for (final (cube, page) in [
      ('cube:hub-events', EventManager),
      ('cube:hub-exhibitions', ExhibitionListScreen),
      ('cube:hub-reach', InstitutionAnalytics),
    ]) {
      await pumpHub(tester, verification: await memberOf([cukrarna]));
      await _open(tester, _key(cube));
      expect(find.byType(page), findsOneWidget, reason: cube);
      expect(find.byType(KubusPhoneIsland), findsOneWidget, reason: cube);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('New offers an event and an exhibition', (tester) async {
    await pumpHub(tester, verification: await memberOf([cukrarna]));
    final l10n = _l10n(tester);
    await _open(tester, _key('cube:hub-new'));
    expect(find.text(l10n.hubNewEvent), findsOneWidget);
    expect(find.text(l10n.hubNewExhibition), findsOneWidget);
  });

  for (final width in [1000.0, 1440.0]) {
    testWidgets('at $width nothing is out of reach (F12)', (tester) async {
      await pumpHub(
        tester,
        verification: await memberOf([cukrarna]),
        size: Size(width, 900),
      );
      final l10n = _l10n(tester);
      for (final key in ['hub-help', 'hub-invites', 'hub-settings']) {
        expect(_key(key), findsOneWidget, reason: key);
      }
      expect(find.text(l10n.hubMarkers), _markers);
      expect(find.text(l10n.homeBoardUpdates), findsOneWidget,
          reason: 'N22 the institution bell names the Updates page');
      // The desktop boards: three cubes and a link from 1024; below it the
      // fourth cube. The manager stands beside the page where there is room.
      final desktop = width >= 1024;
      expect(
        find.text(l10n.hubNewEvent),
        desktop ? findsOneWidget : findsNothing,
      );
      expect(_key('cube:hub-new'), desktop ? findsNothing : findsOneWidget);
      expect(
        find.byType(EventManager),
        width >= 1200 ? findsOneWidget : findsNothing,
      );
    });
  }

  for (final promotion in ['off', 'refused']) {
    testWidgets('promotion $promotion: no row', (tester) async {
      await pumpHub(
        tester,
        verification: await memberOf([cukrarna]),
        server: HubServer(promotion: promotion),
      );
      final l10n = _l10n(tester);
      expect(find.text(l10n.hubPromote('Cukrarna')), findsNothing);
      expect(find.text(l10n.hubMarkers), _markers);
    });
  }

  testWidgets('one request waits: named in the corner, can be withdrawn',
      (tester) async {
    final server = HubServer();
    await pumpHub(
      tester,
      server: server,
      verification: await readyVerificationProvider(
        verificationState(presenceRequests: [_asked('req-1', 'Galerija K')]),
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text('Galerija K'), findsOneWidget);
    expect(find.text(l10n.hubWaiting), findsOneWidget);
    expect(find.text(l10n.hubOpenTitle), findsNothing);
    expect(find.text(l10n.hubFindPlace), findsOneWidget);
    expect(find.text(l10n.hubAskPage), findsOneWidget);
    await _open(tester, _key('hub-withdraw-req-1'));
    expect(server.requests.where((r) => r.contains('req-1')), isNotEmpty);
  });

  testWidgets('several requests each withdraw; a rejected one says why',
      (tester) async {
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(
        verificationState(presenceRequests: [
          _asked('req-1', 'Galerija K'),
          _asked('req-2', 'Galerija L'),
          _asked(
            'req-3',
            'Galerija M',
            status: 'rejected',
            reason: 'The address is missing.',
          ),
        ]),
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubWaiting), findsNWidgets(2));
    expect(
      find.text('${l10n.hubRequestsWaiting} ${l10n.hubEditorChecks}'),
      findsOneWidget,
    );
    expect(_key('hub-withdraw-req-1'), findsOneWidget);
    expect(_key('hub-withdraw-req-2'), findsOneWidget);
    expect(_key('hub-withdraw-req-3'), findsNothing);
    expect(find.text('The address is missing.'), findsOneWidget);
  });

  testWidgets('without an institution: the two requests, no workspace',
      (tester) async {
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(verificationState()),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubOpenTitle), findsOneWidget);
    expect(find.text(l10n.hubFindPlace), findsOneWidget);
    expect(find.text(l10n.hubAskPage), findsOneWidget);
    expect(find.text(l10n.hubEditorChecks), findsOneWidget);
    expect(find.text(l10n.hubCubeEvents), findsNothing);
    expect(find.text(l10n.hubMarkers), _markers);
    expect(_key('hub-invites'), findsOneWidget);
  });

  testWidgets('a guest is offered sign-in, not dead request buttons',
      (tester) async {
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(null),
      signedIn: false,
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.commonSignIn), findsOneWidget);
    expect(find.text(l10n.hubOpenTitle), findsOneWidget);
    expect(find.text(l10n.hubFindPlace), findsNothing);
    // Nothing that needs an account.
    expect(find.text(l10n.hubMarkers), findsNothing);
    expect(find.text(l10n.commonNotifications), findsNothing);
    expect(_key('hub-invites'), findsNothing);
  });

  testWidgets('a failed standing read says so once and denies nothing',
      (tester) async {
    await pumpHub(
      tester,
      verification: await unavailableVerificationProvider(),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubLoadFailed), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.hubOpenTitle), findsNothing);
  });

  testWidgets('on now shows this institution only', (tester) async {
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: HubServer(
        events: [openEvent('e1', 'Artist talk')],
        exhibitions: [
          openExhibition('x1', 'Rooms for listening'),
          openExhibition('x2', 'Elsewhere',
              institution: '99999999-9999-4999-8999-999999999999'),
        ],
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.homeBoardNow), findsOneWidget);
    expect(find.text('Artist talk'), findsOneWidget);
    expect(find.text('Rooms for listening'), findsOneWidget);
    expect(find.text(l10n.hubExhibitionWorks(8)), findsOneWidget);
    expect(find.text('Elsewhere'), findsNothing);
  });

  for (final part in ['events', 'exhibitions']) {
    testWidgets('a failed $part read: one line, one Retry (R61)',
        (tester) async {
      final server = HubServer(
        events: [openEvent('e1', 'Artist talk')],
        exhibitions: [openExhibition('x1', 'Rooms for listening')],
        failEvents: part == 'events',
        failExhibitions: part == 'exhibitions',
      );
      await pumpHub(
        tester,
        verification: await memberOf([cukrarna]),
        server: server,
      );
      final l10n = _l10n(tester);
      expect(find.text(l10n.hubLoadFailed), findsOneWidget);
      // What did load stays.
      expect(
        find.text(part == 'events' ? 'Rooms for listening' : 'Artist talk'),
        findsOneWidget,
      );

      server
        ..failEvents = false
        ..failExhibitions = false;
      await _open(tester, find.text(l10n.commonRetry));
      expect(find.text(l10n.hubLoadFailed), findsNothing);
      expect(find.text('Artist talk'), findsOneWidget);
      expect(find.text('Rooms for listening'), findsOneWidget);
    });
  }

  testWidgets('another account: the page empties and a late answer is dropped',
      (tester) async {
    final server = HubServer(
      exhibitions: [openExhibition('x1', 'Rooms for listening')],
    );
    final verification = await memberOf([cukrarna]);
    final scene = await pumpHub(
      tester,
      verification: verification,
      server: server,
    );
    expect(find.text('Rooms for listening'), findsOneWidget);

    // A second read of the first account is still on its way.
    final late = Completer<void>();
    server.hold = late;
    await tester.fling(
      find.byType(CustomScrollView).first,
      const Offset(0, 400),
      1000,
    );
    await settleHub(tester);
    // A refresh of the same account keeps what stands.
    expect(find.text('Rooms for listening'), findsOneWidget);

    server
      ..hold = null
      ..exhibitions = const [];
    AccountSessionFixture.start(accountId: 'acc-two');
    // As a real switch does: the change is announced to the account caches.
    unawaited(AccountIdentity.notifyChanged());
    scene.profile.setCurrentUser(hubOwner(account: 'acc-two'));
    await tester.pump();
    expect(find.text('Rooms for listening'), findsNothing);

    late.complete();
    await settleHub(tester);
    expect(find.text('Rooms for listening'), findsNothing);
  });

  testWidgets('a guest of the counters: unknown is left out, a failure said',
      (tester) async {
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      user: hubOwner(wallet: 'WalletHub1111111111111111111111111111111111'),
      statsFail: true,
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubLoadFailed), findsOneWidget);
    expect(find.text(l10n.institutionStatProgrammeViews), findsNothing);
  });

  testWidgets('a wallet linked while the page stands brings the counters',
      (tester) async {
    final scene = await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      user: hubOwner(),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.institutionStatProgrammeViews), findsNothing);

    scene.profile.setCurrentUser(
      hubOwner(wallet: 'WalletHub1111111111111111111111111111111111'),
    );
    await settleHub(tester);
    expect(find.text(l10n.institutionStatProgrammeViews), findsOneWidget);
    expect(find.text('2,416'), findsOneWidget);
    expect(find.text(l10n.hubLoadFailed), findsNothing);
  });

  testWidgets('on now: the member\'s own programme without another place',
      (tester) async {
    final server = HubServer(
      hosted: [
        hostedEvent('o1', 'My open evening'),
        hostedEvent('o2', 'Here by venue', venue: cukrarna),
        hostedEvent('o3', 'At another house', venue: museum),
        hostedEvent('o4', 'Somebody else', host: 'acc-two'),
      ],
      exhibitions: [
        openExhibition('x1', 'My room', institution: null),
        openExhibition('x2', 'Their room', institution: museum),
        openExhibition('x3', 'Invited room', institution: null, role: 'viewer'),
        openExhibition('x4', 'Invited here', role: 'editor'),
      ],
    );
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: server,
    );
    expect(find.text('My open evening'), findsOneWidget);
    expect(find.text('Here by venue'), findsOneWidget);
    expect(find.text('My room'), findsOneWidget);
    expect(find.text('At another house'), findsNothing);
    expect(find.text('Somebody else'), findsNothing);
    expect(find.text('Their room'), findsNothing);
    expect(find.text('Invited room'), findsNothing);
    expect(find.text('Invited here'), findsOneWidget);
  });

  testWidgets('an event row says what it is, and the month of an older start',
      (tester) async {
    final handle = tester.ensureSemantics();
    final start = DateTime.now().toUtc().subtract(const Duration(days: 40));
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: HubServer(
        hosted: [
          {
            ...hostedEvent('o1', 'Long table'),
            'starts_at': start.toIso8601String(),
          },
        ],
      ),
    );
    final month = DateFormat.MMM('en').format(start);
    expect(
      find.descendant(
        of: _key('hub-event-o1'),
        matching: find.textContaining(month),
      ),
      findsWidgets,
    );
    expect(
        find.bySemanticsLabel(RegExp(r'^Event, .*Long table')), findsOneWidget);
    handle.dispose();
  });

  for (final (locale, place, under) in [
    ('en', region, false),
    ('sl', region, true),
    ('sl', house, true),
  ]) {
    final shown = institutionNames[place]!;
    testWidgets('on a desktop the name keeps its words whole ($locale, $shown)',
        (tester) async {
      await pumpHub(
        tester,
        size: const Size(1440, 1000),
        locale: Locale(locale),
        verification: await memberOf([place]),
      );
      final name = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(MergeSemantics),
          matching: find.text(shown),
        ),
      );
      expect(name.size.width,
          greaterThanOrEqualTo(name.getMinIntrinsicWidth(double.infinity)));
      final cubes = tester.getRect(find.byType(KubusCube).last);
      final top = tester.getRect(find.text(shown).first).top;
      expect(top > cubes.bottom, under);
    });
  }

  testWidgets('without a logo the institution has its default portrait',
      (tester) async {
    await pumpHub(tester, verification: await memberOf([cukrarna]));
    final portrait = tester.widget<DefaultPortrait>(find.descendant(
      of: find.byType(MergeSemantics),
      matching: find.byType(DefaultPortrait),
    ));
    expect(portrait.isInstitution, isTrue);
    expect(portrait.subjectId, cukrarna);
  });

  for (final programme in [true, false]) {
    testWidgets(
        'on a desktop both columns begin on one line'
        '${programme ? '' : ' without a programme'}', (tester) async {
      await pumpHub(
        tester,
        size: const Size(1440, 1000),
        server: HubServer(
          exhibitions: [
            if (programme) openExhibition('x-1', 'Stone and light')
          ],
        ),
        verification: await memberOf([cukrarna]),
      );
      final l10n = _l10n(tester);
      final manager = find.byType(EventManager);
      final theirs = tester.getCenter(find.descendant(
        of: manager,
        matching: _key('event-manager-search-toggle'),
      ));
      // The heading; an exhibition below it says "On now" of itself too.
      final ours =
          find.text(programme ? l10n.homeBoardNow : l10n.hubMarkers).first;
      expect(tester.getCenter(ours).dy, closeTo(theirs.dy, 1));
    });
  }

  for (final (width, place, under) in [
    (375.0, modern, true),
    (430.0, modern, false),
    (390.0, cukrarna, false),
  ]) {
    final shown = institutionNames[place]!;
    testWidgets('on a phone the name keeps its words whole ($width, $shown)',
        (tester) async {
      await pumpHub(
        tester,
        size: Size(width, 900),
        verification: await memberOf([place]),
      );
      final name = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byType(MergeSemantics),
          matching: find.text(shown),
        ),
      );
      expect(name.size.width,
          greaterThanOrEqualTo(name.getMinIntrinsicWidth(double.infinity)));
      final cubes = tester.getRect(find.byType(KubusCube).last);
      final top = tester.getRect(find.text(shown).first).top;
      expect(top > cubes.bottom, under);
    });
  }

  testWidgets('the selector stands on the page\'s own steps', (tester) async {
    await pumpHub(tester, verification: await memberOf([cukrarna, museum]));
    final field = tester.getRect(_key('institution-selector'));
    final heading = tester.getRect(_key(AppConfig.markerWritesEnabled
        ? 'entry:hub-markers'
        : 'entry:hub-notifications'));
    expect(field.left, heading.left);
    expect(field.right, heading.right);
    expect(tester.getSize(find.byType(InstitutionSelector)), field.size);
    final role = tester.renderObject<RenderParagraph>(find
        .descendant(
          of: _key('institution-selector'),
          matching: find.text(_l10n(tester).verificationInstitutionRoleOwner),
        )
        .hitTestable());
    expect(role.text.style!.fontSize, greaterThanOrEqualTo(15));
  });

  testWidgets('a failed own-events read: one line, one Retry (R61)',
      (tester) async {
    final server = HubServer(
      hosted: [hostedEvent('o1', 'My open evening')],
      failHosted: true,
    );
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: server,
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubLoadFailed), findsOneWidget);
    server.failHosted = false;
    await _open(tester, find.text(l10n.commonRetry));
    expect(find.text('My open evening'), findsOneWidget);
  });

  testWidgets('a closing day and a date without a time count to their end',
      (tester) async {
    String day(int offset, [String? zone]) {
      final now = zone == null
          ? DateTime.now()
          : tz.TZDateTime.now(tz.getLocation(zone));
      final date = DateTime.utc(now.year, now.month, now.day + offset);
      return date.toIso8601String().split('T').first;
    }

    tz_data.initializeTimeZones();
    // As the exhibition creator stores a picked date.
    Map<String, Object?> picked(String id, int from, int to) => {
          ...openExhibition(id, id, institution: null),
          'startsAt': '${day(from)}T00:00:00.000Z',
          'endsAt': '${day(to)}T00:00:00.000Z',
        };
    Map<String, Object?> dated(String id, int from, int to, [String? zone]) => {
          ...hostedEvent(id, id),
          'starts_at': day(from, zone),
          'ends_at': day(to, zone),
          if (zone != null) 'timeZone': zone,
        };
    await pumpHub(
      tester,
      size: const Size(390, 2400),
      verification: await memberOf([cukrarna]),
      server: HubServer(
        exhibitions: [
          picked('last day', -5, 0),
          picked('ended', -5, -1),
          picked('not yet', 1, 5),
        ],
        hosted: [
          dated('all day', 0, 0),
          dated('venue east', 0, 0, 'Pacific/Kiritimati'),
          dated('venue west', 0, 0, 'Pacific/Pago_Pago'),
          dated('yesterday', -2, -1),
          dated('tomorrow', 1, 2),
        ],
      ),
    );
    for (final title in ['last day', 'all day', 'venue east', 'venue west']) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    for (final title in ['ended', 'not yet', 'yesterday', 'tomorrow']) {
      expect(find.text(title), findsNothing, reason: title);
    }
    expect(find.textContaining('00:00'), findsNothing);
  });

  testWidgets('own exhibitions: every current one is asked for',
      (tester) async {
    final server = HubServer();
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: server,
    );
    final asked = server.uris
        .where((uri) => uri.path == '/api/exhibitions')
        .map((uri) => uri.queryParameters)
        .toList();
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day)
        .toIso8601String()
        .split('T')
        .first;
    expect(asked, isNotEmpty);
    for (final query in asked) {
      expect(query['mine'], 'true');
      expect(query['limit'], '100');
      expect(query['from'], today);
    }
  });

  testWidgets('a second tap on Withdraw sends nothing', (tester) async {
    final hold = Completer<void>();
    final server = HubServer(holdWithdraw: hold);
    await pumpHub(
      tester,
      server: server,
      verification: await readyVerificationProvider(
        verificationState(presenceRequests: [_asked('req-1', 'Galerija K')]),
      ),
    );
    await _open(tester, _key('hub-withdraw-req-1'));
    await _open(tester, _key('hub-withdraw-req-1'));
    expect(
      server.requests.where((r) => r.endsWith('/req-1/withdraw')),
      hasLength(1),
    );
    hold.complete();
    await settleHub(tester);
  });

  testWidgets('each Withdraw names its place', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(
        verificationState(presenceRequests: [
          _asked('req-1', 'Galerija K'),
          _asked('req-2', 'Galerija L'),
        ]),
      ),
    );
    final l10n = _l10n(tester);
    for (final name in ['Galerija K', 'Galerija L']) {
      expect(
        find.bySemanticsLabel('${l10n.hubWithdraw}, $name'),
        findsOneWidget,
      );
    }
    semantics.dispose();
  });

  testWidgets('withdrawn access is said', (tester) async {
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(
        verificationState(presenceRequests: [
          _asked('req-1', 'Galerija K', status: 'revoked'),
        ]),
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text('Galerija K'), findsOneWidget);
    expect(find.text(l10n.verificationRequestStatusRevoked), findsOneWidget);
  });

  testWidgets('closed requests: said, and no action offered', (tester) async {
    await pumpHub(
      tester,
      verification: await readyVerificationProvider(
        verificationState(institutionsAvailable: false),
      ),
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubOpenTitle), findsOneWidget);
    expect(find.text(l10n.institutionClaimUnavailableToast), findsOneWidget);
    expect(find.text(l10n.hubOpenText), findsNothing);
    expect(find.text(l10n.hubFindPlace), findsNothing);
    expect(find.text(l10n.hubAskPage), findsNothing);
  });

  testWidgets('the selector never cuts the role at large text', (tester) async {
    await pumpHub(
      tester,
      size: const Size(320, 2600),
      locale: const Locale('sl'),
      textScale: 2,
      verification: await memberOf([cukrarna, museum]),
    );
    final role = find.descendant(
      of: _key('institution-selector'),
      matching: find.text(_l10n(tester).verificationInstitutionRoleOwner),
    );
    expect(role.hitTestable(), findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(role);
    expect(paragraph.didExceedMaxLines, isFalse);
    final field = tester.getRect(_key('institution-selector'));
    final line = tester.getRect(role.hitTestable());
    expect(line.top, greaterThanOrEqualTo(field.top));
    expect(line.bottom, lessThanOrEqualTo(field.bottom));
  });

  testWidgets('on now: a show at the venue that somebody else published',
      (tester) async {
    const shown = '44444444-4444-4444-8444-444444444444';
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: HubServer(
        venueShows: [
          venueShow(shown, 'Official show'),
          venueShow('66666666-6666-4666-8666-666666666666', 'Guest show'),
          venueShow(
            '55555555-5555-4555-8555-555555555555',
            'Called off',
            status: 'cancelled',
          ),
        ],
        // The same show in the member's own list stands once.
        exhibitions: [openExhibition(shown, 'Official show')],
      ),
    );
    expect(find.text('Guest show'), findsOneWidget);
    expect(find.text('Official show'), findsOneWidget);
    expect(find.text('Called off'), findsNothing);
  });

  testWidgets('a failed venue read: one line, one Retry (R61)', (tester) async {
    final server = HubServer(
      venueShows: [
        venueShow('44444444-4444-4444-8444-444444444444', 'Official show'),
      ],
      failVenue: true,
    );
    await pumpHub(
      tester,
      verification: await memberOf([cukrarna]),
      server: server,
    );
    final l10n = _l10n(tester);
    expect(find.text(l10n.hubLoadFailed), findsOneWidget);
    server.failVenue = false;
    await _open(tester, find.text(l10n.commonRetry));
    expect(find.text('Official show'), findsOneWidget);
  });

  for (final locale in ['en', 'sl']) {
    testWidgets(
        'at 320 px and double text every entry is written whole ($locale)',
        (tester) async {
      await pumpHub(
        tester,
        size: const Size(320, 2600),
        textScale: 2,
        locale: Locale(locale),
        verification: await memberOf([cukrarna]),
      );
      final l10n = _l10n(tester);
      for (final (id, label) in [
        ('hub-exhibitions', l10n.institutionHubTabExhibitions),
        ('hub-events', l10n.hubCubeEvents),
        ('hub-reach', l10n.hubCubeReach),
        ('hub-new', l10n.hubCubeNew),
      ]) {
        final word = find.descendant(
          of: _key('cube-link:$id'),
          matching: find.text(label),
        );
        expect(word, findsOneWidget, reason: label);
        final text = tester.renderObject<RenderParagraph>(word);
        expect(text.didExceedMaxLines, isFalse, reason: label);
        expect(text.size.width,
            greaterThanOrEqualTo(text.getMinIntrinsicWidth(double.infinity)),
            reason: label);
        expect(tester.getSize(_key('cube-link:$id')).height,
            greaterThanOrEqualTo(44));
      }
      await _open(tester, _key('cube-link:hub-events'));
      expect(find.byType(EventManager), findsOneWidget);
    });
  }
}
