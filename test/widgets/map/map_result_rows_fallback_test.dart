import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/media_failure_registry.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/programme_cover_fallback.dart';
import 'package:art_kubus/widgets/map/map_result_rows.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/search/kubus_search_result_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _recordsWithoutPictures = [
  KubusSearchResult(
    label: 'Artwork',
    id: 'artwork-1',
    kind: KubusSearchResultKind.artwork,
  ),
  KubusSearchResult(
    label: 'Event',
    id: 'event-1',
    kind: KubusSearchResultKind.event,
  ),
  KubusSearchResult(
    label: 'Exhibition',
    id: 'exhibition-1',
    kind: KubusSearchResultKind.exhibition,
  ),
];

Future<void> _mount(
    WidgetTester tester, List<KubusSearchResult> results) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: MapSearchSheet(
        results: results,
        select: (_) {},
        loading: false,
        onDismiss: () {},
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => KubusMediaFailureRegistry.shared.clear());
  tearDown(() => KubusMediaFailureRegistry.shared.clear());

  testWidgets('map rows show each record drawing when the picture is absent',
      (tester) async {
    await _mount(tester, _recordsWithoutPictures);

    expect(find.byType(ArtworkCoverFallback), findsOneWidget);
    expect(find.byType(ProgrammeCoverFallback), findsNWidgets(2));
    expect(
      tester
          .widget<ArtworkCoverFallback>(find.byType(ArtworkCoverFallback))
          .recordId,
      'artwork-1',
    );
    expect(
      tester
          .widgetList<ProgrammeCoverFallback>(
              find.byType(ProgrammeCoverFallback))
          .map((fallback) => fallback.kind)
          .toSet(),
      {ProgrammeCoverKind.event, ProgrammeCoverKind.exhibition},
    );
    expect(
      tester
          .widgetList<KubusSearchResultRow>(find.byType(KubusSearchResultRow))
          .map((row) => row.size),
      everyElement(77),
    );
  });

  testWidgets('map rows show each record drawing when its picture fails',
      (tester) async {
    final results = _recordsWithoutPictures
        .map((result) => KubusSearchResult(
              label: result.label,
              id: result.id,
              kind: result.kind,
              data: const {'imageUrl': 'https://example.com/broken.png'},
            ))
        .toList(growable: false);

    await _mount(tester, results);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }

    expect(KubusMediaFailureRegistry.shared.length, greaterThan(0));
    expect(find.byType(ArtworkCoverFallback), findsOneWidget);
    expect(find.byType(ProgrammeCoverFallback), findsNWidgets(2));
    expect(
      tester
          .widgetList<ProgrammeCoverFallback>(
              find.byType(ProgrammeCoverFallback))
          .map((fallback) => fallback.kind)
          .toSet(),
      {ProgrammeCoverKind.event, ProgrammeCoverKind.exhibition},
    );
  });

  testWidgets('nothing found: Close starts where the sentence starts',
      (tester) async {
    await _mount(tester, const []);

    final l10n =
        AppLocalizations.of(tester.element(find.byType(MapSearchSheet)))!;
    final sentence = find.text(l10n.mapNoSuggestions);
    final close = find.text(l10n.commonClose);
    final link = find.byType(KubusFlatLink);
    final button = find.ancestor(of: close, matching: find.byType(TextButton));
    final sentenceRect = tester.getRect(sentence);
    final closeRect = tester.getRect(close);
    final buttonRect = tester.getRect(button);
    final style = tester.widget<TextButton>(button).style!;

    expect(link, findsOneWidget);
    expect(buttonRect.left, sentenceRect.left);
    expect(closeRect.left, sentenceRect.left);
    expect(buttonRect.height, greaterThanOrEqualTo(48));
    expect(style.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
    expect(style.textStyle!.resolve({})!.decoration, TextDecoration.underline);
  });
}
