import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/utils/creator_shell_navigation.dart';
import 'package:art_kubus/widgets/detail/poap_detail_card.dart';
import 'package:art_kubus/widgets/detail/detail_shell_components.dart';
import 'package:art_kubus/widgets/share/share_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';

const _first = KubusEvent(id: 'first-event', title: 'Print workshop');
const _second = KubusEvent(id: 'second-event', title: 'Evening tour');
const _exhibition = Exhibition(id: 'the-exhibition', title: 'Quiet currents');
const _missingPoapExhibition =
    Exhibition(id: 'missing-poap', title: 'Exhibition without POAP field');
const _emptyPoapExhibition =
    Exhibition(id: 'empty-poap', title: 'Exhibition with empty POAP');
const _configuredPoapExhibition = Exhibition(
  id: 'configured-poap',
  title: 'Exhibition with a configured record',
);
const _badgeTitle = 'Exhibition badge';

UserProfile _signedInProfile() => UserProfile(
      id: 'programme-badge-profile',
      userId: 'programme-badge-user',
      walletAddress: '',
      username: 'programme_badge_user',
      displayName: 'Programme badge user',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

ExhibitionPoapStatus _exhibitionBadge({
  required bool claimed,
  bool canClaim = false,
  String? eligibilityReason,
}) =>
    ExhibitionPoapStatus(
      exhibitionId: _exhibition.id,
      exhibitionStatus: 'published',
      poap: ExhibitionPoap(
        id: 'exhibition-badge',
        code: 'exhibition-badge-code',
        title: _badgeTitle,
        rewardKub8: 24,
        rarity: 'common',
        exhibitionId: _exhibition.id,
        isPoap: true,
      ),
      claimed: claimed,
      canClaim: canClaim,
      eligibilityReason: eligibilityReason,
    );

class _Events extends EventsProvider {
  List<Exhibition> _linkedExhibitions = const [_exhibition];

  void setLinkedExhibitions(List<Exhibition> exhibitions) {
    _linkedExhibitions = exhibitions;
  }

  @override
  Future<void> recordEventView(String id, {String? source}) async {}

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      (id == _first.id ? _first : _second).copyWith(status: status);

  /// What the server says about every event here.
  String? status;
  EventPoapStatus? eventBadge;

  @override
  KubusEvent? eventById(String id) => status == null
      ? super.eventById(id)
      : (id == _first.id ? _first : _second).copyWith(status: status);

  @override
  Future<EventPoapStatus?> fetchEventPoap(
    String eventId, {
    bool force = false,
  }) async =>
      eventBadge;

  @override
  EventPoapStatus? poapStatusFor(String eventId) =>
      eventId == _first.id ? eventBadge : null;

  @override
  List<Exhibition> exhibitionsForEvent(String eventId) =>
      eventId == _first.id ? _linkedExhibitions : const [];

  @override
  Future<List<Exhibition>> loadEventExhibitions(
    String eventId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async =>
      exhibitionsForEvent(eventId);
}

/// An own draft: only "mine" holds it, and its exact read has not come back.
class _OwnDraft extends _Exhibitions {
  @override
  List<Exhibition> get exhibitions => const [];

  @override
  List<Exhibition> get myExhibitions =>
      [_exhibition.copyWith(status: 'draft', myRole: 'owner')];

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) =>
      Completer<Exhibition?>().future;
}

class _Exhibitions extends ExhibitionsProvider {
  final Map<String, ExhibitionPoapStatus> _badgeStatuses = {};
  final Map<String, Map<String, dynamic>> _poapResponses = {};

  void setBadgeStatus(ExhibitionPoapStatus status) {
    _badgeStatuses[status.exhibitionId] = status;
    notifyListeners();
  }

  void setPoapResponse(String exhibitionId, Map<String, dynamic> response) {
    _poapResponses[exhibitionId] = response;
  }

  @override
  ExhibitionPoapStatus? poapStatusFor(String exhibitionId) =>
      _badgeStatuses[exhibitionId];

  @override
  List<Exhibition> get exhibitions => [_exhibition.copyWith(status: status)];

  @override
  List<KubusEvent> programEventsFor(String exhibitionId) => const [_second];

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async =>
      _exhibition.copyWith(status: status);

  String? status;

  @override
  Future<void> recordExhibitionView(String id, {String? source}) async {}

  @override
  Future<List<KubusEvent>> listExhibitionEvents(
    String exhibitionId, {
    bool refresh = true,
    int limit = 50,
    int offset = 0,
  }) async =>
      const [_second];

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(
    String exhibitionId, {
    bool force = false,
  }) async {
    final response = _poapResponses[exhibitionId];
    if (response == null) return _badgeStatuses[exhibitionId];

    final status = ExhibitionPoapStatus.fromJson(response);
    _badgeStatuses[exhibitionId] = status;
    notifyListeners();
    return status;
  }
}

/// The desktop shell's own stack: every pushed page is shown inside it.
class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  final stack = <Widget>[];

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: (screen) => setState(() => stack.add(screen)),
        popScreen: () => setState(stack.removeLast),
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: stack.isNotEmpty,
        child: KeyedSubtree(
          key: ValueKey(stack.length),
          child: stack.lastOrNull ??
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => unawaited(
                    CreatorShellNavigation.openEventDetailWorkspace(
                      context,
                      eventId: _first.id,
                      initialEvent: _first,
                    ),
                  ),
                  child: const Text('Open the event'),
                ),
              ),
        ),
      );
}

