import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/security/security_danger_zone.dart';
import 'package:art_kubus/widgets/security/security_method_row.dart';
import 'package:art_kubus/widgets/security/security_state_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// Pictures of what the second review changed. Set `KUBUS_SHARED_FRAMES` to a
/// folder to write them.
const _account = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
    headers: const {'content-type': 'application/json'});

Future<http.Response> _handle(http.Request request) async {
  if (request.method == 'GET' && request.url.path.endsWith('/comments')) {
    return _json({
      'success': true,
      'data': [
        {
          'id': 'c1',
          'postId': 'post-1',
          'content': 'My comment',
          'authorId': _account,
          'authorName': 'Ana',
          'createdAt': '2026-10-01T12:05:00.000Z',
        }
      ],
    });
  }
  if (request.url.path == '/api/community/interactions/state') {
    return _json({
      'success': true,
      'data': {'posts': <String, dynamic>{}},
    });
  }
  if (request.method == 'GET') return http.Response('{}', 404);
  return http.Response('{}', 500);
}

class _RefusingChat extends ChatProvider {
  @override
  Future<void> initialize({String? initialWallet}) async {}

  @override
  Future<Map<String, dynamic>> transferOwnership(
          String conversationId, String newOwnerWallet,
          {String? userId}) async =>
      throw Exception('refused');
}

