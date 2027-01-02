import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/community/community_group_card.dart';
import 'package:art_kubus/widgets/community/community_group_picker_content.dart';
import 'package:art_kubus/widgets/community/community_group_sections.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/semantics_tree.dart';

const _account = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

final _l10n = lookupAppLocalizations(const Locale('en'));

Map<String, Object?> _groupJson(
  String id, {
  bool isMember = false,
  int memberCount = 3,
}) {
  return {
    'id': id,
    'name': 'Group $id',
    'isPublic': true,
    'ownerWallet': '',
    'memberCount': memberCount,
    'isMember': isMember,
    'isOwner': false,
  };
}

http.Response _json(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: const {'content-type': 'application/json'},
    );

String _jwt(String userId) {
  String b64(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1));
  return '${b64({'alg': 'none'})}.'
      '${b64({
        'user_id': userId,
        'exp': exp.millisecondsSinceEpoch ~/ 1000
      })}.sig';
}

/// Serves the group list and join endpoints from [joinStatus] / [joinBody].
MockClient _api({int joinStatus = 200, Map<String, Object?>? joinBody}) {
  return MockClient((request) async {
    if (request.method == 'POST' && request.url.path.endsWith('/join')) {
      return _json(
        joinBody ??
            {
              'success': true,
              'joined': true,
              'message': 'Joined',
              'data': _groupJson('g-open', isMember: true, memberCount: 4),
            },
        status: joinStatus,
      );
    }
    return _json({
      'success': true,
      'page': 1,
      'count': 2,
      'total': 2,
      'data': [
        _groupJson('g-open'),
        _groupJson('g-joined', isMember: true, memberCount: 5),
      ],
    });
  });
}

/// The Groups list as the mobile tab builds it: the sections widget with a card
/// whose Join action goes through the real hub. A failed join is caught here
/// as the screen's handler does, so the list keeps its last state.
String _facts(int members) =>
    '${_l10n.commonPublic} · ${_l10n.commonMembersCount(members)}';

