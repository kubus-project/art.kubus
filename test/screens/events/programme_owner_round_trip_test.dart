import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/product_surface_harness.dart';

class _Events extends EventsProvider {
  _Events(this.record);

  KubusEvent record;
  List<KubusEvent> managed = const <KubusEvent>[];

  @override
  ManagedEventsState get managedState => ManagedEventsState.ready;

  @override
  List<KubusEvent> get managedEvents => managed;

  @override
  Future<void> loadManaged({required String? accountId}) async {}

  @override
  List<KubusEvent> get events => [record];

  // As in the real provider: the loaded record, the only source of rights.
  @override
  KubusEvent? eventById(String id) => id == record.id ? record : null;

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) async =>
      id == record.id ? record : null;

  @override
  Future<EventPoapStatus?> fetchEventPoap(String id,
          {bool force = false}) async =>
      null;

  @override
  Future<List<Exhibition>> loadEventExhibitions(String id,
          {bool refresh = true, int limit = 50, int offset = 0}) async =>
      const [];
}

class _Exhibitions extends ExhibitionsProvider {
  _Exhibitions(this.record);

  Exhibition record;
  bool failProgramLoad = false;
  final linkedEventIds = <String>[];

  @override
  List<Exhibition> get exhibitions => [record];

  @override
  Exhibition? exhibitionById(String id) => id == record.id ? record : null;

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) async =>
      id == record.id ? record : null;

  @override
  Future<List<KubusEvent>> listExhibitionEvents(String id,
      {bool refresh = true, int limit = 50, int offset = 0}) async {
    if (failProgramLoad) throw StateError('synthetic program failure');
    return const [];
  }

  @override
  Future<void> linkExhibitionEvents(
    String exhibitionId,
    List<String> eventIds, {
    String? relationType,
    int? sortOrder,
  }) async {
    linkedEventIds.addAll(eventIds);
  }

  @override
  Future<ExhibitionPoapStatus?> fetchExhibitionPoap(String id,
          {bool force = false}) async =>
      null;
}

class _RailRoundTrip extends StatefulWidget {
  const _RailRoundTrip({required this.label, required this.page});

  final String label;
  final Widget page;

  @override
  State<_RailRoundTrip> createState() => _RailRoundTripState();
}

class _RailRoundTripState extends State<_RailRoundTrip> {
  bool _pageOpen = true;

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () => setState(() => _pageOpen = false),
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: _pageOpen,
        isPublicEntityView: true,
        child: _pageOpen
            ? DesktopSubScreen(title: widget.label, child: widget.page)
            : Scaffold(
                body: Center(
                  child: TextButton(
                    key: ValueKey<String>('rail-open-${widget.label}'),
                    onPressed: () => setState(() => _pageOpen = true),
                    child: Text(widget.label),
                  ),
                ),
              ),
      );
}

UserProfile _profile(String accountId) => UserProfile.fromJson({
      'id': 'profile-$accountId',
      'userId': accountId,
      'displayName': accountId,
    });

// The collaborators panel keeps its loading squares moving while its request is
// open, and no request ends in a widget test: wait a fixed time instead.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 40; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder _section(String title) => find.byWidgetPredicate(
    (widget) => widget is KubusSquareTitle && widget.title == title);

