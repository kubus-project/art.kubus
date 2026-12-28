import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/creator/flat/creator_frame.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

enum _Host { ownPage, workspace, bodyOnly }

class _ReadArtworkProvider extends ArtworkProvider {
  _ReadArtworkProvider(this.read);

  final Future<Artwork?> Function(String id) read;

  @override
  Future<Artwork?> fetchArtworkIfNeeded(String artworkId) => read(artworkId);
}

Widget _app(Widget home, _ReadArtworkProvider artworks) => MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        ChangeNotifierProvider<ProfileProvider>(
            create: (_) => ProfileProvider()),
        ChangeNotifierProvider<AppRefreshProvider>(
            create: (_) => AppRefreshProvider()),
        ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
        ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

class _RouteHost extends StatelessWidget {
  const _RouteHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => child),
            ),
            child: const Text('OPEN'),
          ),
        ),
      );
}

class _WorkspaceHost extends StatefulWidget {
  const _WorkspaceHost({required this.child});

  final Widget child;

  @override
  State<_WorkspaceHost> createState() => _WorkspaceHostState();
}

class _WorkspaceHostState extends State<_WorkspaceHost> {
  bool open = true;

  @override
  Widget build(BuildContext context) => DesktopShellScope(
        pushScreen: (_) {},
        popScreen: () => setState(() => open = false),
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: open,
        child: Scaffold(
          body: open
              ? Column(
                  children: [
                    TextButton(
                      key: const Key('workspace_back'),
                      onPressed: () => setState(() => open = false),
                      child: const Text('Back'),
                    ),
                    Expanded(child: widget.child),
                  ],
                )
              : const Center(child: Text('WORKSPACE')),
        ),
      );
}

class _BodyOnlyHost extends StatelessWidget {
  const _BodyOnlyHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            TextButton(
              key: const Key('body_host_back'),
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Back'),
            ),
            Expanded(child: child),
          ],
        ),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = AppLocalizationsEn();

  for (final host in _Host.values) {
    for (final gone in [true, false]) {
      final result = gone ? 'gone' : 'not allowed';
      testWidgets('$result state Back leaves the editor hosted as ${host.name}',
          (tester) async {
        tester.view.physicalSize = host == _Host.workspace
            ? const Size(1440, 900)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final artworks = _ReadArtworkProvider((_) async {
          if (gone) return null;
          throw const BackendApiRequestException(
            statusCode: 403,
            path: '/api/artworks/unavailable',
          );
        });
        const editor = ArtworkEditScreen(artworkId: 'unavailable');
        final Widget page = switch (host) {
          _Host.ownPage => editor,
          _Host.workspace => ArtworkEditScreen(
              artworkId: 'unavailable',
              chrome: ArtworkEditChrome.workspace,
            ),
          _Host.bodyOnly => const _BodyOnlyHost(
              child: ArtworkEditScreen(
                artworkId: 'unavailable',
                chrome: ArtworkEditChrome.bodyOnly,
              ),
            ),
        };
        final Widget home = host == _Host.workspace
            ? _WorkspaceHost(child: page)
            : _RouteHost(child: page);
        await tester.pumpWidget(_app(home, artworks));
        if (host != _Host.workspace) {
          await tester.tap(find.text('OPEN'));
        }
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }

        expect(find.byType(ArtworkEditScreen), findsOneWidget);
        if (gone) {
          expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
        } else {
          expect(find.byType(KubusStateBody), findsOneWidget);
          expect(find.text(l10n.statePermissionTitle), findsOneWidget);
        }
        expect(find.byType(CreatorFrame), findsNothing);
        final state = gone
            ? find.byType(PublicEntityNotFoundBody)
            : find.byType(KubusStateBody);
        final sharedBack = find.descendant(
          of: state,
          matching: find.text(l10n.commonBack),
        );

        switch (host) {
          case _Host.ownPage:
            expect(find.byKey(const Key('page_back')), findsNothing);
            expect(sharedBack, findsOneWidget);
            await tester.ensureVisible(sharedBack);
            await tester.pump();
            await tester.tap(sharedBack);
            break;
          case _Host.workspace:
            expect(sharedBack, findsNothing);
            final back = find.byKey(const Key('workspace_back'));
            await tester.ensureVisible(back);
            await tester.pump();
            await tester.tap(back);
            break;
          case _Host.bodyOnly:
            expect(sharedBack, findsNothing);
            final back = find.byKey(const Key('body_host_back'));
            await tester.ensureVisible(back);
            await tester.pump();
            await tester.tap(back);
            break;
        }
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 250));
        }

        expect(find.byType(ArtworkEditScreen), findsNothing);
        if (host == _Host.workspace) {
          expect(find.text('WORKSPACE'), findsOneWidget);
        } else {
          expect(find.text('OPEN'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
