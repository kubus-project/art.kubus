import 'dart:async';

import 'package:art_kubus/features/spatial/spatial_capture_target_picker.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _ArtworkApi implements ArtworkBackendApi {
  _ArtworkApi(this.readArtworks);

  final Future<List<Artwork>> Function() readArtworks;
  int reads = 0;

  @override
  Future<List<Artwork>> getArtworks({
    String? category,
    bool? arEnabled,
    int page = 1,
    int limit = 20,
    String? walletAddress,
    bool includePrivateForWallet = false,
    List<String>? ids,
    bool mine = false,
    String? authorProfileId,
  }) {
    reads++;
    return readArtworks();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('empty is shown only after a successful artwork read',
      (tester) async {
    final result = Completer<List<Artwork>>();
    final api = _ArtworkApi(() => result.future);
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<ArtworkProvider>.value(
      value: provider,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: SpatialCaptureTargetPicker()),
      ),
    ));

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(api.reads, 0,
        reason: 'the picker observes the centrally owned provider read');
    expect(find.text(l10n.spatialTargetNoArtworksTitle), findsNothing,
        reason: 'an empty cache is not a successful empty result');

    final loading = provider.loadArtworks();
    await tester.pump();
    expect(api.reads, 1);
    result.complete(const <Artwork>[]);
    await loading;
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    expect(find.text(l10n.spatialTargetNoArtworksTitle), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a failed artwork read offers Retry instead of saying empty',
      (tester) async {
    final api =
        _ArtworkApi(() => Future<List<Artwork>>.error(StateError('offline')));
    final provider = ArtworkProvider(backendApi: api);
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<ArtworkProvider>.value(
      value: provider,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: SpatialCaptureTargetPicker()),
      ),
    ));
    await provider.loadArtworks();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();

    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    expect(find.text(l10n.commonDidNotLoad), findsOneWidget);
    expect(find.text(l10n.spatialTargetNoArtworksTitle), findsNothing);
    expect(find.text(l10n.commonRetry), findsOneWidget);
    await tester.tap(find.text(l10n.commonRetry));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
    expect(api.reads, 2, reason: 'Retry starts a new artwork read');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