void main() {
  testWidgets(
      'event owner returns from the rail with edit access only for them',
      (tester) async {
    final events = _Events(const KubusEvent(
      id: 'owner-event',
      title: 'Owner event',
      myRole: 'owner',
    ));
    expect(
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        signedInProfile: _profile('owner-account'),
        extraProviders: [
          ChangeNotifierProvider<EventsProvider>.value(value: events),
        ],
        child: _RailRoundTrip(
          label: 'Event',
          page: EventDetailScreen(
            eventId: events.record.id,
            initialEvent: events.record,
          ),
        ),
      ),
      isEmpty,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(EventDetailScreen)))!;
    final edit = find.byTooltip(l10n.eventCreatorShellEditTitle);
    expect(edit, findsOneWidget);

    await tester.tap(find.byKey(const Key('page_back')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('rail-open-Event')));
    await _settle(tester);
    expect(edit, findsOneWidget);

    events.record = const KubusEvent(
      id: 'owner-event',
      title: 'Owner event',
      myRole: 'viewer',
    );
    events.notifyListeners();
    final profile =
        tester.element(find.byType(EventDetailScreen)).read<ProfileProvider>();
    profile.setCurrentUser(_profile('another-account'));
    await _settle(tester);
    expect(edit, findsNothing);
    profile.signOut();
    await _settle(tester);
    expect(edit, findsNothing);
  });

  testWidgets(
      'exhibition owner returns from the rail with edit access only for them',
      (tester) async {
    final exhibitions = _Exhibitions(const Exhibition(
      id: 'owner-exhibition',
      title: 'Owner exhibition',
      myRole: 'owner',
    ));
    expect(
      await pumpProductSurface(
        tester,
        size: const Size(1440, 900),
        signedInProfile: _profile('owner-account'),
        extraProviders: [
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
        ],
        child: _RailRoundTrip(
          label: 'Exhibition',
          page: ExhibitionDetailScreen(
            exhibitionId: exhibitions.record.id,
            initialExhibition: exhibitions.record,
          ),
        ),
      ),
      isEmpty,
    );
    final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionDetailScreen)))!;
    final edit = find.text(l10n.commonEdit);
    expect(edit, findsOneWidget);
    expect(_section(l10n.exhibitionDetailProgramTitle), findsOneWidget);
    expect(find.text(l10n.exhibitionDetailProgramLinkEvent), findsOneWidget);

    await tester.tap(find.byKey(const Key('page_back')));
    await _settle(tester);
    await tester
        .tap(find.byKey(const ValueKey<String>('rail-open-Exhibition')));
    await _settle(tester);
    expect(edit, findsOneWidget);

    exhibitions.record = const Exhibition(
      id: 'owner-exhibition',
      title: 'Owner exhibition',
      myRole: 'viewer',
    );
    exhibitions.notifyListeners();
    final profile = tester
        .element(find.byType(ExhibitionDetailScreen))
        .read<ProfileProvider>();
    profile.setCurrentUser(_profile('another-account'));
    await _settle(tester);
    expect(edit, findsNothing);
    profile.signOut();
    await _settle(tester);
    expect(edit, findsNothing);
    expect(_section(l10n.exhibitionDetailProgramTitle), findsNothing);
    expect(find.text(l10n.exhibitionDetailProgramEmpty), findsNothing);
  });

  testWidgets('exhibition programme failure stays in the section with Retry',
      (tester) async {
    final exhibitions = _Exhibitions(const Exhibition(
      id: 'failed-program-exhibition',
      title: 'Failed programme exhibition',
    ))
      ..failProgramLoad = true;
    expect(
      await pumpProductSurface(
        tester,
        child: ExhibitionDetailScreen(
          exhibitionId: exhibitions.record.id,
          initialExhibition: exhibitions.record,
        ),
        extraProviders: [
          ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
        ],
      ),
      isEmpty,
    );
    final l10n = AppLocalizations.of(
        tester.element(find.byType(ExhibitionDetailScreen)))!;
    expect(_section(l10n.exhibitionDetailProgramTitle), findsOneWidget);
    // Programme ruling 14: the failed part names itself.
    expect(find.text(l10n.programmeProgramLoadFailed), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.text(l10n.exhibitionDetailProgramEmpty), findsNothing);
  });

  testWidgets('exhibition detail offers an event from the managed list',
      (tester) async {
    final events = _Events(const KubusEvent(
      id: 'public-event',
      title: 'Unrelated public event',
      myRole: 'viewer',
    ))
      ..managed = const <KubusEvent>[
        KubusEvent(
          id: 'managed-event-outside-public-list',
          title: 'Managed event outside public list',
          myRole: 'owner',
        ),
      ];
    final exhibitions = _Exhibitions(const Exhibition(
      id: 'owner-exhibition',
      title: 'Owner exhibition',
      myRole: 'owner',
    ));
    final priorOnError = FlutterError.onError;
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      signedInProfile: _profile('owner-account'),
      extraProviders: [
        ChangeNotifierProvider<EventsProvider>.value(value: events),
        ChangeNotifierProvider<ExhibitionsProvider>.value(value: exhibitions),
      ],
      child: ExhibitionDetailScreen(
        exhibitionId: exhibitions.record.id,
        initialExhibition: exhibitions.record,
      ),
    );
    // The harness keeps errors to itself; a failed expectation must show.
    FlutterError.onError = priorOnError;
    final l10n = AppLocalizations.of(
      tester.element(find.byType(ExhibitionDetailScreen)),
    )!;
    await _settle(tester);
    final attach = find.text(l10n.exhibitionDetailProgramLinkEvent);
    await tester.ensureVisible(attach);
    await tester.tap(attach);
    await _settle(tester);
    expect(find.text('Managed event outside public list'), findsOneWidget);
    expect(find.text('Unrelated public event'), findsNothing);
    await tester.tap(find.text('Managed event outside public list'));
    await tester.pump();
    await tester.tap(find.text(l10n.commonLink));
    await _settle(tester);
    expect(exhibitions.linkedEventIds, ['managed-event-outside-public-list']);
    expect(tester.takeException(), isNull);
  });
}
