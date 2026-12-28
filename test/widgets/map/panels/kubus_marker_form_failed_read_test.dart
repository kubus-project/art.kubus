import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/utils/map_marker_subject_loader.dart';
import 'package:art_kubus/widgets/map/panels/kubus_marker_form_content.dart';
import 'package:art_kubus/widgets/map/panels/kubus_marker_form_content_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  final l10n = AppLocalizationsEn();
  const failed = MarkerSubjectData(
    artworks: [],
    exhibitions: [],
    institutions: [],
    events: [],
    delegates: [],
    failed: {MarkerSubjectType.artwork},
  );
  const empty = MarkerSubjectData(
    artworks: [],
    exhibitions: [],
    institutions: [],
    events: [],
    delegates: [],
  );

  testWidgets('a failed read has one way to try again', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var answer = failed;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusMarkerFormContent(
            subjectData: failed,
            onRefreshSubjects: ({bool force = false}) async => answer,
            initialPosition: const LatLng(46.05, 14.5),
            initialSubjectType: MarkerSubjectType.artwork,
            onSubmit: (_) async {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(MarkerRefresh), findsNothing);

    answer = empty;
    await tester.ensureVisible(find.text(l10n.commonRetry));
    await tester.pump();
    await tester.tap(find.text(l10n.commonRetry));
    await tester.pumpAndSettle();
    expect(find.text(l10n.commonDidNotLoad), findsNothing);
    expect(find.byType(MarkerRefresh), findsOneWidget);
  });

  testWidgets('a failed read of the works does not say there are none',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final institution = Institution(
      id: 'venue-1',
      name: 'City gallery',
      description: '',
      type: 'gallery',
      address: '',
      latitude: 46.05,
      longitude: 14.5,
      contactEmail: '',
      website: '',
      stats: InstitutionStats(
        totalVisitors: 0,
        activeEvents: 0,
        artworkViews: 0,
        revenue: 0,
        visitorGrowth: 0,
        revenueGrowth: 0,
      ),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusMarkerFormContent(
            subjectData: MarkerSubjectData(
              artworks: const [],
              exhibitions: const [],
              institutions: [institution],
              events: const [],
              delegates: const [],
              failed: const {MarkerSubjectType.artwork},
            ),
            onRefreshSubjects: ({bool force = false}) async => null,
            initialPosition: const LatLng(46.05, 14.5),
            initialSubjectType: MarkerSubjectType.institution,
            onSubmit: (_) async {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('City gallery'), findsWidgets);
    expect(
        find.text(l10n.mapMarkerDialogNoArEnabledArtworksHint), findsNothing);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(MarkerRefresh), findsNothing);
  });

  testWidgets('a failed refresh keeps the choices that were read, and says so',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final institution = Institution(
      id: 'venue-1',
      name: 'City gallery',
      description: '',
      type: 'gallery',
      address: '',
      latitude: 46.05,
      longitude: 14.5,
      contactEmail: '',
      website: '',
      stats: InstitutionStats(
        totalVisitors: 0,
        activeEvents: 0,
        artworkViews: 0,
        revenue: 0,
        visitorGrowth: 0,
        revenueGrowth: 0,
      ),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusMarkerFormContent(
            subjectData: MarkerSubjectData(
              artworks: const [],
              exhibitions: const [],
              institutions: [institution],
              events: const [],
              delegates: const [],
              failed: const {MarkerSubjectType.institution},
            ),
            onRefreshSubjects: ({bool force = false}) async => null,
            initialPosition: const LatLng(46.05, 14.5),
            initialSubjectType: MarkerSubjectType.institution,
            onSubmit: (_) async {},
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('City gallery'), findsWidgets);
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    expect(find.byType(MarkerRefresh), findsNothing);
  });
}
