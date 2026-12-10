import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/qa_font_loader.dart';
import '../support/account_session_fixture.dart';
import '../support/signed_in_profile.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const enabledVariable = 'KUBUS_MESSAGES_VISUAL_QA';
  if (Platform.environment[enabledVariable] != '1') {
    test(
      'Messages family screenshot matrix is opt-in',
      () {},
      skip: 'Set $enabledVariable=1 to capture Flutter shell screenshots.',
    );
    return;
  }

  final outputDirectory = Directory(
    Platform.environment['KUBUS_MESSAGES_VISUAL_OUTPUT'] ??
        'output/qa/messages-family',
  );
  final measurements = <Map<String, Object?>>[];
  late ChatProvider chat;
  late CacheProvider cache;
  late ProfileProvider profile;
  late ThemeProvider theme;

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountSessionFixture.start(accountId: 'messages-visual-review-account');
    outputDirectory.createSync(recursive: true);
  });

  setUp(() {
    chat = ChatProvider();
    cache = CacheProvider();
    profile = signedInProfile(accountId: 'messages-visual-review-account');
    theme = ThemeProvider();
    chat.conversations.addAll(<Conversation>[
      Conversation(
        id: 'visual-institution',
        title: 'Cukrarna',
        lastMessage: 'Your talk at 19:30 is confirmed.',
        lastMessageAt: DateTime.utc(2026, 12, 10, 10, 24),
      ),
      Conversation(
        id: 'visual-artist',
        title: 'Ana Vidmar',
        lastMessage: 'Photo attached',
        lastMessageAt: DateTime.utc(2026, 12, 10, 9, 2),
      ),
      Conversation(
        id: 'visual-group',
        title: 'Ljubljana makers',
        isGroup: true,
        lastMessage: 'Maja: the room is booked',
        lastMessageAt: DateTime.utc(2026, 12, 7),
      ),
    ]);
  });

  tearDown(() {
    chat.dispose();
    cache.dispose();
    profile.dispose();
    theme.dispose();
  });

  testWidgets('capture phone and desktop inbox against frozen boards',
      (tester) async {
    for (final capture
        in <({String name, Size size, Locale locale, Brightness brightness})>[
      (
        name: '390-en-light',
        size: const Size(390, 844),
        locale: const Locale('en'),
        brightness: Brightness.light,
      ),
      (
        name: '1440-en-light',
        size: const Size(1440, 900),
        locale: const Locale('en'),
        brightness: Brightness.light,
      ),
      (
        name: '390-sl-dark',
        size: const Size(390, 844),
        locale: const Locale('sl'),
        brightness: Brightness.dark,
      ),
      (
        name: '1440-sl-dark',
        size: const Size(1440, 900),
        locale: const Locale('sl'),
        brightness: Brightness.dark,
      ),
    ]) {
      tester.view.physicalSize = capture.size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MultiProvider(
          providers: <ChangeNotifierProvider<ChangeNotifier>>[
            ChangeNotifierProvider<ChatProvider>.value(value: chat),
            ChangeNotifierProvider<CacheProvider>.value(value: cache),
            ChangeNotifierProvider<ProfileProvider>.value(value: profile),
            ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: capture.locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: (capture.brightness == Brightness.dark
                    ? ThemeData.dark()
                    : ThemeData.light())
                .copyWith(
              extensions: <ThemeExtension<dynamic>>[
                capture.brightness == Brightness.dark
                    ? KubusColorRoles.dark
                    : KubusColorRoles.light,
              ],
            ),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const MessagesScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(Duration(
        milliseconds: capture.size.width >= 1200 ? 900 : 150,
      ));
      if (capture.size.width >= 1200) {
        chat.handleIncomingMessageForTesting(<String, dynamic>{
          'id': 'visual-sent-message',
          'conversation_id': 'visual-artist',
          'sender_wallet': '',
          'sender_user_id': 'messages-visual-review-account',
          'sender_display_name': 'You',
          'message': 'Synthetic sent message',
          'created_at': '2026-12-10T10:10:00Z',
        });
        chat.handleIncomingMessageForTesting(<String, dynamic>{
          'id': 'visual-received-message',
          'conversation_id': 'visual-artist',
          'sender_wallet': '',
          'sender_user_id': 'visual-contact-account',
          'sender_display_name': 'Cukrarna',
          'message': 'Synthetic received message',
          'created_at': '2026-12-10T10:24:00Z',
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 700));
      }

      final title = find.byKey(
        const ValueKey<String>('kubus_square_title_reservation'),
      );
      expect(title, findsOneWidget);
      final titleBox = tester.renderObject<RenderBox>(title);
      final titleTopLeft = tester.getTopLeft(title);
      final firstAvatar =
          tester.getTopLeft(find.byType(KubusMonogramAvatar).first);
      expect(firstAvatar.dy, 300);
      final content = tester.getTopLeft(find.text('Cukrarna').first);
      Map<String, double>? sentMessagePosition;
      Map<String, double>? receivedMessagePosition;
      if (capture.size.width >= 1200) {
        final threadPane = find.byKey(
          const ValueKey<String>('desktop-thread-visual-artist'),
        );
        final sentMessage = find.descendant(
          of: threadPane,
          matching: find.text('Synthetic sent message'),
        );
        final receivedMessage = find.descendant(
          of: threadPane,
          matching: find.text('Synthetic received message'),
        );
        expect(
          sentMessage,
          findsWidgets,
        );
        expect(
          receivedMessage,
          findsWidgets,
        );
        await tester.ensureVisible(sentMessage.first);
        await tester.pump(const Duration(milliseconds: 100));
        final sent = tester.getTopLeft(sentMessage.first);
        final received = tester.getTopLeft(receivedMessage.first);
        sentMessagePosition = <String, double>{'x': sent.dx, 'y': sent.dy};
        receivedMessagePosition = <String, double>{
          'x': received.dx,
          'y': received.dy,
        };
      }
      final screenshot = await _capture(tester);
      File('${outputDirectory.path}/messages-${capture.name}.png')
          .writeAsBytesSync(screenshot);
      measurements.add(<String, Object?>{
        'capture': capture.name,
        'viewport': <String, double>{
          'width': capture.size.width,
          'height': capture.size.height,
        },
        'titleReservation': <String, double>{
          'x': titleTopLeft.dx,
          'y': titleTopLeft.dy,
          'width': titleBox.size.width,
          'height': titleBox.size.height,
        },
        'firstConversation': <String, double>{
          'x': content.dx,
          'y': content.dy,
        },
        'firstAvatar': <String, double>{
          'x': firstAvatar.dx,
          'y': firstAvatar.dy,
        },
        if (sentMessagePosition != null) 'sentMessage': sentMessagePosition,
        if (receivedMessagePosition != null)
          'receivedMessage': receivedMessagePosition,
        'reducedMotion': true,
        'locale': capture.locale.languageCode,
        'brightness': capture.brightness.name,
      });
    }
    tester.view.reset();
    File('${outputDirectory.path}/geometry.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(measurements),
    );
  });
}

Future<List<int>> _capture(WidgetTester tester) async {
  final boundary = tester.binding.rootElement!.renderObject!;
  final layer = boundary.debugLayer! as OffsetLayer;
  late final List<int> bytes;
  await tester.runAsync(() async {
    final image = await layer.toImage(boundary.paintBounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    bytes = data!.buffer.asUint8List();
    image.dispose();
  });
  return bytes;
}
