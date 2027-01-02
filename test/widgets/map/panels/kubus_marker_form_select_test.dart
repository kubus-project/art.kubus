import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/utils/map_marker_subject_loader.dart';
import 'package:art_kubus/widgets/map/panels/kubus_marker_form_content.dart';
import 'package:art_kubus/widgets/common/kubus_dropdown.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../../support/qa_font_loader.dart';

Institution _place(String id, String name) => Institution.fromJson({
      'id': id,
      'name': name,
      'description': '',
      'type': 'museum',
      'address': 'Ljubljana',
      'latitude': 46.05,
      'longitude': 14.5,
      'contactEmail': '',
      'website': '',
      'stats': {
        'totalVisitors': 0,
        'activeEvents': 0,
        'artworkViews': 0,
        'revenue': 0.0,
        'visitorGrowth': 0.0,
        'revenueGrowth': 0.0,
      },
      'createdAt': '2020-01-01T00:00:00.000Z',
    });

void main() {
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('selected distance stays on the row baseline', (tester) async {
    tester.view.physicalSize = const Size(850, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final title = TextEditingController();
    final description = TextEditingController();
    final category = TextEditingController();
    final radius = TextEditingController(text: '50');
    addTearDown(title.dispose);
    addTearDown(description.dispose);
    addTearDown(category.dispose);
    addTearDown(radius.dispose);

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MarkerComposer(
          formKey: GlobalKey<FormState>(),
          subject: MarkerSubjectType.streetArt,
          types: const {MarkerSubjectType.streetArt},
          changeSubject: (_) {},
          layer: ArtMarkerType.artwork,
          layers: const {ArtMarkerType.artwork},
          changeLayer: (_) {},
          title: title,
          description: description,
          category: category,
          link: const SizedBox.shrink(),
          placement: const SizedBox.shrink(),
          coordinates: '46.05, 14.5',
          radius: radius,
          flags: const [],
          submit: () {},
          submitLabel: 'Save',
          showHeader: false,
          scrollable: false,
          gutter: false,
        ),
      ),
    ));
    await tester.pump();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(MarkerComposer)))!;
    final selected = find.text(l10n.commonDistanceM(50));
    final neighbor = find.text(l10n.commonDistanceM(30));
    expect(
      tester.getSize(selected).height,
      closeTo(tester.getSize(neighbor).height, 0.1),
    );
    expect(
      tester.getCenter(selected).dy,
      closeTo(tester.getCenter(neighbor).dy, 0.1),
    );
  });

  testWidgets('the list of places stands like the fields around it',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final l10n = AppLocalizationsEn();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: KubusMarkerFormContent(
          subjectData: MarkerSubjectData(
            artworks: const [],
            exhibitions: const [],
            institutions: [
              _place('a', 'National Gallery'),
              _place('b', 'MGLC')
            ],
            events: const [],
            delegates: const [],
          ),
          onRefreshSubjects: ({bool force = false}) async => null,
          initialPosition: const LatLng(46.05, 14.5),
          initialSubjectType: MarkerSubjectType.institution,
          allowedSubjectTypes: const {MarkerSubjectType.institution},
          onSubmit: (_) async {},
          onCancel: () {},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));

    final frame = tester.getRect(find.ancestor(
        of: find.byWidgetPredicate((w) => w is KubusDropdown),
        matching: find.byType(MarkerFieldFrame)));
    final list =
        tester.getRect(find.byWidgetPredicate((w) => w is KubusDropdown));
    final title = tester.getSize(find.byType(InputDecorator).at(1));
    final opener = tester.getRect(find
        .ancestor(
            of: find.text(l10n.mapMarkerLinkExisting),
            matching: find.byType(CustomPaint))
        .first);
    final note =
        tester.getRect(find.text(l10n.mapMarkerDialogNoArEnabledArtworksHint));

    expect(list.height, closeTo(title.height, 0.01));
    expect(frame.top - opener.bottom, closeTo(13, 0.01));
    expect(note.top - list.bottom, closeTo(13, 0.01));
  });

  testWidgets('the sentence about street art stands clear of the choices',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final l10n = AppLocalizationsEn();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: KubusMarkerFormContent(
          subjectData: MarkerSubjectData(
            artworks: const [],
            exhibitions: const [],
            institutions: const [],
            events: const [],
            delegates: const [],
          ),
          onRefreshSubjects: ({bool force = false}) async => null,
          initialPosition: const LatLng(46.05, 14.5),
          initialSubjectType: MarkerSubjectType.streetArt,
          allowedSubjectTypes: const {
            MarkerSubjectType.streetArt,
            MarkerSubjectType.institution,
          },
          onSubmit: (_) async {},
          onCancel: () {},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text(l10n.mapMarkerLinkExisting));
    await tester.pump(const Duration(milliseconds: 300));

    final choices = tester.getRect(find.descendant(
        of: find.byType(MarkerLinkOptions), matching: find.byType(Wrap)));
    final note = tester.getRect(find.text(l10n.mapMarkerDialogStreetArtHint));
    expect(note.top - choices.bottom, closeTo(13, 0.01));
  });
}
