import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/profile_identity_summary.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const String _wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  group('post author portrait', () {
    Future<void> pump(WidgetTester tester, ProfileIdentityData id) async {
      await tester.pumpWidget(
        _host(
          ProfileIdentitySummary(
            identity: id,
            layout: ProfileIdentityLayout.row,
            avatarRadius: 20,
            fetchMissingAvatar: false,
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a named author gets a local portrait', (tester) async {
      await pump(
        tester,
        const ProfileIdentityData(
          label: 'Ana Kovač',
          handle: '@ana',
          username: 'ana',
          walletSeed: _wallet,
        ),
      );
      expect(find.text('AK'), findsNothing);
      expect(
          tester
              .widget<DefaultPortrait>(find.byType(DefaultPortrait))
              .subjectId,
          _wallet);
      expect(find.text('7'), findsNothing);
    });

    testWidgets('a username never becomes a portrait label on the drawing',
        (tester) async {
      await pump(
        tester,
        const ProfileIdentityData(
          label: '7xKX…0sAsU',
          username: 'ana',
          walletSeed: _wallet,
        ),
      );
      expect(find.text('A'), findsNothing);
      expect(
          tester
              .widget<DefaultPortrait>(find.byType(DefaultPortrait))
              .subjectId,
          _wallet);
      expect(find.text('7'), findsNothing);
    });

    test('a wallet or its shortened form is never an initials source', () {
      expect(
        const ProfileIdentityData(label: _wallet, walletSeed: _wallet)
            .avatarInitialsSource,
        isNull,
      );
      expect(
        const ProfileIdentityData(label: '7xKX...sAsU', walletSeed: _wallet)
            .avatarInitialsSource,
        isNull,
      );
      expect(
        const ProfileIdentityData(
          label: _wallet,
          handle: '@mila',
          walletSeed: _wallet,
        ).avatarInitialsSource,
        'mila',
      );
    });
  });
}
