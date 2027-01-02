import 'dart:async';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/utils/app_color_utils.dart';

import '../../support/product_surface_harness.dart';

const _event = KubusEvent(
  id: 'kind-colour-event',
  title: 'Kind colour event',
  status: 'published',
);

const _exhibition = Exhibition(
  id: 'kind-colour-exhibition',
  title: 'Kind colour exhibition',
  status: 'published',
);

class _PendingEvents extends EventsProvider {
  _PendingEvents(this.pending);

  final Completer<KubusEvent?> pending;

  @override
  Future<KubusEvent?> fetchEvent(String id, {bool force = false}) =>
      pending.future;
}

class _PendingExhibitions extends ExhibitionsProvider {
  _PendingExhibitions(this.pending);

  final Completer<Exhibition?> pending;

  @override
  Future<Exhibition?> fetchExhibition(String id, {bool force = false}) =>
      pending.future;
}

Future<(Color, Color)> _readKindSquareColor(
  WidgetTester tester, {
  required Widget page,
  required bool event,
  required Brightness brightness,
  required Color eventRoleOverride,
  required Color exhibitionRoleOverride,
}) async {
  final screenType = event ? EventDetailScreen : ExhibitionDetailScreen;
  final previousErrorHandler = FlutterError.onError;
  late final List<String> errors;
  try {
    errors = await pumpProductSurface(
      tester,
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final roles = KubusColorRoles.of(context).copyWith(
            event: eventRoleOverride,
            exhibition: exhibitionRoleOverride,
          );
          return Theme(
            data: theme.copyWith(
              extensions: [roles],
            ),
            child: page,
          );
        },
      ),
      brightness: brightness,
      settle: const Duration(seconds: 2),
    );
  } finally {
    FlutterError.onError = previousErrorHandler;
  }
  expect(errors, isEmpty);

  final screen = find.byType(screenType);
  final context = tester.element(screen);
  final l10n = AppLocalizations.of(context)!;
  final label = event ? l10n.mapMarkerSubjectTypeEvent : l10n.commonExhibition;
  final labelText =
      find.descendant(of: screen, matching: find.text(label)).first;
  // R77: both records name their kind on the same wrapping line.
  final header =
      find.ancestor(of: labelText, matching: find.byType(Wrap)).first;
  final square = find.descendant(
    of: header,
    matching: find.byWidgetPredicate(
      (widget) => widget is ColoredBox && widget.child is SizedBox,
    ),
  );
  expect(square, findsOneWidget);

  final coloredBox = tester.widget<ColoredBox>(square);
  final roles = KubusColorRoles.of(context);
  return (
    coloredBox.color,
    event ? roles.event : roles.exhibition,
  );
}

