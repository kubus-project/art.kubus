import 'dart:convert';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/secure_storage_absent.dart';
import '../../support/account_session_fixture.dart';

const _viewer = 'viewer-a';

double _contrast(Color ink, Color ground) {
  final painted = Color.alphaBlend(ink, ground);
  final values = [painted.computeLuminance(), ground.computeLuminance()]
    ..sort();
  return (values.last + 0.05) / (values.first + 0.05);
}

http.Response _json(Object? data) => http.Response(
      jsonEncode(<String, Object?>{'success': true, 'data': data}),
      200,
      headers: const <String, String>{'content-type': 'application/json'},
    );

Map<String, Object?> _own(String id, {bool read = false}) => <String, Object?>{
      'id': id,
      'conversation_id': 'conversation-a',
      'sender_user_id': _viewer,
      'message': 'Text of $id',
      // Far enough apart that each message is its own group and shows a time.
      'created_at':
          read ? '2026-12-20T10:00:00.000Z' : '2026-12-20T14:00:00.000Z',
      'replyTo': <String, Object?>{
        'messageId': 'quoted',
        'senderDisplayName': 'Mira',
        'message': 'The quoted words',
      },
      if (read)
        'readers': <Object?>[
          <String, Object?>{'user_id': 'someone-else'},
        ],
    };

/// The colour chosen in Settings tints the bubble of a sent message. What is
/// written on it keeps fixed colours and stays readable for every choice.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  installEmptySecureStorage();

  for (final brightness in Brightness.values) {
    testWidgets('a sent message stays readable in ${brightness.name}',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view
        ..physicalSize = const Size(390, 1200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      AccountIdentity.resetForTesting();
      AccountSessionFixture.start(accountId: _viewer);
      AccountIdentity.setAccountKey(_viewer);
      BackendApiService().setHttpClient(
        MockClient(
          (request) async => _json(
            request.method == 'GET' && request.url.path.endsWith('/messages')
                ? <Object>[_own('read', read: true), _own('sent')]
                : const <Object>[],
          ),
        ),
      );
      final chat = ChatProvider();
      final cache = CacheProvider();
      final theme = ThemeProvider();
      final profile = ProfileProvider()
        ..setCurrentUser(
          UserProfile(
            id: _viewer,
            userId: _viewer,
            walletAddress: '',
            username: _viewer,
            displayName: 'Viewer A',
            bio: '',
            avatar: '',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        );
      addTearDown(() {
        chat.dispose();
        cache.dispose();
        profile.dispose();
        theme.dispose();
        AccountIdentity.resetForTesting();
        AccountSessionFixture.end();
        BackendApiService().setHttpClient(createPlatformHttpClient());
      });
      await theme.setThemeMode(
        brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      );

      final inks = <Color>{};
      final bubbles = <Color>{};
      for (final choice in ThemeProvider.availableAccentColors) {
        await theme.setAccentColor(choice);
        await tester.pumpWidget(
          MultiProvider(
            key: ValueKey(choice),
            providers: <ChangeNotifierProvider<ChangeNotifier>>[
              ChangeNotifierProvider<ChatProvider>.value(value: chat),
              ChangeNotifierProvider<CacheProvider>.value(value: cache),
              ChangeNotifierProvider<ProfileProvider>.value(value: profile),
              ChangeNotifierProvider<ThemeProvider>.value(value: theme),
            ],
            child: MaterialApp(
              theme: brightness == Brightness.dark
                  ? theme.darkTheme
                  : theme.lightTheme,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: ConversationScreen(
                conversation: Conversation(
                  id: 'conversation-a',
                  title: 'Alpha',
                ),
              ),
            ),
          ),
        );
        for (var i = 0; i < 40; i += 1) {
          await tester.pump(const Duration(milliseconds: 20));
        }

        final bubble = conversationMessageBubbleColor(
          KubusColorRoles.of(tester.element(find.text('Text of read'))),
          isMine: true,
        );
        bubbles.add(bubble);
        final bubbleBoxes = find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).color == bubble,
        );
        expect(bubbleBoxes, findsNWidgets(2));

        // Per message: the name and words of the quote, the text and its time.
        final inkOf = <String, Color>{
          for (final text in tester.widgetList<Text>(
            find.descendant(of: bubbleBoxes, matching: find.byType(Text)),
          ))
            text.data!: text.style!.color!,
          for (final text in tester.widgetList<SelectableText>(
            find.descendant(
              of: bubbleBoxes,
              matching: find.byType(SelectableText),
            ),
          ))
            text.data!: text.style!.color!,
        };
        expect(
          inkOf.keys,
          containsAll(<String>[
            'Mira',
            'The quoted words',
            'Text of read',
            'Text of sent',
          ]),
        );
        expect(inkOf.length, greaterThan(4), reason: 'the time is shown too');
        inkOf.forEach((text, ink) {
          inks.add(ink);
          expect(
            _contrast(ink, bubble),
            greaterThanOrEqualTo(4.5),
            reason: '"$text" on $choice',
          );
        });
        for (final icon in <IconData>[
          Icons.done,
          Icons.done_all,
          Icons.reply
        ]) {
          final found = find.descendant(
            of: bubbleBoxes,
            matching: find.byIcon(icon),
          );
          expect(found, findsWidgets, reason: '$icon');
          final ink = tester.widget<Icon>(found.first).color!;
          inks.add(ink);
          expect(
            _contrast(ink, bubble),
            greaterThanOrEqualTo(3),
            reason: '$icon on $choice',
          );
        }
      }

      expect(bubbles.length, greaterThan(1), reason: 'the bubble follows');
      final roles = brightness == Brightness.dark
          ? KubusColorRoles.dark
          : KubusColorRoles.light;
      expect(
        inks.difference(<Color>{
          roles.foreground,
          roles.foregroundMuted,
          roles.active,
        }),
        isEmpty,
        reason: 'words and status never follow the choice',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
