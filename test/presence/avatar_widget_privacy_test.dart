import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/presence_provider.dart';
import 'package:art_kubus/services/presence_api.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/kubus_identity_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakePresenceApi implements PresenceApi {
  Map<String, dynamic> Function(List<String> wallets) _presenceBatchBuilder;

  _FakePresenceApi(this._presenceBatchBuilder);

  void setPresenceBatchBuilder(
      Map<String, dynamic> Function(List<String> wallets) builder) {
    _presenceBatchBuilder = builder;
  }

  @override
  Future<Map<String, dynamic>> getPresenceBatch(List<String> wallets) async {
    return _presenceBatchBuilder(wallets);
  }

  @override
  Future<void> ensureAuthLoaded({String? walletAddress}) async {}

  @override
  Future<Map<String, dynamic>> pingPresence({String? walletAddress}) async =>
      {'success': true};

  @override
  Future<Map<String, dynamic>> recordPresenceVisit({
    required String type,
    required String id,
    String? walletAddress,
  }) async =>
      {'success': true, 'stored': false};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'AvatarWidget does not show green badge for stale online presence',
      (tester) async {
    const wallet = '0xSTALE123';
    final now = DateTime.now();
    final api = _FakePresenceApi((wallets) {
      return {
        'success': true,
        'data': [
          {
            'walletAddress': wallet,
            'exists': true,
            'visible': true,
            'isOnline': true,
            'lastSeenAt':
                now.subtract(const Duration(minutes: 3)).toIso8601String(),
            'observedAt':
                now.subtract(const Duration(minutes: 3)).toIso8601String(),
          }
        ],
      };
    });
    final presenceProvider = PresenceProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: AvatarWidget(
              wallet: wallet,
              avatarUrl: 'https://api.dicebear.com/7.x/identicon/svg?seed=test',
              enableProfileNavigation: false,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 150));
    expect(
        find.byKey(const ValueKey('avatar_presence_indicator')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    presenceProvider.dispose();
  });

  testWidgets('AvatarWidget does not show green badge for unknown presence',
      (tester) async {
    const wallet = '0xUNKNOWN123';
    final api = _FakePresenceApi((wallets) {
      return {
        'success': true,
        'data': [
          {
            'walletAddress': wallet,
            'exists': false,
            'visible': false,
            'isOnline': null,
          }
        ],
      };
    });
    final presenceProvider = PresenceProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: AvatarWidget(
              wallet: wallet,
              avatarUrl: 'https://api.dicebear.com/7.x/identicon/svg?seed=test',
              enableProfileNavigation: false,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 150));
    expect(
        find.byKey(const ValueKey('avatar_presence_indicator')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    presenceProvider.dispose();
  });

  testWidgets(
      'profile active indicator coexists with its contextual role badge',
      (tester) async {
    const wallet = '0xFRESH123';
    final now = DateTime.now();
    final api = _FakePresenceApi((wallets) {
      return {
        'success': true,
        'data': [
          {
            'walletAddress': wallet,
            'exists': true,
            'visible': true,
            'isOnline': true,
            'lastSeenAt': now.toIso8601String(),
            'observedAt': now.toIso8601String(),
          }
        ],
      };
    });
    final presenceProvider = PresenceProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: Center(
              child: KubusIdentityAvatar(
                radius: 44,
                wallet: wallet,
                avatarUrl:
                    'https://api.dicebear.com/7.x/identicon/svg?seed=test',
                isArtist: true,
                isVerified: true,
                enableProfileNavigation: false,
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('avatar_presence_indicator')),
        findsOneWidget);
    final presence =
        tester.getRect(find.byKey(const ValueKey('avatar_presence_indicator')));
    final role =
        tester.getRect(find.byKey(const ValueKey('profile-avatar-role-badge')));
    expect(presence.bottom, lessThan(role.top));
    expect(presence.overlaps(role), isFalse);
    expect(find.byIcon(Icons.brush_rounded), findsOneWidget);
    final avatarSurfaces = tester.widgetList<Container>(find.descendant(
        of: find.byType(AvatarWidget), matching: find.byType(Container)));
    expect(
        avatarSurfaces.any((surface) =>
            surface.decoration is BoxDecoration &&
            (surface.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(AvatarWidget.shapeRadiusFor(radius: 44))),
        isTrue);
    expect(find.byType(CircleAvatar), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    presenceProvider.dispose();
  });

  testWidgets('AvatarWidget hides green badge for raw online without timestamp',
      (tester) async {
    const wallet = '0xRAWONLINE';
    final api = _FakePresenceApi((wallets) {
      return {
        'success': true,
        'data': [
          {
            'walletAddress': wallet,
            'exists': true,
            'visible': true,
            'isOnline': true,
          }
        ],
      };
    });
    final presenceProvider = PresenceProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: AvatarWidget(
              wallet: wallet,
              avatarUrl: 'https://api.dicebear.com/7.x/identicon/svg?seed=test',
              enableProfileNavigation: false,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 150));
    expect(
        find.byKey(const ValueKey('avatar_presence_indicator')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    presenceProvider.dispose();
  });

  testWidgets('AvatarWidget hides presence badge when presence is private',
      (tester) async {
    const wallet = '0xABC123';
    const privateWallet = '0xABC124';
    final now = DateTime.now();

    final api = _FakePresenceApi((wallets) {
      return {
        'success': true,
        'data': [
          {
            'walletAddress': wallet,
            'exists': true,
            'visible': true,
            'isOnline': false,
            'lastSeenAt': now.toIso8601String(),
            'lastVisited': null,
            'lastVisitedTitle': null,
          }
        ],
      };
    });

    final presenceProvider = PresenceProvider(api: api);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: AvatarWidget(
              wallet: wallet,
              // A DiceBear URL is treated as a placeholder avatar and avoids any network image fetch.
              avatarUrl: 'https://api.dicebear.com/7.x/identicon/svg?seed=test',
              enableProfileNavigation: false,
            ),
          ),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('avatar_presence_indicator')),
        findsOneWidget);

    api.setPresenceBatchBuilder((wallets) {
      return {
        'success': true,
        'data': [
          for (final requestedWallet in wallets)
            {
              'walletAddress': requestedWallet,
              'exists': true,
              'visible': false,
              'isOnline': null,
              'lastSeenAt': null,
              'lastVisited': null,
              'lastVisitedTitle': null,
            }
        ],
      };
    });

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: presenceProvider,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: const Scaffold(
            body: AvatarWidget(
              wallet: privateWallet,
              avatarUrl: 'https://api.dicebear.com/7.x/identicon/svg?seed=test',
              enableProfileNavigation: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    expect(
        find.byKey(const ValueKey('avatar_presence_indicator')), findsNothing);

    // Dispose provider before test ends to avoid pending timers.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    presenceProvider.dispose();
  });
}