void main() {
  // The record reads load the stored session first; without a mock the secure
  // storage plugin never answers in a widget test.
  setUp(() {
    // A store of its own: a read left in an earlier test's fake clock would
    // never finish in this one.
    BackendApiService().resetCredentialStoreForTesting();
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  testWidgets('event and exhibition kind squares use their theme roles',
      (tester) async {
    for (final brightness in <Brightness>[
      Brightness.light,
      Brightness.dark,
    ]) {
      final defaultRoles = brightness == Brightness.dark
          ? KubusColorRoles.dark
          : KubusColorRoles.light;
      final r42Coral = brightness == Brightness.dark
          ? const Color(0xFFFF6B6B)
          : const Color(0xFFE53935);
      final expectedExhibitionViolet = brightness == Brightness.dark
          ? const Color(0xFFB39DDB)
          : const Color(0xFF673AB7);
      expect(
        brightness == Brightness.dark
            ? KubusColors.errorDark
            : KubusColors.error,
        r42Coral,
        reason: '$brightness keeps the existing error coral value',
      );
      expect(defaultRoles.event, r42Coral,
          reason: '$brightness keeps the R42 event coral');
      expect(defaultRoles.exhibition, expectedExhibitionViolet,
          reason: '$brightness keeps the exhibition violet role');
      expect(defaultRoles.statCoral, r42Coral,
          reason: '$brightness keeps the existing chart/error coral');

      const eventOverride = Color(0xFF245A49);
      const exhibitionOverride = Color(0xFF6650A4);
      final (eventColor, eventRole) = await _readKindSquareColor(
        tester,
        page: const EventDetailScreen(
          eventId: 'kind-colour-event',
          initialEvent: _event,
        ),
        event: true,
        brightness: brightness,
        eventRoleOverride: eventOverride,
        exhibitionRoleOverride: exhibitionOverride,
      );
      expect(eventColor, eventRole, reason: '$brightness event role');
      expect(eventRole, eventOverride,
          reason: '$brightness event kind reads the event role');
      final eventRoles = KubusColorRoles.of(
        tester.element(find.byType(EventDetailScreen)),
      );
      expect(eventRoles.statCoral, r42Coral,
          reason: 'existing chart/error coral stays unchanged');
      expect(eventRole, isNot(eventRoles.statCoral));
      const chartCoralOverride = Color(0xFFB36B20);
      final markerRoles = eventRoles.copyWith(statCoral: chartCoralOverride);
      expect(
        AppColorUtils.markerSubjectColor(
          markerType: 'event',
          scheme: Theme.of(tester.element(find.byType(EventDetailScreen)))
              .colorScheme,
          roles: markerRoles,
        ),
        eventOverride,
        reason: '$brightness event markers use event, not statCoral',
      );

      final (exhibitionColor, exhibitionRole) = await _readKindSquareColor(
        tester,
        page: const ExhibitionDetailScreen(
          exhibitionId: 'kind-colour-exhibition',
          initialExhibition: _exhibition,
        ),
        event: false,
        brightness: brightness,
        eventRoleOverride: eventOverride,
        exhibitionRoleOverride: exhibitionOverride,
      );
      expect(exhibitionColor, exhibitionRole,
          reason: '$brightness exhibition role');
      expect(exhibitionRole, exhibitionOverride,
          reason: '$brightness exhibition kind reads the exhibition role');
      expect(eventColor, isNot(exhibitionColor),
          reason: '$brightness kinds remain visually distinct');
    }
  });

  testWidgets('loading event and exhibition pages each say their kind once',
      (tester) async {
    Future<void> checkLoadingKind({
      required Widget page,
      required Type screenType,
      required String Function(AppLocalizations) labelFor,
    }) async {
      final eventPending = Completer<KubusEvent?>();
      final exhibitionPending = Completer<Exhibition?>();
      final events = _PendingEvents(eventPending);
      final exhibitions = _PendingExhibitions(exhibitionPending);
      try {
        final errors = await pumpProductSurface(
          tester,
          child: page,
          settle: const Duration(milliseconds: 400),
          extraProviders: [
            ChangeNotifierProvider<EventsProvider>.value(value: events),
            ChangeNotifierProvider<ExhibitionsProvider>.value(
              value: exhibitions,
            ),
          ],
        );
        expect(errors, isEmpty);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(screenType)),
        )!;
        expect(find.text(labelFor(l10n)), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        if (!eventPending.isCompleted) eventPending.complete(null);
        if (!exhibitionPending.isCompleted) exhibitionPending.complete(null);
        await tester.pump();
        events.dispose();
        exhibitions.dispose();
      }
    }

    await checkLoadingKind(
      page: const EventDetailScreen(eventId: 'pending-event'),
      screenType: EventDetailScreen,
      labelFor: (l10n) => l10n.mapMarkerSubjectTypeEvent,
    );
    await checkLoadingKind(
      page: const ExhibitionDetailScreen(exhibitionId: 'pending-exhibition'),
      screenType: ExhibitionDetailScreen,
      labelFor: (l10n) => l10n.commonExhibition,
    );
  });
}
