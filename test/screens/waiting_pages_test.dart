import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/profile_package.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/art_detail_screen.dart';
import 'package:art_kubus/screens/community/user_profile_screen.dart';
import 'package:art_kubus/services/public_entity_load_outcome.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/public_entity_outcome_fakes.dart';

/// A page that is still being read has Back where the loaded page has it, and
/// its mark on the page's margin, never at the window's edge.
void main() {
  final back = find.byKey(const Key('page_back'));
  final mark = find.byType(KubusPageLoading);

  Future<void> open(
    WidgetTester tester,
    Widget page, {
    required Size size,
    double clock = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: clock);
    tester.view.viewPadding = FakeViewPadding(top: clock);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => page),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final (size, clock, at) in const [
    (Size(390, 844), 0.0, Offset(21, 34)),
    (Size(390, 844), 59.0, Offset(21, 67)),
    (Size(834, 1112), 0.0, Offset(40, 40)),
  ]) {
    testWidgets('a person, ${size.width} with a clock of $clock',
        (tester) async {
      final read = Completer<PublicEntityLoadOutcome<ProfileCriticalPackage>>();
      await open(
        tester,
        ChangeNotifierProvider(
          create: (_) => ThemeProvider(),
          child: UserProfileScreen(
            userId: 'FrameProfileWallet1111111111111111111111',
            initialCriticalPackageFuture: read.future,
          ),
        ),
        size: size,
        clock: clock,
      );
      expect(tester.getTopLeft(back), at);
      expect(tester.getTopLeft(mark), at + const Offset(0, 48 + 34));
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('an artwork, ${size.width} with a clock of $clock',
        (tester) async {
      final server = HeldArtworkBackendApi();
      final works = ArtworkProvider(backendApi: server);
      final takeover = PublicEntityTakeoverProvider();
      addTearDown(takeover.dispose);
      await open(
        tester,
        MultiProvider(
          providers: publicArtworkProviders(
            artworkProvider: works,
            takeover: takeover,
          ),
          child: const ArtDetailScreen(artworkId: publicArtworkTestId),
        ),
        size: size,
        clock: clock,
      );
      expect(server.started.isCompleted, isTrue);
      final waiting = tester.getTopLeft(back);
      expect(waiting, at);
      expect(tester.getTopLeft(mark).dx, greaterThanOrEqualTo(21));
      if (size.width < 760) {
        expect(tester.getTopLeft(mark), at + const Offset(0, 48 + 34));
      }
      expect(find.bySemanticsLabel('Loading artwork'), findsOneWidget);

      // The page arrives and Back has not moved.
      server.release.complete();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(mark, findsNothing);
      expect(tester.getTopLeft(back), waiting);
    });
  }
}
