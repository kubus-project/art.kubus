import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final failedSource in ['artworks', 'art feed']) {
    testWidgets(
        'desktop Trending keeps results and retries only the failed $failedSource source',
        (tester) async {
      var artworksFailed = failedSource == 'artworks';
      var artFeedFailed = failedSource == 'art feed';
      var artworkRetries = 0;
      var artFeedRetries = 0;

      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StatefulBuilder(builder: (context, setState) {
            return HomeReadResults(
              content: const Text('Results from the answered source'),
              failed: artworksFailed || artFeedFailed,
              retry: () => retryFailedDesktopHomeSources(
                artworksFailed: artworksFailed,
                artFeedFailed: artFeedFailed,
                refreshArtworks: () {
                  artworkRetries++;
                  setState(() => artworksFailed = false);
                },
                refreshArtFeed: () {
                  artFeedRetries++;
                  setState(() => artFeedFailed = false);
                },
              ),
            );
          }),
        ),
      ));

      final l10n =
          AppLocalizations.of(tester.element(find.byType(HomeReadResults)))!;
      expect(find.text('Results from the answered source'), findsOneWidget);
      expect(
          find.text(l10n.commonDidNotLoad, findRichText: true), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);

      await tester.tap(find.text(l10n.commonRetry));
      await tester.pumpAndSettle();

      expect(artworkRetries, failedSource == 'artworks' ? 1 : 0);
      expect(artFeedRetries, failedSource == 'art feed' ? 1 : 0);
      expect(find.text('Results from the answered source'), findsOneWidget);
      expect(
          find.text(l10n.commonDidNotLoad, findRichText: true), findsNothing);
      expect(find.text(l10n.commonRetry), findsNothing);
    });
  }
}
