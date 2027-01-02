import 'dart:convert';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/community_comments_provider.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/widgets/community/community_comment_row.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import 'package:art_kubus/widgets/common/kubus_problem_line.dart';

/// A save that failed is said inside the dialog or sheet that stays open: a
/// notice of the page would be behind it.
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
  if (request.url.path == '/api/analytics/app') return _json({'success': true});
  if (request.method == 'GET') return http.Response('{}', 404);
  return http.Response('{}', 500);
}

Future<void> _frames(WidgetTester tester, [int count = 60]) async {
  for (var i = 0; i < count; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    BackendApiService()
      ..resetCredentialStoreForTesting()
      ..setHttpClient(MockClient(_handle))
      ..setAuthTokenForTesting('test-token');
  });

  tearDown(() {
    AccountIdentity.setAccountKey('');
    BackendApiService()
      ..setAuthTokenForTesting(null)
      ..setHttpClient(http.Client());
  });

  Future<AppLocalizations> open(WidgetTester tester) async {
    AccountIdentity.setAccountKey(_account);
    final prior = FlutterError.onError;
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
      size: const Size(390, 1600),
      settle: const Duration(milliseconds: 500),
    );
    FlutterError.onError = prior;
    await _frames(tester);
    return AppLocalizations.of(tester.element(find.byType(PostDetailScreen)))!;
  }

  Future<void> finish(WidgetTester tester) async {
    SocketService().disconnect();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
  }

  testWidgets('a comment edit that fails says so in its dialog',
      (tester) async {
    final l10n = await open(tester);
    final menu = find.descendant(
      of: find.byType(CommunityCommentRow),
      matching: find.byTooltip(l10n.commonMore),
    );
    if (menu.evaluate().isEmpty) {
      debugPrint(
          'ERR ${tester.element(find.byType(PostDetailScreen)).read<CommunityCommentsProvider>().errorForPost('post-1')}');
    }
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await _frames(tester, 5);
    await tester.tap(find.text(l10n.commonEdit).last);
    await _frames(tester, 5);
    final field = find.descendant(
        of: find.byType(KubusAlertDialog), matching: find.byType(TextField));
    await tester.enterText(field, '  ');
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, l10n.commonSave))
            .onPressed,
        isNull,
        reason: 'an empty comment is not sent');
    await tester.enterText(field, 'Changed');
    await tester.pump();
    await tester.tap(find.text(l10n.commonSave));
    await _frames(tester);
    expect(
      // R68: the square and the words under the field, above the actions.
      find.descendant(
          of: find.byType(KubusAlertDialog),
          matching: find.widgetWithText(
              KubusProblemLine, l10n.commentEditFailedToast)),
      findsOneWidget,
    );
    // The whole sentence is read, also where it needs more than one line.
    expect(
      tester
          .renderObject<RenderParagraph>(find.descendant(
              of: find.text(l10n.commentEditFailedToast),
              matching: find.byType(RichText)))
          .didExceedMaxLines,
      isFalse,
    );
    expect(find.byType(SnackBar), findsNothing);
    await finish(tester);
  });

  testWidgets('a post edit that fails says so in its sheet', (tester) async {
    final l10n = await open(tester);
    if (find.byTooltip('Show menu').evaluate().isEmpty) {
      debugPrint(
          'SCREEN ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList()}');
    }
    await tester.tap(find.byTooltip('Show menu').first);
    await _frames(tester, 5);
    await tester.tap(find.text(l10n.commonEdit));
    await _frames(tester, 5);
    await tester.tap(find.text(l10n.commonSave));
    await _frames(tester);
    expect(find.byKey(const ValueKey('post-edit-error')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await finish(tester);
  });
}