Future<void> _frames(WidgetTester tester, [int count = 60]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  if (folder == null) {
    test('shared next frames', () {}, skip: 'Set KUBUS_SHARED_FRAMES.');
    return;
  }
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient(_handle))
      ..setAuthTokenForTesting('test-token');
    AccountIdentity.setAccountKey(_account);
  });
  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  Future<void> picture(WidgetTester tester, String name, Size size) =>
      tester.runAsync(() async {
        final layer =
            tester.binding.renderViews.first.debugLayer! as OffsetLayer;
        final image = await layer.toImage(Offset.zero & size);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });

  Future<void> finish(WidgetTester tester) async {
    SocketService().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  const views = <(String, Size, Brightness, Locale, double)>[
    ('390-en', Size(390, 844), Brightness.light, Locale('en'), 1),
    ('390-sl-dark', Size(390, 844), Brightness.dark, Locale('sl'), 1),
    ('1440-en', Size(1440, 900), Brightness.light, Locale('en'), 1),
    ('1440-sl-dark', Size(1440, 900), Brightness.dark, Locale('sl'), 1),
    ('320-sl-text2', Size(320, 700), Brightness.light, Locale('sl'), 2),
  ];

  for (final (name, size, brightness, locale, scale) in views) {
    final sl = locale.languageCode == 'sl';
    testWidgets('refused ownership transfer $name', (tester) async {
      final chat = _RefusingChat();
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        brightness: brightness,
        locale: locale,
        textScale: scale,
        extraProviders: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        child: const Scaffold(),
      );
      final page = tester.element(find.byType(Scaffold));
      final l10n = AppLocalizations.of(page)!;
      showKubusDialog<String?>(
        context: page,
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: const MembersDialog(
            members: [
              {'wallet': 'w1', 'displayName': 'Ana', 'role': 'member'}
            ],
            conversationId: 'c1',
            isOwner: true,
          ),
        ),
      );
      await _frames(tester, 5);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await _frames(tester, 5);
      await tester.tap(find.text(l10n.messagesManageMemberAction));
      await _frames(tester, 5);
      final transfer =
          find.widgetWithText(TextButton, l10n.messagesTransferOwnershipAction);
      await tester.ensureVisible(transfer);
      await tester.tap(transfer);
      await _frames(tester, 5);
      await tester.ensureVisible(transfer);
      await tester.tap(transfer);
      await _frames(tester, 5);
      expect(errors, isEmpty);
      await picture(tester, 'transfer-refused-$name', size);
      FlutterError.onError = previous;
      await finish(tester);
      chat.dispose();
    });

    testWidgets('title and danger zone $name', (tester) async {
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        brightness: brightness,
        locale: locale,
        textScale: scale,
        child: Builder(
          builder: (context) => Scaffold(
            backgroundColor: KubusFamilyColors.of(context).ground,
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(21),
              child: Builder(builder: (context) {
                final l10n = AppLocalizations.of(context)!;
                return SecurityDangerZone(rows: [
                  SecurityMethodRow(
                    title: l10n.walletBackupProtectionDeleteBackupAction,
                    description: l10n.securityHubDeleteBackupRowDescription,
                    icon: Icons.delete_forever_outlined,
                    status: SecurityHubStatus.destructive,
                    statusLabel: l10n.securityHubStatusDestructive,
                    actions: [
                      SecurityMethodAction(
                        label: l10n.securityHubDeleteBackupAction,
                        destructive: true,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ]);
              }),
            ),
          ),
        ),
      );
      expect(errors, isEmpty);
      await tester.pump(const Duration(milliseconds: 600));
      debugPrint(
          'DZ ${tester.getRect(find.byType(SecurityDangerZone))} ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList()}');
      await picture(tester, 'danger-zone-$name', size);
      showKubusDialog<void>(
        context: tester.element(find.byType(SecurityDangerZone)),
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: KubusAlertDialog(
            title: Text(
                sl ? 'Zapustiš brez shranjevanja?' : 'Leave without saving?'),
            content: Text(sl
                ? 'Spremembe se bodo izgubile.'
                : 'Your changes will be lost.'),
            actions: [
              TextButton(onPressed: () {}, child: Text(sl ? 'Ostani' : 'Stay')),
              FilledButton(
                  onPressed: () {}, child: Text(sl ? 'Zapusti' : 'Leave')),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await picture(tester, 'dialog-title-$name', size);
      FlutterError.onError = previous;
      await finish(tester);
    });

    Future<AppLocalizations> post(WidgetTester tester) async {
      final previous = FlutterError.onError;
      await pumpProductSurface(
        tester,
        child: PostDetailScreen(
          post: CommunityPost(
            id: 'post-1',
            authorId: _account,
            authorName: 'Ana',
            content: 'A mural.',
            timestamp: DateTime.utc(2026, 10, 1),
          ),
        ),
        size: size,
        brightness: brightness,
        locale: locale,
        textScale: scale,
        signedInProfile: UserProfile(
          id: _account,
          userId: _account,
          walletAddress: '',
          username: 'ana',
          displayName: 'Ana',
          bio: '',
          avatar: '',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        settle: const Duration(milliseconds: 500),
      );
      FlutterError.onError = previous;
      await _frames(tester);
      return AppLocalizations.of(
          tester.element(find.byType(PostDetailScreen)))!;
    }

    if (scale == 1) {
      testWidgets('post edit refused $name', (tester) async {
        final l10n = await post(tester);
        await tester.tap(find
            .byTooltip(MaterialLocalizations.of(
                    tester.element(find.byType(PostDetailScreen)))
                .showMenuTooltip)
            .first);
        await _frames(tester, 5);
        await tester.tap(find.text(l10n.commonEdit));
        await _frames(tester, 5);
        await tester.tap(find.text(l10n.commonSave));
        await _frames(tester);
        await picture(tester, 'post-edit-refused-$name', size);
        await finish(tester);
      });

      testWidgets('comment edit refused $name', (tester) async {
        final l10n = await post(tester);
        final menu = find.descendant(
          of: find.byType(CommunityCommentRow),
          matching: find.byType(PopupMenuButton<String>),
        );
        await tester.ensureVisible(menu);
        await tester.tap(menu);
        await _frames(tester, 5);
        await tester.tap(find.text(l10n.commonEdit).last);
        await _frames(tester, 5);
        await tester.enterText(find.byType(TextFormField), 'Changed');
        await tester.tap(find.text(l10n.commonSave));
        await _frames(tester);
        await picture(tester, 'comment-edit-refused-$name', size);
        await finish(tester);
      });
    }
  }
}
