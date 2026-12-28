import 'package:art_kubus/features/map/shared/map_marker_overlay_actions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/saved_items_provider.dart';
import 'package:art_kubus/widgets/common/kubus_marker_overlay_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('unknown artwork counts have icon-only marker actions',
      (tester) async {
    late List<MarkerOverlayActionSpec> actions;
    late AppLocalizations l10n;
    final marker = ArtMarker(
      id: 'marker-unknown-counts',
      name: 'Unknown counts',
      description: '',
      position: const LatLng(0, 0),
      type: ArtMarkerType.artwork,
      createdAt: DateTime.utc(2020),
      createdBy: 'fixture',
    );
    final artwork = Artwork(
      id: 'unknown-counts',
      title: 'Unknown counts',
      artist: 'Maker',
      description: '',
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: DateTime.utc(2020),
      hasCreatedAt: false,
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ArtworkProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => SavedItemsProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              actions = buildMarkerOverlayActions(
                context: context,
                marker: marker,
                artwork: artwork,
                event: null,
                exhibition: null,
                canPresentExhibition: false,
                baseColor: Colors.blue,
                sourceScreen: 'unknown-facts-test',
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    final likes = actions.singleWhere((action) => action.id == 'marker_like');
    final comments =
        actions.singleWhere((action) => action.id == 'marker_comments');
    expect(likes.label, isEmpty);
    expect(likes.showLabelWhenCompact, isFalse);
    expect(likes.semanticsLabel, l10n.commonLikes);
    expect(comments.label, isEmpty);
    expect(comments.semanticsLabel, l10n.commonComments);
  });
}