Widget _host(CommunityHubProvider hub) {
  return ChangeNotifierProvider<CommunityHubProvider>.value(
    value: hub,
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Consumer<CommunityHubProvider>(
          builder: (context, hub, _) => ListView(
            children: [
              CommunityGroupSections(
                joinedGroups: hub.joinedGroups,
                discoverableGroups: hub.discoverableGroups,
                cardBuilder: (group) => CommunityGroupCard(
                  group: group,
                  onOpenGroupFeed: () {},
                  onToggleMembership: () {
                    hub.changeMembership(group).ignore();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  installEmptySecureStorage();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey(_account);
    BackendApiService()
      ..setPreferredWalletAddress(null, persist: false)
      ..setAuthTokenForTesting(_jwt(_account));
  });

  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setPreferredWalletAddress(null, persist: false);
  });

  Future<CommunityHubProvider> loadedHub(MockClient client) async {
    final hub = CommunityHubProvider(
      apiService: BackendApiService()..setHttpClient(client),
    );
    await hub.loadGroups(loadMore: false);
    return hub;
  }

  testWidgets(
      'public groups not joined are listed under a discover heading with a Join action',
      (tester) async {
    final hub = await loadedHub(_api());
    addTearDown(hub.dispose);

    await tester.pumpWidget(_host(hub));
    await tester.pumpAndSettle();

    expect(
        find.text(_l10n.communityGroupsDiscoverSectionTitle), findsOneWidget);
    expect(find.text(_l10n.communityGroupsJoinedSectionTitle), findsOneWidget);
    expect(find.text('Group g-open'), findsOneWidget);
    expect(find.text(_l10n.commonJoin), findsOneWidget);
    expect(find.text(_l10n.commonJoined), findsOneWidget);
  });

  testWidgets('group rows use the Slovene plural for member counts',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('sl'));
    final groups = <CommunityGroupSummary>[
      for (final count in const <int>[1, 2, 3, 5])
        CommunityGroupSummary(
          id: 'group-$count',
          name: 'Group $count',
          isPublic: true,
          ownerWallet: '',
          memberCount: count,
          isMember: false,
          isOwner: false,
        ),
    ];
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('sl'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(
          children: [
            for (final group in groups)
              CommunityGroupCard(
                group: group,
                onOpenGroupFeed: () {},
                onToggleMembership: () {},
              ),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    for (final count in const <int>[1, 2, 3, 5]) {
      expect(
        find.textContaining(l10n.commonMembersCount(count)),
        findsOneWidget,
      );
    }
  });

  testWidgets('writing group picker filters flat rows with a full press target',
      (tester) async {
    CommunityGroupSummary group(String id, String name) =>
        CommunityGroupSummary(
          id: id,
          name: name,
          description: 'Shared work and conversation.',
          isPublic: true,
          ownerWallet: '',
          memberCount: 3,
          isMember: true,
          isOwner: false,
        );

    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          height: 520,
          child: CommunityGroupPickerContent(
            groups: [group('g1', 'Writing group'), group('g2', 'Print group')],
            subtitleBuilder: (value) => value.description ?? '',
            onSelect: (_) {},
          ),
        ),
      ),
    ));

    expect(find.text('Writing group'), findsOneWidget);
    final row = find.byType(KubusPressable);
    expect(row, findsNWidgets(2));
    expect(tester.getSize(row.first).height, greaterThanOrEqualTo(48));
    expect(find.byType(ListTile), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey<String>('community-group-picker-search')),
      'print',
    );
    await tester.pump();
    expect(find.text('Print group'), findsOneWidget);
    expect(find.text('Writing group'), findsNothing);
  });

  testWidgets('a member reads what is new, a visitor what the group is about',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    CommunityGroupSummary group(String id,
            {required bool member, String? about, String? said}) =>
        CommunityGroupSummary(
          id: id,
          name: id,
          description: about,
          isPublic: true,
          ownerWallet: '',
          memberCount: 3,
          isMember: member,
          isOwner: false,
          latestPost: said == null
              ? null
              : GroupPostPreview(
                  id: 'post-$id',
                  content: said,
                  createdAt: DateTime.now().subtract(const Duration(days: 2)),
                ),
        );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(children: [
          for (final row in [
            group('member', member: true, about: 'About one', said: 'New one'),
            group('visitor',
                member: false, about: 'About two', said: 'New two'),
            group('quiet', member: true, about: 'About three'),
            group('unsaid', member: false, said: 'New four'),
          ])
            CommunityGroupCard(
              group: row,
              onOpenGroupFeed: () {},
              onToggleMembership: () {},
            ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    final ago = l10n.commonTimeAgoDays(2);
    expect(find.text('$ago · New one'), findsOneWidget);
    expect(find.text('About one'), findsNothing);
    expect(find.text('About two'), findsOneWidget);
    expect(find.textContaining('New two'), findsNothing);
    expect(find.text('About three'), findsOneWidget);
    expect(find.text('$ago · New four'), findsOneWidget);
    // The picture stands beside the name, however long the words under it.
    expect(
      tester.getTopLeft(find.byType(HomePhoto).first).dy,
      moreOrLessEquals(tester.getTopLeft(find.text('member')).dy, epsilon: 4),
    );
  });

  testWidgets('an unknown member count is left out of the group row',
      (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: CommunityGroupCard(
          group: CommunityGroupSummary(
            id: 'group-unknown-count',
            name: 'Group without a count',
            isPublic: true,
            ownerWallet: '',
            memberCount: 0,
            isMember: false,
            isOwner: false,
          ),
          onOpenGroupFeed: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text(l10n.commonPublic), findsOneWidget);
    expect(find.text(l10n.commonMembersCount(0)), findsNothing);
  });

  testWidgets(
      'the phone group row is flat with one open target and a 44 px membership link',
      (tester) async {
    final hub = await loadedHub(_api());
    addTearDown(hub.dispose);
    await tester.pumpWidget(_host(hub));
    await tester.pumpAndSettle();

    final cards = find.byType(CommunityGroupCard);
    expect(cards, findsWidgets);
    expect(
        find.descendant(of: cards, matching: find.byType(Chip)), findsNothing);
    expect(find.descendant(of: cards, matching: find.byType(ElevatedButton)),
        findsNothing);
    expect(find.descendant(of: cards, matching: find.byType(OutlinedButton)),
        findsNothing);
    for (final box in tester.widgetList<DecoratedBox>(
      find.descendant(of: cards, matching: find.byType(DecoratedBox)),
    )) {
      final decoration = box.decoration;
      if (decoration is! BoxDecoration) continue;
      expect(decoration.border, isNull, reason: '$decoration');
      expect(decoration.borderRadius, isNull, reason: '$decoration');
      expect(decoration.gradient, isNull);
    }
    final membershipLinks = find.descendant(
      of: cards,
      matching: find.byType(HomeLink),
    );
    expect(membershipLinks, findsNWidgets(2));
    for (final link in tester.widgetList<HomeLink>(membershipLinks)) {
      expect(
          tester.getSize(find.byWidget(link)).height, greaterThanOrEqualTo(44));
    }
    expect(find.text(_l10n.communityOpenGroupFeedButton), findsNothing);
    // Names are list heads, 17/600, under section heads of 21/800 (contract
    // 4.2): 21 px to the first name, 34 px above the second head.
    final yours = find.text(_l10n.communityGroupsJoinedSectionTitle);
    final discover = find.text(_l10n.communityGroupsDiscoverSectionTitle);
    for (final (head, size, weight) in <(Finder, double, FontWeight)>[
      (find.text('Group g-open'), 17, FontWeight.w600),
      (yours, 21, FontWeight.w800),
      (discover, 21, FontWeight.w800),
    ]) {
      final style = tester.widget<Text>(head).style!;
      expect(style.fontSize, size, reason: '$head');
      expect(style.fontWeight, weight, reason: '$head');
    }
    expect(
        tester.getTopLeft(find.text('Group g-joined')).dy -
            tester.getBottomLeft(yours).dy,
        21);
    final lastJoinedRow = find.byWidgetPredicate((widget) =>
        widget is KubusPressable && widget.label.startsWith('Group g-joined,'));
    expect(
        tester.getTopLeft(discover).dy - tester.getBottomLeft(lastJoinedRow).dy,
        34);
    // The plain facts stay readable, one line under each name.
    expect(find.text(_facts(5)), findsOneWidget);
    expect(find.text(_facts(3)), findsOneWidget);
  });

  testWidgets(
      'a screen reader gets a heading over each list and one node per group',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final hub = await loadedHub(_api());
    addTearDown(hub.dispose);
    await tester.pumpWidget(_host(hub));
    await tester.pumpAndSettle();
    for (final head in <String>[
      _l10n.communityGroupsJoinedSectionTitle,
      _l10n.communityGroupsDiscoverSectionTitle,
    ]) {
      expect(spokenNode(tester, head).flagsCollection.isHeader, isTrue,
          reason: head);
    }
    for (final (name, other) in const <(String, String)>[
      ('Group g-open', 'Group g-joined'),
      ('Group g-joined', 'Group g-open'),
    ]) {
      expect(
          spokenNode(tester, RegExp('^$name')).label, isNot(contains(other)));
    }
    expectSpokenButton(tester, RegExp('^Group g-open,'));
    expectSpokenButton(tester, 'Join Group g-open');
    expectInOrder(await tabOrder(tester, 4), <Pattern>[
      RegExp('^Group g-joined,'),
      'Joined Group g-joined',
      RegExp('^Group g-open,'),
      'Join Group g-open',
    ]);
    semantics.dispose();
  });

  testWidgets(
      'at a large text size Join moves under the group and leaves the name the '
      'whole column', (tester) async {
    tester.view.physicalSize = const Size(320, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final hub = await loadedHub(_api());
    addTearDown(hub.dispose);
    for (final (scale, below) in const <(double, bool)>[
      (1, false),
      (1.8, true),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(_host(hub));
      await tester.pumpAndSettle();
      final name = tester.getRect(find.text('Group g-open'));
      final join = tester.getRect(find.text(_l10n.commonJoin));
      expect(join.top > name.bottom, below, reason: 'at ${scale}x');
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'a successful join moves the group under Your groups with the new member count',
      (tester) async {
    final hub = await loadedHub(_api());
    addTearDown(hub.dispose);
    await tester.pumpWidget(_host(hub));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_l10n.commonJoin));
    await tester.pumpAndSettle();

    expect(find.text(_l10n.communityGroupsDiscoverSectionTitle), findsNothing);
    expect(find.text(_l10n.commonJoin), findsNothing);
    expect(find.text(_l10n.commonJoined), findsNWidgets(2));
    expect(find.text(_facts(4)), findsOneWidget);
    expect(find.text(_facts(5)), findsOneWidget);
  });

  testWidgets(
      'one membership change at a time, and a failure is said only to the '
      'account that asked', (tester) async {
    var joins = 0;
    var answer = Completer<http.Response>();
    final hub = await loadedHub(MockClient((request) async {
      if (request.method != 'POST') {
        return _json({
          'data': [_groupJson('g-open')]
        });
      }
      joins++;
      return answer.future;
    }));
    addTearDown(hub.dispose);
    late BuildContext context;
    await tester.pumpWidget(ChangeNotifierProvider<CommunityHubProvider>.value(
      value: hub,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ),
    ));
    final busy = <String>{};
    var failures = 0;
    Future<void> toggle() => toggleCommunityGroupMembership(
          context,
          hub.groups.single,
          sourceScreen: 'community_groups',
          busy: busy,
          onBusyChanged: () {},
          onFailed: () => failures++,
        );
    http.Response refusal() => _json({'success': false}, status: 403);

    final first = toggle();
    final second = toggle();
    await tester.pump();
    expect(joins, 1);
    answer.complete(refusal());
    await tester.runAsync(() => Future.wait([first, second]));
    expect(failures, 1);
    expect(busy, isEmpty);

    answer = Completer<http.Response>();
    final third = toggle();
    await tester.pump();
    AccountIdentity.setAccountKey('');
    AccountIdentity.notifyListenersChanged();
    answer.complete(refusal());
    await tester.runAsync(() => third);
    expect(failures, 1);
    expect(busy, isEmpty);
  });

  testWidgets(
      'a failed join keeps the group under discover with its Join action',
      (tester) async {
    final hub = await loadedHub(_api(
      joinStatus: 403,
      joinBody: {'success': false, 'error': 'Forbidden'},
    ));
    addTearDown(hub.dispose);
    await tester.pumpWidget(_host(hub));
    await tester.pumpAndSettle();

    await tester.tap(find.text(_l10n.commonJoin));
    await tester.pumpAndSettle();

    expect(
        find.text(_l10n.communityGroupsDiscoverSectionTitle), findsOneWidget);
    expect(find.text(_l10n.commonJoin), findsOneWidget);
    expect(find.text(_facts(3)), findsOneWidget);
  });
}
