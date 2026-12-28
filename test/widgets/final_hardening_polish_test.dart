import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_entity_semantics.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_atmosphere.dart';
import 'package:art_kubus/widgets/common/kubus_entity_card.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/profile/profile_page_body.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Defects found by looking at the whole-page captures rather than the unit
/// assertions: a profile avatar that spelled the wallet, a posts heading
/// printed twice, and a card without an image fading to neutral grey.
Widget _host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

const String _wallet = '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';

void main() {
  group('default portrait', () {
    Future<void> pump(
      WidgetTester tester, {
      String? displayName,
      double radius = 46,
    }) async {
      await tester.pumpWidget(
        _host(
          AvatarWidget(
            wallet: _wallet,
            displayName: displayName,
            radius: radius,
            fetchMissingAvatar: false,
            showStatusIndicator: false,
            enableProfileNavigation: false,
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a name change leaves the display seed unchanged',
        (tester) async {
      for (final name in ['Ana Kovač', 'Another Name', null, '  ']) {
        await pump(tester, displayName: name);
        final portrait =
            tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
        expect(portrait.subjectId, _wallet);
        expect(portrait.isInstitution, isFalse);
        expect(find.text('7'), findsNothing);
        expect(find.text('AK'), findsNothing);
      }
    });

    testWidgets('the same portrait fills list and profile sizes',
        (tester) async {
      for (final radius in [46.0, 18.0]) {
        await pump(tester, displayName: 'Ana Kovač', radius: radius);
        expect(tester.getSize(find.byType(DefaultPortrait)),
            Size.square(radius * 2));
      }
    });
  });

  group('profile posts preview heading', () {
    Future<AppLocalizations> pump(WidgetTester tester, String? error) async {
      await tester.pumpWidget(
        _host(
          ProfilePostsPreviewBlock(
            posts: const <CommunityPost>[],
            isLoading: false,
            error: error,
            totalCount: 0,
            accentColor: Colors.teal,
            onRetry: () async {},
            onOpenPost: (_) {},
            onViewAll: () {},
          ),
        ),
      );
      await tester.pump();
      return AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    }

    Finder title(AppLocalizations l10n) => find.byWidgetPredicate((widget) =>
        widget is KubusSquareTitle &&
        widget.title == l10n.userProfilePostsTitle);

    testWidgets('prints one title above a read that failed', (tester) async {
      final l10n = await pump(tester, 'down');
      expect(title(l10n), findsOneWidget);
      expect(find.text(l10n.commonRetry), findsOneWidget);
    });

    testWidgets('a profile without posts prints no title', (tester) async {
      final l10n = await pump(tester, null);
      expect(title(l10n), findsNothing);
      expect(find.text(l10n.commonRetry), findsNothing);
    });
  });

  group('entity card with no image', () {
    testWidgets('is a field of its own role, not the neutral surface',
        (tester) async {
      await tester.pumpWidget(
        _host(
          const KubusEntityCard(
            variant: KubusEntityCardVariant.media,
            kind: KubusEntityKind.artwork,
            title: 'Riverside mural',
            width: 220,
            height: 240,
          ),
        ),
      );
      await tester.pump();

      final roles = KubusColorRoles.of(tester.element(find.byType(Scaffold)));
      final field = tester.widget<KubusAtmosphere>(
        find.byKey(const ValueKey<String>('kubus_entity_card_field')),
      );
      expect(field.base, isNot(roles.surfaceRaised));
      // The tint is the role's, so it differs between kinds.
      expect(
          field.accent,
          KubusEntitySemantics.accentFor(
            KubusEntityKind.artwork,
            roles,
          ));
    });
  });
}
