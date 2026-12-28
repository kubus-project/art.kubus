// The number of replies waiting stands on its own line under the word, whole,
// on a phone, in both languages and with large text.
import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/support_center_provider.dart';
import 'package:art_kubus/screens/support_center_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';
import '../support/support_page_fixture.dart';

const _secureStorage =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorage, (call) async => null);
    BackendApiService().resetCredentialStoreForTesting();
    AccountSessionFixture.start();
  });
  tearDown(AccountSessionFixture.end);

  for (final (code, word) in [('en', 'requests'), ('sl', 'zahtevki')]) {
    for (final width in const [360.0, 390.0]) {
      for (final scale in const [1.0, 2.0]) {
        testWidgets('the waiting count is whole ($code, $width, x$scale)',
            (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          BackendApiService()
              .setHttpClient(MockClient((request) async => http.Response(
                  jsonEncode({
                    'success': true,
                    'data': [
                      {'id': 't', 'subject': 'One', 'status': 'pending'},
                    ],
                  }),
                  200,
                  headers: {'content-type': 'application/json'})));
          final support = SupportCenterProvider(supportEnabled: true);
          await tester.pumpWidget(MultiProvider(
            providers: [
              ChangeNotifierProvider<SupportCenterProvider>.value(
                  value: support),
              ...islandProviders(),
            ],
            child: MaterialApp(
              locale: Locale(code),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const SupportCenterScreen(),
            ),
          ));
          await _settle(tester);
          await support.loadTickets();
          await _settle(tester);

          // Text that would be held smaller under a cube stands below the
          // stair as a list, at the reader's own size: once, and whole.
          final row =
              find.byKey(const ValueKey<String>('support-link-requests'));
          expect(row, scale > 1 ? findsOneWidget : findsNothing);
          expect(
              find.byKey(const ValueKey<String>('cube-link:support-requests')),
              findsNothing);
          if (scale > 1) {
            final listed = tester.renderObject<RenderParagraph>(
                find.descendant(of: row, matching: find.byType(RichText)));
            expect(listed.text.toPlainText(),
                allOf(contains(word), contains('(1)')));
            expect(listed.didExceedMaxLines, isFalse);
            expect(listed.textScaler.scale(15), 30);
            return;
          }

          // No part's name is cut off under its cube.
          for (final part in const ['faq', 'contact', 'bug', 'requests']) {
            final under = tester.renderObject<RenderParagraph>(find.descendant(
                of: find.byKey(ValueKey<String>('cube:support-$part')),
                matching: find.byType(RichText)));
            expect(under.didExceedMaxLines, isFalse,
                reason: under.text.toPlainText());
          }

          final cube =
              find.byKey(const ValueKey<String>('cube:support-requests'));
          final label = tester.renderObject<RenderParagraph>(
              find.descendant(of: cube, matching: find.byType(RichText)));
          final text = label.text.toPlainText();
          expect(text, contains('(1)'));
          expect(label.didExceedMaxLines, isFalse, reason: text);
          // The top of the line each part stands on; a word broken in two
          // stands on two.
          Set<double> lines(String part) {
            final at = text.indexOf(part);
            return label
                .getBoxesForSelection(TextSelection(
                    baseOffset: at, extentOffset: at + part.length))
                .map((box) => box.top)
                .toSet();
          }

          expect(lines(word), hasLength(1), reason: text);
          expect(lines('(1)'), hasLength(1), reason: text);
          expect(lines('(1)').single, greaterThan(lines(word).single),
              reason: text);
        });
      }
    }
  }
}