void main() {
  late _Events events;
  late _Exhibitions exhibitions;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    events = _Events();
    exhibitions = _Exhibitions();
  });

  tearDown(() {
    events.dispose();
    exhibitions.dispose();
  });

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> press(WidgetTester tester, Finder control) async {
    await tester.ensureVisible(control.first);
    await tester.pump();
    await tester.tap(control.first);
    await settle(tester);
  }

  List<Widget> stackOf(WidgetTester tester) =>
      tester.state<_ShellState>(find.byType(_Shell)).stack;

  /// Lets the credential read of the collaborator list, which has no server
  /// here, run into its own time limit before the test ends.
  Future<void> finish(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 10));

  void expectHosted(WidgetTester tester, Type page, String title, int depth) {
    expect(find.byType(page), findsOneWidget);
    expect(find.text(title), findsWidgets);
    expect(stackOf(tester), hasLength(depth));
    expect(
      Navigator.of(tester.element(find.byType(page))).canPop(),
      isFalse,
      reason: 'the page belongs to the shell, not to a route above it',
    );
  }

  Future<void> openFirst(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool signedIn = false,
  }) async {
    final reportError = FlutterError.onError;
    final renderErrors = await pumpProductSurface(
      tester,
      size: const Size(1440, 1000),
      locale: locale,
      signedInProfile: signedIn ? _signedInProfile() : null,
      extraProviders: [
        ChangeNotifierProvider<EventsProvider>.value(value: events),
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
      ],
      child: const _Shell(),
    );
    FlutterError.onError = reportError;
    expect(renderErrors, isEmpty);
    await press(tester, find.text('Open the event'));
    expectHosted(tester, EventDetailScreen, _first.title, 1);
  }

  testWidgets('event, its exhibition and that exhibition\'s event stay hosted',
      (tester) async {
    await openFirst(tester);

    await press(tester, find.text(_exhibition.title));
    expectHosted(tester, ExhibitionDetailScreen, _exhibition.title, 2);

    await press(tester, find.text(_second.title));
    expectHosted(tester, EventDetailScreen, _second.title, 3);

    await press(tester, find.byKey(const Key('page_back')));
    expectHosted(tester, ExhibitionDetailScreen, _exhibition.title, 2);

    await press(tester, find.byKey(const Key('page_back')));
    expectHosted(tester, EventDetailScreen, _first.title, 1);
    await finish(tester);
  });

  testWidgets('Invite sends the event or the exhibition to somebody',
      (tester) async {
    await openFirst(tester);
    await press(
        tester, find.byKey(const ValueKey<String>('event-invite-action')));
    expect(tester.widget<ShareSheet>(find.byType(ShareSheet)).target.shareId,
        _first.id);
    expect(find.text('Send in message'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ShareSheet))).pop();
    await settle(tester);
    expectHosted(tester, EventDetailScreen, _first.title, 1);

    await press(tester, find.text(_exhibition.title));
    await press(
        tester, find.byKey(const ValueKey<String>('exhibition-invite-action')));
    expect(tester.widget<ShareSheet>(find.byType(ShareSheet)).target.shareId,
        _exhibition.id);
    Navigator.of(tester.element(find.byType(ShareSheet))).pop();
    await settle(tester);
    expectHosted(tester, ExhibitionDetailScreen, _exhibition.title, 2);
    await finish(tester);
  });

  // Nobody but its makers can open a draft: a link to it answers "not found".
  for (final status in const ['draft', 'published']) {
    testWidgets('a $status event and exhibition offer Invite and Share or not',
        (tester) async {
      events.status = status;
      exhibitions.status = status;
      final offered = status == 'draft' ? findsNothing : findsOneWidget;
      await openFirst(tester);
      expect(find.byKey(const ValueKey<String>('event-save-action')),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('event-invite-action')), offered);
      expect(find.byKey(const ValueKey<String>('event-share')), offered);

      await press(tester, find.text(_exhibition.title));
      expect(find.byKey(const ValueKey<String>('exhibition-save-action')),
          findsOneWidget);
      expect(find.byKey(const ValueKey<String>('exhibition-invite-action')),
          offered);
      expect(find.byKey(const ValueKey<String>('exhibition-share')), offered);
      await press(
          tester, find.byKey(const ValueKey<String>('exhibition-more')));
      expect(find.text('Share'), findsNothing);
      expect(find.text('Refresh'), findsWidgets);
      await finish(tester);
    });
  }

  testWidgets('an own draft exhibition is not offered while it is still read',
      (tester) async {
    exhibitions = _OwnDraft();
    final reportError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 1000),
      signedInProfile: _signedInProfile(),
      extraProviders: [
        ChangeNotifierProvider<EventsProvider>.value(value: events),
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
      ],
      child: ExhibitionDetailScreen(exhibitionId: _exhibition.id),
    );
    FlutterError.onError = reportError;
    // The owner's list names it already; only its exact read is on its way.
    expect(find.text(_exhibition.title), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('exhibition-save-action')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('exhibition-invite-action')),
        findsNothing);
    expect(
        find.byKey(const ValueKey<String>('exhibition-share')), findsNothing);
    await finish(tester);
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    testWidgets(
        'linked exhibition badge guidance is shown once (${locale.languageCode})',
        (tester) async {
      exhibitions.setBadgeStatus(_exhibitionBadge(claimed: true));
      await openFirst(tester, locale: locale, signedIn: true);

      final l10n = AppLocalizations.of(
        tester.element(find.byType(EventDetailScreen)),
      )!;
      final aggregationHint = l10n.eventDetailPoapAggregationHint;

      expect(find.text(_badgeTitle), findsOneWidget);
      expect(find.textContaining('KUB8'), findsNothing,
          reason: 'N435: a visitor card does not show organiser badge amounts');
      expect(
        find.text(aggregationHint),
        findsNothing,
        reason: 'claimed exhibition badges need no claim guidance',
      );

      exhibitions.setBadgeStatus(
        _exhibitionBadge(claimed: false, canClaim: true),
      );
      await tester.pump();
      expect(
        find.text(aggregationHint),
        findsOneWidget,
        reason: 'ready guidance appears once across section and card',
      );

      exhibitions.setBadgeStatus(_exhibitionBadge(
        claimed: false,
        eligibilityReason: 'marker_attendance_required',
      ));
      await tester.pump();
      expect(find.text(aggregationHint), findsOneWidget);
      expect(
        find.text(l10n.exhibitionDetailPoapEligibilityAttendanceHint),
        findsOneWidget,
        reason: 'the distinct attendance hint remains on its card',
      );

      await finish(tester);
    });
  }

  testWidgets('N435: the event detail card hides its badge amount',
      (tester) async {
    events.eventBadge = EventPoapStatus.fromJson({
      'eventId': _first.id,
      'claimed': false,
      'poap': {
        'id': 'event-badge',
        'title': 'Event attendance badge',
        'rewardKub8': 24,
        'rarity': 'common',
        'isPoap': true,
      },
    });
    await openFirst(tester, signedIn: true);

    expect(find.byType(PoapDetailCard), findsOneWidget);
    expect(find.text('Event attendance badge'), findsOneWidget);
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: an event visitor card hides organiser badge amounts');
    await finish(tester);
  });

  testWidgets('N435: the exhibition detail card hides its badge amount',
      (tester) async {
    exhibitions.setBadgeStatus(_exhibitionBadge(claimed: false));
    await openFirst(tester, signedIn: true);
    await press(tester, find.text(_exhibition.title));

    expect(find.byType(PoapDetailCard), findsOneWidget);
    expect(find.text(_badgeTitle), findsOneWidget);
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: the exhibition visitor card hides organiser amounts');
    await finish(tester);
  });

  testWidgets(
      'event only shows configured linked exhibition POAPs from API JSON',
      (tester) async {
    events.setLinkedExhibitions(const [
      _missingPoapExhibition,
      _emptyPoapExhibition,
      _configuredPoapExhibition,
    ]);
    exhibitions.setPoapResponse('missing-poap', const {
      'exhibitionId': 'missing-poap',
      'claimed': false,
      'eligibility': {'reason': 'marker_attendance_required'},
    });
    exhibitions.setPoapResponse('empty-poap', const {
      'exhibitionId': 'empty-poap',
      'claimed': false,
      'poap': <String, Object?>{},
      'eligibility': {'reason': 'marker_attendance_required'},
    });
    exhibitions.setPoapResponse('configured-poap', const {
      'exhibitionId': 'configured-poap',
      'claimed': false,
      'poap': {
        'id': 'configured-badge-id',
        'code': 'configured-badge-code',
        'title': 'Configured badge detail',
        'rewardKub8': 24,
        'rarity': 'common',
        'isPoap': true,
      },
      'eligibility': {'reason': 'marker_attendance_required'},
    });

    await openFirst(tester, signedIn: true);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;

    expect(find.byType(PoapDetailCard), findsOneWidget);
    final detail = tester.widget<PoapDetailCard>(find.byType(PoapDetailCard));
    expect(detail.title, _configuredPoapExhibition.title);
    expect(find.text('Configured badge detail'), findsOneWidget);
    expect(find.textContaining('KUB8'), findsNothing,
        reason: 'N435: an event page card does not show the badge amount');
    expect(find.textContaining('configured-badge-id'), findsNothing);
    expect(find.textContaining('configured-badge-code'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PoapDetailCard),
        matching: find.textContaining('POAP'),
      ),
      findsNothing,
    );
    expect(
      find.ancestor(
        of: find.byType(PoapDetailCard),
        matching: find.byType(DetailCard),
      ),
      findsNothing,
      reason: 'attendance details are a flat section in the page columns',
    );
    expect(find.text(l10n.exhibitionDetailPoapTitle), findsOneWidget);
    expect(find.text(l10n.eventDetailPoapAggregationHint), findsOneWidget);
    await finish(tester);
  });

  testWidgets('event omits the linked POAP section when no badge is configured',
      (tester) async {
    events.setLinkedExhibitions(const [
      _missingPoapExhibition,
      _emptyPoapExhibition,
    ]);
    exhibitions.setPoapResponse('missing-poap', const {
      'exhibitionId': 'missing-poap',
      'claimed': false,
      'eligibility': {'reason': 'marker_attendance_required'},
    });
    exhibitions.setPoapResponse('empty-poap', const {
      'exhibitionId': 'empty-poap',
      'claimed': false,
      'poap': <String, Object?>{},
      'eligibility': {'reason': 'marker_attendance_required'},
    });

    await openFirst(tester, signedIn: true);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(EventDetailScreen)),
    )!;

    expect(find.byType(PoapDetailCard), findsNothing);
    expect(find.text(l10n.exhibitionDetailPoapTitle), findsNothing);
    expect(find.text(l10n.eventDetailPoapAggregationHint), findsNothing);
    await finish(tester);
  });
}
