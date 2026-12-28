import 'package:art_kubus/core/browser_entry_router.dart';
import 'package:art_kubus/core/public_entry_navigation.dart';
import 'package:art_kubus/core/url_coherence_observer.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/messages_inbox_fixture.dart';
import '../../support/product_surface_harness.dart';
import '../../support/product_v5_qa_fixtures.dart' as qa;

Finder _thread(String id) => find.byKey(ValueKey<String>('desktop-thread-$id'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final width in <double>[1024, 1440]) {
    testWidgets(
        '$width: browser Back and Forward follow a thread opened in the page',
        (tester) async {
      final chat = InboxChat(rows: inboxRows());
      addTearDown(chat.dispose);
      final history = BrowserHistoryMirror();
      final reported = <String>[];
      var rebuilt = 0;
      var steppedBack = 0;
      late final BrowserEntryRouterDelegate delegate;
      String? current;
      final observer = UrlCoherenceObserver(
        enabled: true,
        currentBrowserUrl: () => current,
        report: (url) {
          reported.add(url);
          current = url;
          delegate.reportVisibleUri(Uri.parse(url));
        },
        reportBack: (url) {
          reported.add(url);
          current = url;
          delegate.reportVisibleBack(Uri.parse(url));
        },
      );
      addTearDown(observer.dispose);
      final start = BrowserEntryRoute.fromUri(Uri.parse('/messages'));
      history.restore(start.visibleUri);
      delegate = BrowserEntryRouterDelegate(
        initialConfiguration: start,
        restoreCooldown: Duration.zero,
        history: history,
        stepBrowserBack: (count) => steppedBack += count,
        steps: observer,
        observers: <NavigatorObserver>[observer],
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings, builder: (_) => const MessagesScreen()),
        onGenerateInitialRoutes: (name) => <Route<dynamic>>[
          MaterialPageRoute<void>(
              settings: RouteSettings(name: name),
              builder: (_) => const MessagesScreen()),
        ],
        restoreRoute: (configuration, navigator) {
          if (PublicEntryNavigation.instance
              .restorePageAddress(configuration.visibleUri)) {
            return;
          }
          rebuilt++;
        },
      );
      addTearDown(delegate.dispose);
      delegate.addListener(() => history.recordReport(
          delegate.currentConfiguration.visibleUri,
          replace: false));

      final previous = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: Builder(
          builder: (context) => Localizations.override(
            context: context,
            delegates: AppLocalizations.localizationsDelegates,
            child: Builder(builder: delegate.build),
          ),
        ),
        size: Size(width, 900),
        signedInProfile: qa.qaOwner(),
        extraProviders: <SingleChildWidget>[
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        settle: const Duration(milliseconds: 500),
      );
      FlutterError.onError = previous;
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> browserTo(String url) async {
        current = url;
        await delegate
            .setNewRoutePath(BrowserEntryRoute.fromUri(Uri.parse(url)));
        await settle();
      }

      await tester.tap(find.byKey(const Key('inbox_row_c3')));
      await settle();
      expect(reported.last, '/messages?conversationId=c3');
      await browserTo('/messages');
      expect(_thread('c3'), findsNothing);
      // Beside the list the address without a conversation is the page as it
      // opens: the first one stands there.
      if (width >= 1200) expect(_thread('c1'), findsOneWidget);
      expect(find.byKey(const Key('inbox_row_c3')), findsOneWidget);
      await browserTo('/messages?conversationId=c3');
      expect(_thread('c3'), findsOneWidget);
      expect(rebuilt, 0, reason: 'the page is kept, not built again');

      // Beside the list a thread has no Back of its own.
      if (width < 1200) {
        // The in-app Back steps the browser back instead of adding an entry.
        await tester.tap(find.byTooltip(
            MaterialLocalizations.of(tester.element(_thread('c3')))
                .backButtonTooltip));
        await settle();
        expect(reported.last, '/messages');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });
  }
}
