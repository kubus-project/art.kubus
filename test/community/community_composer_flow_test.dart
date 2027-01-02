import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:art_kubus/community/community_interactions.dart';
import 'package:art_kubus/providers/community_hub_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/community/community_screen.dart';
import 'package:art_kubus/screens/community/group_feed_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_community_screen.dart';
import 'package:art_kubus/models/community_group.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/socket_service.dart';
import 'package:art_kubus/providers/wallet_provider.dart';
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:art_kubus/widgets/community/community_composer_layout.dart';
import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/community/community_post_card.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/common/kubus_square_button.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/product_v5_qa_fixtures.dart';
import '../support/account_session_fixture.dart';
import '../support/qa_font_loader.dart';
import '../helpers/secure_storage_absent.dart';
import '../support/frames.dart';

/// Mock-authenticated integration test of the real mobile Community composer.
///
/// Authentication uses two seams that already exist: `ProfileProvider
/// .setCurrentUser` and `BackendApiService.setAuthTokenForTesting`. The HTTP
/// client and the platform image picker are faked. This is not browser QA and
/// does not prove a real session works. It proves the composer's publish flow
/// against scripted API behaviour.
/// Multi-item tests describe the enabled mode. Under
/// `--dart-define=COMMUNITY_MULTI_MEDIA_ENABLED=false` they are skipped, and
/// the single-attachment test below runs instead.
final bool _skipUnlessMulti = !AppConfig.enableCommunityMultiMedia;
final _l10n = lookupAppLocalizations(const Locale('en'));
final _wallet = qaOwner().walletAddress;

String _jwt() {
  String b64(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1));
  return '${b64({'alg': 'none'})}.'
      '${b64({
        'walletAddress': _wallet,
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
}

const _accountId = '6f1c1d2e-3a4b-4c5d-8e9f-0a1b2c3d4e5f';

class _CommunityWallet extends WalletProvider {
  _CommunityWallet() : super(deferInit: true);

  String? _address;

  @override
  String? get currentWalletAddress => _address;

  void setAddress(String? value) {
    _address = value;
    notifyListeners();
  }
}

/// A signed-in account with no wallet: the token names the account id only.
String _walletlessJwt() {
  String b64(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 1));
  return '${b64({'alg': 'none'})}.'
      '${b64({
        'user_id': _accountId,
        'exp': exp.millisecondsSinceEpoch ~/ 1000,
      })}.sig';
}

class _FakePicker extends ImagePickerPlatform {
  @override
  Future<XFile?> getVideo(
          {required ImageSource source,
          CameraDevice preferredCameraDevice = CameraDevice.rear,
          Duration? maxDuration}) async =>
      XFile.fromData(Uint8List.fromList([0, 0, 0, 24]),
          path: 'clip.mp4', mimeType: 'video/mp4');
  List<XFile> files = <XFile>[];

  /// image_picker routes a limit of one (one slot left, or the switch off)
  /// through the single-image call.
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async =>
      files.isEmpty ? null : files.first;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async =>
      files;
}

class _Api {
  /// Upload file names that must fail, with how many more times to fail.
  final Map<String, int> failUpload = <String, int>{};
  bool rateLimited = false;
  int limitedAttempts = 0;
  int createFailures = 0;
  Completer<void>? holdCreate;
  bool alreadyCommitted = false;
  bool groupMembershipRequired = false;
  bool seedRepostPost = false;
  int repostCalls = 0;
  int repostFailures = 0;
  int searchFailures = 0;
  Completer<void>? holdSearch;
  int trendingFailures = 0;
  Completer<void>? holdRepost;
  final List<String> uploads = <String>[];
  final List<Map<String, dynamic>> creates = <Map<String, dynamic>>[];
  int created = 0;

  http.StreamedResponse _json(int status, Object body) => http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        status,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );

  Future<http.StreamedResponse> handle(
    http.BaseRequest request,
    http.ByteStream body,
  ) async {
    final path = request.url.path;
    final bytes = await body.toBytes();
    if (request.method == 'GET' && path == '/api/search/trending') {
      if (trendingFailures > 0) {
        trendingFailures--;
        return _json(500, {'success': false, 'error': 'search unavailable'});
      }
      return _json(200, {'success': true, 'trending': <dynamic>[]});
    }
    if (request.method == 'GET' && path == '/api/search') {
      if (searchFailures > 0) {
        searchFailures--;
        return _json(500, {'success': false, 'error': 'search unavailable'});
      }
      final held = holdSearch;
      if (held != null) {
        await held.future;
        return _json(200, {
          'success': true,
          'results': {
            'profiles': [
              {'id': 'u-ana', 'username': 'ana', 'displayName': 'Ana Kos'},
            ],
          },
        });
      }
      return _json(200, {'success': true, 'results': <String, dynamic>{}});
    }
    if (request.method == 'GET' &&
        (path == '/api/community/posts' ||
            path.contains('/groups/') && path.endsWith('/posts')) &&
        seedRepostPost) {
      return _json(200, {
        'success': true,
        'data': [
          {
            'id': 'repost-source-1',
            'content': 'Original post for repost.',
            'postType': 'text',
            'mediaUrls': <String>[],
            'createdAt': DateTime(2026, 12, 8).toIso8601String(),
            'author': {
              'walletAddress': '0x0000000000000000000000000000000000000003',
              'username': 'ana',
              'displayName': 'Ana Kos',
            },
            'stats': <String, dynamic>{},
          },
        ],
      });
    }
    if (request.method == 'POST' && path == '/api/community/posts/repost') {
      repostCalls++;
      await holdRepost?.future;
      if (repostFailures > 0) {
        repostFailures--;
        return _json(500, {'success': false, 'error': 'repost failed'});
      }
      final payload = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return _json(201, {
        'success': true,
        'data': {
          'id': 'repost-created-1',
          'content': (payload['content'] as String?) ?? 'Repost',
          'postType': 'repost',
          'originalPostId': payload['originalPostId'],
          'mediaUrls': <String>[],
          'createdAt': DateTime(2026, 12, 8).toIso8601String(),
          'author': {
            'walletAddress': _wallet,
            'username': 'ana_kovac',
            'displayName': 'Ana Kovač',
          },
          'stats': <String, dynamic>{},
        },
      });
    }
    if (request.method == 'POST' && path == '/api/upload') {
      final text = latin1.decode(bytes);
      final match = RegExp(r'filename="([^"]+)"').firstMatch(text);
      final name = match!.group(1)!;
      if (rateLimited) {
        limitedAttempts++;
        return http.StreamedResponse(
            Stream.value(utf8.encode(jsonEncode({
              'success': false,
              'errorCode': 'UPLOAD_RATE_LIMITED',
              'error': 'Too many uploads',
              'retryAfterSeconds': 45,
            }))),
            429,
            headers: {
              'content-type': 'application/json; charset=utf-8',
              'retry-after': '45',
            });
      }
      final remaining = failUpload[name] ?? 0;
      if (remaining > 0) {
        failUpload[name] = remaining - 1;
        return _json(500, {'success': false, 'error': 'Upload failed'});
      }
      uploads.add(name);
      return _json(200, {
        'success': true,
        'data': {'relativeUrl': '/uploads/profiles/posts/$name'},
      });
    }
    if (request.method == 'POST' &&
        (path == '/api/community/posts' ||
            path.endsWith('/posts') && path.startsWith('/api/groups/'))) {
      if (groupMembershipRequired &&
          path.startsWith('/api/groups/') &&
          path.endsWith('/posts')) {
        return _json(403, {
          'success': false,
          'error': 'Join the group before posting.',
        });
      }
      final payload = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      creates.add(payload);
      await holdCreate?.future;
      if (alreadyCommitted) {
        return _json(409, {
          'success': false,
          'errorCode': 'COMMUNITY_POST_ALREADY_COMMITTED',
        });
      }
      if (createFailures > 0) {
        createFailures--;
        return _json(500, {'success': false, 'error': 'create failed'});
      }
      created++;
      return _json(201, {
        'success': true,
        'data': {
          'id': 'post-${creates.length}',
          'content': payload['content'],
          'postType': payload['postType'],
          'mediaUrls': payload['mediaUrls'],
          'createdAt': DateTime(2026, 10, 8).toIso8601String(),
          'author': {
            'walletAddress': _wallet,
            'username': 'ana_kovac',
            'displayName': 'Ana Kovač',
          },
          'stats': <String, dynamic>{},
        },
      });
    }
    return _json(200, {'success': true, 'data': <dynamic>[]});
  }
}

/// A session whose profile is known to be usable but is not in hand.
class _ProfileNotLoaded extends ProfileProvider {
  @override
  bool get hasUsablePublicProfile => true;

  @override
  UserProfile? get currentUser => null;

  @override
  Future<void> loadAuthenticatedProfile() async {}
}

Future<void> _settle(WidgetTester tester, [int steps = 20]) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls to a control as a person would, then presses it.
Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

Finder _postPageTitle([AppLocalizations? l10n]) => find.byWidgetPredicate(
      (widget) =>
          widget is KubusSquareTitle &&
          widget.title == (l10n ?? _l10n).communityComposerPageTitle,
      description: 'KubusSquareTitle(post page)',
      // The page scrolls, so its title may stand above the view.
      skipOffstage: false,
    );

void main() {
  installEmptySecureStorage();
  // Real letters for the pictures, when they are asked for.
  if (Platform.environment['KUBUS_FRAMES'] != null) {
    setUpAll(QaFontLoader.ensureLoaded);
  }
  for (final surface in ['mobile', 'inline', 'dialog', 'group']) {
    group(surface, () {
      late _Api api;
      late _FakePicker picker;

      Future<void> openComposer(WidgetTester tester, int photoCount,
          {Size? size,
          double textScale = 1,
          Locale? locale,
          Brightness brightness = Brightness.light,
          ProfileProvider? profileProvider,
          Map<String, WidgetBuilder> routes =
              const <String, WidgetBuilder>{}}) async {
        final l10n = lookupAppLocalizations(locale ?? const Locale('en'));
        picker.files = <XFile>[
          for (var i = 0; i < photoCount; i++)
            XFile.fromData(
                File('test/fixtures/community/photo-${i % 10}.png')
                    .readAsBytesSync(),
                path: 'photo-$i.png',
                mimeType: 'image/png'),
        ];
        final prior = FlutterError.onError;
        await pumpProductSurface(
          tester,
          child: surface == 'group'
              ? GroupFeedScreen(
                  group: CommunityGroupSummary(
                      id: '22222222-2222-4222-8222-222222222222',
                      name: 'QA group',
                      isPublic: true,
                      ownerWallet: _wallet,
                      memberCount: 1,
                      isMember: true,
                      isOwner: true))
              : surface == 'mobile'
                  ? const CommunityScreen()
                  : const DesktopCommunityScreen(),
          size: size ??
              (surface == 'mobile'
                  ? const Size(390, 844)
                  : const Size(1440, 1000)),
          locale: locale ?? const Locale('en'),
          brightness: brightness,
          textScale: textScale,
          signedInProfile: profileProvider == null ? qaOwner() : null,
          profileProvider: profileProvider,
          routes: routes,
        );
        // The harness collects render errors; restore the handler so a failing
        // expect reports instead of hanging the test.
        FlutterError.onError = prior;
        if (surface == 'mobile') {
          // The phone Feed's "+" replaced the floating button.
          await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        } else if (surface == 'dialog') {
          await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        } else if (surface == 'inline') {
          await tester.tap(find.text(l10n.communityFeedComposerEntry).first);
        }
        await _settle(tester);
        if (surface == 'mobile') {
          // The word alone is also the chosen kind and the action.
          expect(_postPageTitle(l10n), findsOneWidget);
        }
        final add = find.byTooltip(l10n.communityComposerMediaAddPhotos);
        await _press(tester, add);
        await _settle(tester);
      }

      Future<void> openRepostComposer(WidgetTester tester,
          {required bool desktop,
          bool group = false,
          bool detail = false}) async {
        // Keep account-scoped reads left on an earlier test's fake clock out
        // of this session, as the visual test does.
        AccountIdentity.resetForTesting();
        AccountIdentity.notifyListenersChanged();
        BackendApiService().resetCredentialStoreForTesting();
        api.seedRepostPost = true;
        final prior = FlutterError.onError;
        await pumpProductSurface(
          tester,
          child: group
              ? GroupFeedScreen(
                  group: CommunityGroupSummary(
                    id: '22222222-2222-4222-8222-222222222222',
                    name: 'QA group',
                    isPublic: true,
                    ownerWallet: _wallet,
                    memberCount: 1,
                    isMember: true,
                    isOwner: true,
                  ),
                )
              : detail
                  ? PostDetailScreen(
                      post: CommunityPost(
                        id: 'repost-source-1',
                        authorName: 'Ana Kos',
                        authorUsername: 'ana',
                        authorWallet:
                            '0x0000000000000000000000000000000000000003',
                        content: 'Original post for repost.',
                        timestamp: DateTime(2026, 12, 8),
                      ),
                    )
                  : desktop
                      ? const DesktopCommunityScreen()
                      : const CommunityScreen(),
          size: desktop ? const Size(1440, 900) : const Size(390, 844),
          signedInProfile: qaOwner(),
        );
        // As in openComposer: a failing expect must report, not hang.
        FlutterError.onError = prior;
        await _settle(tester, 10);
        // The feed's read finishes in real time, not on the test clock.
        final source = find.textContaining('Original post for repost');
        if (!detail) {
          for (var i = 0; i < 30 && source.evaluate().isEmpty; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 100)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
        }
        if (group) {
          // The first post stands under the form on a phone.
          for (var i = 0; i < 12 && source.evaluate().isEmpty; i++) {
            await tester.drag(
                find.byType(Scrollable).first, const Offset(0, -200));
            await _settle(tester, 4);
          }
        }
        expect(source, findsOneWidget);
        final card = find.byType(CommunityPostCard).first;
        final repost = find.descendant(
          of: card,
          matching: find.bySemanticsLabel(_l10n.communityRepostButtonLabel),
        );
        await _press(tester, repost);
        await _settle(tester, 12);
        // One choice on every screen: at once, or with words of one's own.
        expect(find.text(_l10n.communityQuickRepostAction), findsOneWidget);
        await _press(tester, find.text(_l10n.communityRepostWithCommentAction));
        await _settle(tester, 12);
        expect(find.byType(CommunityComposerFormBody), findsWidgets);
      }

      Finder postButton() => find.byKey(
            const ValueKey<String>('community_composer_submit'),
          );

      Finder bodyField() => find.descendant(
            of: find.byType(CommunityComposerTextField).last,
            matching: find.byType(EditableText),
          );

      Finder repostButton() => postButton().last;

      // The button of the form says the same word.
      Finder repostTitle() => find.descendant(
            of: find.byType(CommunityComposerHeaderBar),
            matching: find.text(_l10n.postDetailRepostTitle),
          );

      setUp(() async {
        api = _Api();
        picker = _FakePicker();
        ImagePickerPlatform.instance = picker;
        // The wallet session this file starts from. Each test begins with
        // the same preferred wallet, so no earlier test leaks into it.
        BackendApiService()
          ..setHttpClient(MockClient.streaming(api.handle))
          ..setPreferredWalletAddress(_wallet, persist: false)
          ..setAuthTokenForTesting(_jwt());
        // Last: the session above makes the app-wide block list open the
        // storage, and a storage opened here never answers on a test's clock.
        await pumpEventQueue();
        SharedPreferences.setMockInitialValues(
            <String, Object>{'wallet': _wallet});
      });

      tearDown(() => BackendApiService()
        ..setAuthTokenForTesting(null)
        ..setPreferredWalletAddress(null, persist: false));

      Future<void> flush(WidgetTester tester) async {
        // The real providers open a socket and reconnect on a timer. Disconnect
        // after it has been created, then let the timers run out.
        for (var round = 0; round < 3; round++) {
          SocketService().disconnect();
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(seconds: 1));
          }
        }
      }

      if (surface == 'mobile') {
        testWidgets('the own portrait beside the words writes a post too',
            (tester) async {
          final prior = FlutterError.onError;
          await pumpProductSurface(
            tester,
            child: const CommunityScreen(),
            size: const Size(390, 844),
            signedInProfile: qaOwner(),
          );
          FlutterError.onError = prior;
          await tester.tap(find.byKey(
              const ValueKey<String>('community-feed-composer-portrait')));
          await _settle(tester);
          expect(_postPageTitle(), findsOneWidget);
          await flush(tester);
        });
      }

      testWidgets('ten photos publish in order with one create request',
          (tester) async {
        await openComposer(tester, 10);
        expect(find.text('10 of 10 selected'), findsWidgets);

        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(api.creates, hasLength(1));
        expect(api.creates.single['mediaUrls'], [
          for (var i = 0; i < 10; i++) '/uploads/profiles/posts/photo-$i.png',
        ]);
        expect(api.creates.single['postType'], 'image');
        expect(api.creates.single['content'],
            _l10n.desktopCommunitySharedPhotoFallbackContent);
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('all post writers use the shared body and labelled field',
          (tester) async {
        await openComposer(tester, 0);

        expect(find.byType(CommunityComposerFormBody), findsOneWidget,
            reason: '$surface must use the one shared post form body');
        expect(find.byType(CommunityComposerTextField), findsOneWidget,
            reason: '$surface must use the labelled square family field');
        expect(
            find.descendant(
              of: find.byType(CommunityComposerTextField),
              matching: find.byType(CreatorTextBox),
            ),
            findsOneWidget,
            reason: '$surface must paint the family field used by creators');
        if (surface == 'dialog') {
          expect(find.text(_l10n.communityComposerTextHint), findsOneWidget);
          expect(find.text(_l10n.desktopCommunityComposerWhatsHappeningHint),
              findsNothing);
        }
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('phone submit follows whether the post has content',
          (tester) async {
        await openComposer(tester, 0);
        final action = find.byKey(
          const ValueKey<String>('community_composer_submit'),
        );
        final field = find.descendant(
          of: find.byType(CommunityComposerTextField),
          matching: find.byType(EditableText),
        );
        expect(tester.widget<KubusSquareButton>(action).onPressed, isNull);
        await tester.enterText(field, 'A complete post');
        await tester.pump();
        expect(tester.widget<KubusSquareButton>(action).onPressed, isNotNull);
        await tester.enterText(field, '   ');
        await tester.pump();
        expect(tester.widget<KubusSquareButton>(action).onPressed, isNull);
        await flush(tester);
      },
          skip: surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      for (final language in const ['en', 'sl']) {
        testWidgets('R74 kind is one accessible choice in $language',
            (tester) async {
          final locale = Locale(language);
          final l10n = lookupAppLocalizations(locale);
          await openComposer(tester, 0, locale: locale);
          final form = find.byType(CommunityComposerFormBody);

          expect(
              find.descendant(
                  of: form, matching: find.byType(RadioGroup<String>)),
              findsOneWidget,
              reason: 'R74 exposes the kind as one screen-reader choice');
          expect(
              find.descendant(
                  of: form,
                  matching: find.text(l10n.communityComposerKindLabel)),
              findsOneWidget);
          expect(
              find.descendant(
                  of: form,
                  matching:
                      find.text(l10n.communityComposerCategoryArtDropLabel)),
              findsOneWidget,
              reason: 'R74 keeps Share artwork / Deli umetnino on every form');
          expect(
              find.descendant(
                  of: form, matching: find.textContaining('Art drop')),
              findsNothing,
              reason: 'R74 removes the old category wording');
          expect(
            tester.getSemantics(
              find.descendant(
                of: find.byType(RadioGroup<String>),
                matching: find
                    .bySemanticsLabel(l10n.communityComposerCategoryPostLabel),
              ),
            ),
            isSemantics(
              hasCheckedState: true,
              isChecked: true,
              isInMutuallyExclusiveGroup: true,
            ),
          );
          await flush(tester);
        }, timeout: const Timeout(Duration(seconds: 120)));
      }

      testWidgets('R74 gives Tags and Mentions one label with Search',
          (tester) async {
        await openComposer(tester, 0);
        final form = find.byType(CommunityComposerFormBody).last;
        expect(
            find.descendant(
              of: form,
              matching: find.text(_l10n.communityComposerTagsLabel),
            ),
            findsOneWidget,
            reason: 'R74 keeps one visible label over each field');
        expect(
            find.descendant(
              of: form,
              matching: find.text(_l10n.communityComposerMentionsLabel),
            ),
            findsOneWidget,
            reason: 'R74 removes the duplicate label above the tag editor');
        expect(
            find.descendant(of: form, matching: find.text(_l10n.commonSearch)),
            findsNWidgets(2),
            reason: 'R74 puts Search at the right end of each label line');
        await flush(tester);
      },
          skip: surface == 'group',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('the mention search closes without an error', (tester) async {
        await openComposer(tester, 0);
        final search = find.descendant(
          of: find.byType(CommunityComposerFormBody).last,
          matching: find.text(_l10n.commonSearch),
        );
        await _press(tester, search.last);
        await _settle(tester);
        expect(find.text(_l10n.desktopCommunityMentionDialogTitle),
            findsOneWidget);

        // People found for words that are gone stay away.
        api.holdSearch = Completer<void>();
        final field = find.descendant(
            of: find.byType(KubusAlertDialog),
            matching: find.byType(TextField));
        await tester.enterText(field, 'ana');
        await _settle(tester, 4);
        await tester.tap(find.byTooltip(_l10n.commonClear));
        api.holdSearch!.complete();
        await _settle(tester);
        expect(find.text('Ana Kos'), findsNothing);
        await tester.enterText(field, 'ana');
        await _settle(tester);
        expect(find.text('Ana Kos'), findsOneWidget);

        api.searchFailures = 1;
        await tester.enterText(field, 'nina');
        await _settle(tester);
        expect(find.text(_l10n.desktopCommunitySearchFailedTryAgain),
            findsOneWidget);
        expect(find.text(_l10n.desktopCommunitySearchNoResults), findsNothing);

        await tester.tap(find.text(_l10n.commonCancel).last);
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await flush(tester);
      },
          skip: surface == 'group' || surface == 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('R74 keeps the 208 px action at the form right edge',
          (tester) async {
        await openComposer(tester, 0, size: const Size(1440, 900));
        final form = find.byType(CommunityComposerFormBody).last;
        final action = postButton();
        expect(tester.getSize(action).width, 208);
        expect(tester.getBottomRight(action).dx,
            closeTo(tester.getBottomRight(form).dx, 0.1));
        await flush(tester);
      },
          skip:
              surface != 'inline' && surface != 'dialog' && surface != 'group',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a signed-in account without a loaded profile gets R74 Retry',
          (tester) async {
        final profile = _ProfileNotLoaded();
        addTearDown(profile.dispose);
        await openComposer(tester, 0, profileProvider: profile);
        final field = find.descendant(
          of: find.byType(CommunityComposerTextField),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(field);
        await tester.enterText(
            field, 'Keep these words until the profile loads');
        // A focused field scrolls itself into view on the next frame.
        await tester.pump(const Duration(milliseconds: 300));
        await _press(tester, postButton());
        await _settle(tester);

        expect(find.text(_l10n.commonDidNotLoad), findsOneWidget,
            reason: 'R74 shows the profile read failure in the form');
        expect(find.text(_l10n.commonRetry), findsOneWidget);
        expect(api.uploads, isEmpty);
        expect(api.creates, isEmpty);
        expect(find.text('Keep these words until the profile loads'),
            findsOneWidget);

        await _press(tester, find.text(_l10n.commonRetry));
        await _settle(tester);
        expect(find.text(_l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text('Keep these words until the profile loads'),
            findsOneWidget);
        await flush(tester);
      },
          skip: surface != 'inline' && surface != 'dialog',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('R74 real phone form keeps one measured left edge',
          (tester) async {
        await openComposer(tester, 0, size: const Size(390, 844));
        final title = _postPageTitle();
        final category = find.byType(RadioGroup<String>);
        final field = find.byType(CommunityComposerTextField);
        final links = find.byType(CommunityComposerAddActions);
        final media = find.byType(CommunityComposerMediaTray);
        final leftEdges = <double>[
          // The title is as wide as the page; its drawing starts at its gutter.
          tester.getTopLeft(title).dx +
              tester.widget<KubusSquareTitle>(title).gutter,
          tester.getTopLeft(category).dx,
          tester.getTopLeft(field).dx,
          tester.getTopLeft(links).dx,
          tester.getTopLeft(media).dx,
        ];
        expect(leftEdges, everyElement(closeTo(21, 0.5)),
            reason:
                'R74 aligns the actual phone title, field, links and pictures');
        await flush(tester);
      },
          skip: surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a walletless signed-in account posts as itself',
          (tester) async {
        // Email or Google account: nothing stored under a wallet key, only the
        // account id in the session. The pre-gate must not stop it.
        SharedPreferences.setMockInitialValues(<String, Object>{});
        // setUp left the device on a wallet session, so that wallet is still
        // the preferred one when this account signs in (the account switch).
        BackendApiService().setAuthTokenForTesting(_walletlessJwt());
        await openComposer(tester, 1);

        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(find.text(_l10n.communityPostingNeedsWalletToast), findsNothing);
        expect(api.creates, hasLength(1));
        expect(api.created, 1);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a wallet that only lies on this device stops no post',
          (tester) async {
        // The account of the session never linked the stored wallet.
        final token = _walletlessJwt();
        BackendApiService().setAuthTokenForTesting(token);
        await openComposer(tester, 1,
            profileProvider: ProfileProvider()
              ..setCurrentUser(
                  qaOwner().copyWith(userId: _accountId, walletAddress: '')));

        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(find.text(_l10n.communityPostingNeedsWalletToast), findsNothing);
        expect(api.creates, hasLength(1));
        expect(BackendApiService().getAuthToken(), token);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'mixed media reorders, removes and publishes the visible order',
          (tester) async {
        await openComposer(tester, 3);
        final video = find.byTooltip(_l10n.communityComposerMediaAddVideo);
        await tester.ensureVisible(video);
        await tester.tap(video);
        await _settle(tester);
        Finder tray() => find.byType(CommunityComposerMediaTray).last;
        final controller =
            tester.widget<CommunityComposerMediaTray>(tray()).controller;
        expect(controller.items.map((i) => i.name),
            ['photo-0.png', 'photo-1.png', 'photo-2.png', 'clip.mp4']);
        final move = find
            .descendant(
                of: tray(),
                matching: find.byTooltip(_l10n.communityComposerMediaMoveLater))
            .first;
        await _press(tester, move);
        await _settle(tester);
        expect(controller.items.map((i) => i.name),
            ['photo-1.png', 'photo-0.png', 'photo-2.png', 'clip.mp4']);
        final remove = find
            .descendant(
                of: tray(), matching: find.byTooltip(_l10n.commonRemove))
            .first;
        await _press(tester, remove);
        await _settle(tester);
        expect(controller.items.map((i) => i.name),
            ['photo-0.png', 'photo-2.png', 'clip.mp4']);
        await _press(tester, postButton());
        await _settle(tester, 60);
        expect(api.creates, hasLength(1));
        expect(api.creates.single['mediaUrls'], [
          '/uploads/profiles/posts/photo-0.png',
          '/uploads/profiles/posts/photo-2.png',
          '/uploads/profiles/posts/clip.mp4'
        ]);
        expect(api.creates.single['postType'], 'video');
        expect(controller.items, isEmpty, reason: 'success clears the draft');
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('an eleventh photo is not added', (tester) async {
        await openComposer(tester, 11);
        expect(find.text('10 of 10 selected'), findsWidgets);
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'a failed third upload keeps the draft and a retry resumes there',
          (tester) async {
        api.failUpload['photo-2.png'] =
            1000; // the client retries 5xx, so fail persistently
        await openComposer(tester, 5);

        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(api.uploads, ['photo-0.png', 'photo-1.png']);
        expect(api.creates, isEmpty);
        expect(find.text('5 of 10 selected'), findsWidgets);
        if (surface == 'mobile') {
          expect(_postPageTitle(), findsOneWidget);
        }

        api.failUpload.clear();
        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(api.uploads, [for (var i = 0; i < 5; i++) 'photo-$i.png'],
            reason: 'photo-0 and photo-1 are not uploaded twice');
        expect(api.created, 1);
        expect(api.creates.single['mediaUrls'], [
          for (var i = 0; i < 5; i++) '/uploads/profiles/posts/photo-$i.png',
        ]);
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'a failed create unlocks the composer and retry reuses every upload',
          (tester) async {
        api
          ..createFailures = 1 // creation never implicitly retries
          ..holdCreate = Completer<void>();
        await openComposer(tester, 3);

        await _press(tester, postButton());
        await _settle(tester, 30);

        // Uploads done, create pending: the tray is locked.
        expect(api.uploads, hasLength(3));
        expect(api.creates, hasLength(1));
        final tray = find.byType(CommunityComposerMediaTray).last;
        final buttons = tester.widgetList<IconButton>(
          find.descendant(of: tray, matching: find.byType(IconButton)),
        );
        expect(buttons, isNotEmpty);
        expect(buttons.every((b) => b.onPressed == null), isTrue);

        api.holdCreate!.complete();
        await _settle(tester, 30);

        expect(find.text('3 of 10 selected'), findsWidgets,
            reason: 'the draft survives a failed create');
        expect(
            find.text(_l10n.communityComposerSendFailedInline), findsOneWidget,
            reason: 'the failed send is stated in the composer');
        expect(find.text(_l10n.commonRetry), findsOneWidget,
            reason: 'one visible Retry is available on the composer');
        final unlocked = tester.widgetList<IconButton>(
          find.descendant(of: tray, matching: find.byType(IconButton)),
        );
        expect(unlocked.any((b) => b.onPressed != null), isTrue);

        expect(api.creates, hasLength(1),
            reason: 'failed creation is never replayed implicitly');
        expect(api.created, 0);
        api
          ..holdCreate = null
          ..createFailures = 0;
        await _press(tester, find.text(_l10n.commonRetry));
        await _settle(tester, 60);

        expect(api.uploads, hasLength(3), reason: 'no upload is repeated');
        expect(api.created, 1, reason: 'exactly one post is finally created');
        expect(api.creates.last['mediaUrls'], api.creates.first['mediaUrls']);
        expect(api.creates.last['idempotencyKey'],
            api.creates.first['idempotencyKey']);
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          '429 Retry-After preserves the draft and retries only on demand',
          (tester) async {
        api.rateLimited = true;
        await openComposer(tester, 2);
        await _press(tester, postButton());
        for (var i = 0; i < 60 && api.limitedAttempts == 0; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await _settle(tester, 2);
        expect(api.limitedAttempts, 1,
            reason: '45 seconds is not implicitly retried');
        expect(api.creates, isEmpty);
        expect(find.text('2 of 10 selected'), findsWidgets);
        expect(find.textContaining('45'), findsWidgets);
        await _settle(tester, 50);
        expect(api.limitedAttempts, 1);
        api.rateLimited = false;
        await _press(tester, postButton());
        await _settle(tester, 60);
        expect(api.created, 1);
        expect(api.uploads, hasLength(2));
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a double tap sends exactly one create request',
          (tester) async {
        await openComposer(tester, 2);

        await _press(tester, postButton());
        await tester.tap(postButton(), warnIfMissed: false);
        await _settle(tester, 60);

        expect(api.creates, hasLength(1));
        expect(api.uploads, hasLength(2));
        await flush(tester);
      },
          skip: _skipUnlessMulti,
          timeout: const Timeout(Duration(seconds: 120)));
      for (final sending in [false, true]) {
        testWidgets(
            'a real account switch clears open composer media sending=$sending',
            (tester) async {
          await openComposer(tester, 1);
          await tester.enterText(bodyField(), 'A private post');
          await _settle(tester, 5);
          final tray = tester
              .widget<CommunityComposerMediaTray>(
                  find.byType(CommunityComposerMediaTray).last)
              .controller;
          expect(tray.isNotEmpty, isTrue);
          if (sending) {
            api.holdCreate = Completer<void>();
            await _press(tester, postButton());
            await _settle(tester, 30);
            expect(api.creates, hasLength(1));
          }
          AccountSessionFixture.start(accountId: 'next-user');
          AccountIdentity.setAccountKey('next-user');
          AccountIdentity.notifyListenersChanged();
          final stillVisible = tray.isNotEmpty;
          api.holdCreate?.complete();
          await _settle(tester);
          expect(stillVisible, isFalse);
          expect(tray.isNotEmpty, isFalse);
          expect(find.text('A private post'), findsNothing);
          expect(find.byType(CommunityComposerFormBody), findsNothing);
          await flush(tester);
        });
      }
      testWidgets('Already have an account returns to the open phone post',
          (tester) async {
        AccountIdentity.resetForTesting();
        addTearDown(AccountIdentity.resetForTesting);
        AccountSessionFixture.start(accountId: _accountId);
        addTearDown(AccountSessionFixture.end);
        final profile = ProfileProvider()
          ..setCurrentUser(
            qaOwner().copyWith(userId: _accountId, walletAddress: ''),
          );
        addTearDown(profile.dispose);
        Object? signInArguments;
        await openComposer(
          tester,
          0,
          profileProvider: profile,
          routes: <String, WidgetBuilder>{
            '/sign-in': (context) => Builder(
                  builder: (context) {
                    signInArguments =
                        ModalRoute.of(context)?.settings.arguments;
                    return Scaffold(
                      body: TextButton(
                        onPressed: () {
                          AccountSessionFixture.start(accountId: _accountId);
                          profile.setCurrentUser(
                            qaOwner().copyWith(
                              userId: _accountId,
                              walletAddress: '',
                            ),
                          );
                          AccountIdentity.notifyListenersChanged();
                          Navigator.of(context).pop();
                        },
                        child: const Text('return to post'),
                      ),
                    );
                  },
                ),
          },
        );
        await letSessionReadsAnswer(tester);
        const draftText = 'Words in the open phone post.';
        await tester.enterText(bodyField(), draftText);
        await _settle(tester, 5);

        AccountSessionFixture.end();
        profile.signOut();
        await tester.pump();
        await _press(tester, postButton());
        await _settle(tester, 8);
        expect(find.text(_l10n.activationGateHaveAccount), findsOneWidget);
        await _press(tester, find.text(_l10n.activationGateHaveAccount));
        await _settle(tester, 8);

        expect(find.text('return to post'), findsOneWidget);
        expect((signInArguments as Map?)?['returnToOrigin'], isTrue);
        expect(find.text(draftText, skipOffstage: false), findsOneWidget);
        await _press(tester, find.text('return to post'));
        await _settle(tester, 8);
        expect(find.text(draftText), findsOneWidget);
        expect(api.creates, isEmpty,
            reason: 'returning from sign-in does not replay the Post');
        await flush(tester);
      }, skip: surface != 'mobile');

      testWidgets(
          'session and wallet changes keep a private post draft on $surface',
          (tester) async {
        AccountIdentity.resetForTesting();
        addTearDown(AccountIdentity.resetForTesting);
        AccountSessionFixture.start(accountId: _accountId);
        final profile = ProfileProvider()
          ..setCurrentUser(
            qaOwner().copyWith(userId: _accountId, walletAddress: ''),
          );
        addTearDown(profile.dispose);
        final wallet = _CommunityWallet();
        addTearDown(wallet.dispose);
        await openComposer(tester, 1, profileProvider: profile);

        // On a phone the open post covers the feed.
        final root = surface == 'mobile'
            ? find.byType(CommunityScreen, skipOffstage: false)
            : find.byType(DesktopCommunityScreen);
        final rootContext = tester.element(root.first);
        final hub = Provider.of<CommunityHubProvider>(
          rootContext,
          listen: false,
        );
        hub.bindWalletProvider(wallet);
        final media = tester
            .widget<CommunityComposerMediaTray>(
              find.byType(CommunityComposerMediaTray).last,
            )
            .controller;
        const draftText = 'A post across the session gap.';
        await tester.enterText(bodyField(), draftText);
        await _settle(tester, 5);
        for (final address in <String?>[
          'first-wallet-address',
          'changed-wallet-address',
          null,
        ]) {
          wallet.setAddress(address);
          await tester.pump();
          expect(media.isNotEmpty, isTrue);
        }

        api.holdCreate = Completer<void>();
        await _press(tester, postButton());
        for (var i = 0; i < 30 && api.creates.isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(api.creates, hasLength(1));

        api.createFailures = 1;
        AccountSessionFixture.end();
        profile.signOut();
        api.holdCreate!.complete();
        await _settle(tester, 30);
        expect(api.creates, hasLength(1));
        expect(api.created, 0,
            reason: 'the held request fails after the account has ended');
        expect(find.text(draftText), findsOneWidget,
            reason: 'the words stay with the person who typed them');
        expect(
            tester.widget<KubusSquareButton>(postButton()).onPressed, isNotNull,
            reason: 'the mounted composer releases its busy state');

        AccountSessionFixture.start(accountId: _accountId);
        profile.setCurrentUser(
          qaOwner().copyWith(userId: _accountId, walletAddress: ''),
        );
        AccountIdentity.notifyListenersChanged();
        await _settle(tester, 8);
        expect(find.text(draftText), findsOneWidget);
        expect(media.length, 1);
        expect(api.creates, hasLength(1));
        await _press(
            tester, find.byTooltip(_l10n.communityComposerMediaAddPhotos));
        await _settle(tester);
        expect(media.length, 2,
            reason: 'the post that stayed open still takes pictures');

        const revisedDraft = 'A revised post after the session gap.';
        await tester.enterText(bodyField(), revisedDraft);
        await _settle(tester, 5);
        api.holdCreate = null;
        await _press(tester, postButton());
        for (var frame = 0; frame < 30 && api.created == 0; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(api.creates, hasLength(2),
            reason: 'one fresh Post sends the edited draft');
        expect(api.creates.last['content'], revisedDraft);
        expect(api.created, 1);

        await AccountIdentity.runCleanup(
          AccountCleanupKind.signOut,
          BackendApiService().clearAuthWithinCleanup,
        );
        profile.signOut();
        await _settle(tester, 8);
        expect(media.isNotEmpty, isFalse);
        expect(find.text(draftText), findsNothing);
        expect(find.byType(CommunityComposerFormBody), findsNothing);
        await flush(tester);
      }, skip: surface != 'mobile' && surface != 'inline');
      testWidgets('mobile Back asks before discarding a draft', (tester) async {
        await openComposer(tester, 2);
        await _press(
            tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
        await _settle(tester);
        expect(find.text(_l10n.communityComposerDiscardDraft), findsOneWidget);
        await tester.tap(find.text(_l10n.creatorKeepEditing));
        await _settle(tester);
        expect(find.text('2 of 10 selected'), findsWidgets);
        await _press(
            tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
        await _settle(tester);
        await tester.tap(find.text(_l10n.artworkCreatorDiscard));
        await _settle(tester);
        expect(_postPageTitle(), findsNothing);
        await flush(tester);
      },
          skip: _skipUnlessMulti || surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('Back asks before it loses a tag that is only typed',
          (tester) async {
        await openComposer(tester, 0);
        final tagField = find.descendant(
          of: find.byWidgetPredicate((widget) =>
              widget is CreatorTextBox &&
              widget.label == _l10n.communityComposerTagsLabel),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(tagField);
        await tester.enterText(tagField, 'half a tag');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await _press(
            tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
        await _settle(tester);
        expect(find.text(_l10n.communityComposerDiscardDraft), findsOneWidget);
        await tester.tap(find.text(_l10n.creatorKeepEditing));
        await _settle(tester);
        expect(find.text('half a tag'), findsOneWidget);
        await flush(tester);
      },
          skip: _skipUnlessMulti || surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'an open post keeps text and picture across the phone and desktop shell',
          (tester) async {
        picker.files = <XFile>[
          XFile.fromData(
            File('test/fixtures/community/photo-0.png').readAsBytesSync(),
            path: 'resize-photo.png',
            mimeType: 'image/png',
          ),
        ];
        final l10n = lookupAppLocalizations(const Locale('en'));
        final prior = FlutterError.onError;
        await pumpProductSurface(
          tester,
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 900
                ? const DesktopCommunityScreen()
                : const CommunityScreen(),
          ),
          size: const Size(390, 844),
          signedInProfile: qaOwner(),
        );
        // A failing expect must report, not hang.
        FlutterError.onError = prior;
        await tester.tap(find.byTooltip(l10n.communityFabNewPost));
        await _settle(tester);
        await _press(
          tester,
          find.byTooltip(l10n.communityComposerMediaAddPhotos),
        );
        await _settle(tester);

        final textField = find
            .descendant(
              of: find.byType(CommunityComposerTextField).last,
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(textField, 'A draft across both shells.');
        await _settle(tester);
        expect(
          tester
              .widget<CommunityComposerMediaTray>(
                find.byType(CommunityComposerMediaTray),
              )
              .controller
              .items
              .map((item) => item.name),
          ['resize-photo.png'],
        );
        final tagField = find.descendant(
          of: find.byWidgetPredicate((widget) =>
              widget is CreatorTextBox &&
              widget.label == l10n.communityComposerTagsLabel),
          matching: find.byType(EditableText),
        );
        await tester.ensureVisible(tagField);
        await tester.enterText(tagField, 'transport');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _settle(tester);
        expect(find.text('#transport'), findsOneWidget);

        tester.view.physicalSize = const Size(1440, 900);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('A draft across both shells.'), findsOneWidget);
        expect(find.text('#transport'), findsOneWidget);
        expect(
          tester
              .widget<CommunityComposerMediaTray>(
                find.byType(CommunityComposerMediaTray),
              )
              .controller
              .items
              .map((item) => item.name),
          ['resize-photo.png'],
        );

        tester.view.physicalSize = const Size(390, 844);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('A draft across both shells.'), findsOneWidget);
        expect(find.text('#transport'), findsOneWidget);
        expect(
          tester
              .widget<CommunityComposerMediaTray>(
                find.byType(CommunityComposerMediaTray),
              )
              .controller
              .items
              .map((item) => item.name),
          ['resize-photo.png'],
        );

        await _press(tester, postButton());
        await _settle(tester, 60);
        expect(api.creates, hasLength(1));
        expect(api.created, 1);
        expect(api.creates.single['tags'], ['transport']);
        await flush(tester);
      },
          skip: surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));
      testWidgets('Back stays held while publishing and leaves when idle',
          (tester) async {
        api.holdCreate = Completer<void>();
        await openComposer(tester, 2);

        await _press(tester, postButton());
        await _settle(tester, 30);
        expect(api.creates, hasLength(1), reason: 'create is pending');

        await _press(
            tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
        await _settle(tester);
        expect(_postPageTitle(), findsOneWidget,
            reason: 'Back is refused while the post is being sent');

        api.holdCreate!.complete();
        await _settle(tester, 60);
        expect(api.created, 1);
        expect(_postPageTitle(), findsNothing,
            reason: 'the page closes itself after a successful post');

        await tester.tap(find.byTooltip(_l10n.communityFabNewPost));
        await _settle(tester);
        if (surface == 'mobile') {
          expect(_postPageTitle(), findsOneWidget);
        }
        await _press(
            tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
        await _settle(tester);
        expect(_postPageTitle(), findsNothing,
            reason: 'an idle composer can always be closed');
        await flush(tester);
      },
          skip: _skipUnlessMulti || surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('words cannot be added to a post that is being sent',
          (tester) async {
        api.holdCreate = Completer<void>();
        await openComposer(tester, 0);
        final words = bodyField();
        await tester.enterText(words, 'The first words');
        await _settle(tester, 5);
        await _press(tester, postButton());
        await _settle(tester, 30);
        expect(api.creates, hasLength(1), reason: 'create is pending');

        // The page closes when the answer comes, so what was typed after
        // sending would be lost without a word.
        expect(
          tester.state<EditableTextState>(words).widget.focusNode.hasFocus,
          isFalse,
        );
        await tester.tap(words, warnIfMissed: false);
        await tester.pump();
        expect(
          tester.state<EditableTextState>(words).widget.focusNode.hasFocus,
          isFalse,
        );

        api.holdCreate!.complete();
        await _settle(tester, 60);
        expect(api.creates.single['content'], 'The first words');
        expect(_postPageTitle(), findsNothing);
        await flush(tester);
      },
          skip: surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('R74 repost sends once and holds Back while publishing',
          (tester) async {
        api.holdRepost = Completer<void>();
        final desktop = surface == 'inline';
        await openRepostComposer(
          tester,
          desktop: desktop,
          group: surface == 'group',
          detail: surface == 'dialog',
        );
        // The server takes the person's own words only on a repost.
        final form = find.byType(CommunityComposerFormBody).last;
        for (final absent in [
          find.byType(CommunityComposerAddActions),
          find.byType(CommunityComposerMediaTray),
          find.byType(CommunityComposerCategorySelector),
          find.byType(CommunityComposerGroupTarget),
          find.text(_l10n.communityComposerTagsLabel),
          find.text(_l10n.communityComposerMentionsLabel),
        ]) {
          expect(find.descendant(of: form, matching: absent), findsNothing);
        }
        final field = find
            .descendant(
              of: find.descendant(
                of: form,
                matching: find.byType(CommunityComposerTextField),
              ),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(field, 'A thought added to this post.');
        // A focused field scrolls itself into view on the next frame.
        await tester.pump(const Duration(milliseconds: 300));
        await _press(tester, repostButton());
        await _settle(tester, 20);
        expect(api.repostCalls, 1);

        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(repostTitle(), findsOneWidget,
            reason: 'R74 keeps Back held until the repost request settles');
        await tester.tap(repostButton(), warnIfMissed: false);
        await tester.pump();
        expect(api.repostCalls, 1,
            reason: 'R74 does not replay a pending repost');

        api.holdRepost!.complete();
        await _settle(tester, 40);
        expect(api.repostCalls, 1);
        expect(repostTitle(), findsNothing,
            reason: 'the successful repost closes its form');
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'typed reposts ask before Cancel and system Back on both surfaces',
          (tester) async {
        final desktop = surface == 'inline';
        await openRepostComposer(
          tester,
          desktop: desktop,
          group: surface == 'group',
          detail: surface == 'dialog',
        );
        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField).last,
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(field, 'Keep these repost words.');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();

        Future<void> stayAfterLeaveQuestion() async {
          expect(
              find.text(_l10n.communityComposerDiscardDraft), findsOneWidget);
          await _press(tester, find.text(_l10n.creatorKeepEditing));
          await _settle(tester);
          expect(find.text('Keep these repost words.'), findsOneWidget);
        }

        await _press(tester, find.text(_l10n.commonCancel).first);
        await _settle(tester);
        await stayAfterLeaveQuestion();

        await tester.binding.handlePopRoute();
        await _settle(tester);
        await stayAfterLeaveQuestion();
        expect(api.repostCalls, 0);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a repost with no words closes at once', (tester) async {
        final desktop = surface == 'inline';
        await openRepostComposer(
          tester,
          desktop: desktop,
          group: surface == 'group',
          detail: surface == 'dialog',
        );
        await _press(tester, find.text(_l10n.commonCancel).first);
        await _settle(tester);
        expect(repostTitle(), findsNothing);
        expect(find.text(_l10n.communityComposerDiscardDraft), findsNothing);

        await openRepostComposer(
          tester,
          desktop: desktop,
          group: surface == 'group',
          detail: surface == 'dialog',
        );
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(repostTitle(), findsNothing);
        expect(find.text(_l10n.communityComposerDiscardDraft), findsNothing);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a failed quote keeps words and Retry on $surface',
          (tester) async {
        api.repostFailures = 1;
        await openRepostComposer(
          tester,
          desktop: surface == 'inline',
          group: surface == 'group',
          detail: surface == 'dialog',
        );
        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField).last,
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(field, 'Keep these repost words.');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pump();
        await _press(tester, repostButton());
        await _settle(tester, 40);

        expect(
          find.text(_l10n.communityComposerSendFailedInline),
          findsOneWidget,
        );
        expect(find.text('Keep these repost words.'), findsOneWidget);
        expect(find.text(_l10n.commonRetry), findsOneWidget);
        expect(api.repostCalls, 1);

        await _press(tester, find.text(_l10n.commonRetry));
        await _settle(tester, 40);
        expect(api.repostCalls, 2);
        expect(repostTitle(), findsNothing);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('composer search keeps failure and empty states truthful',
          (tester) async {
        await openComposer(tester, 0);
        // After the page's own reads, so that the picker's read is the one.
        api.trendingFailures = 1;
        await _press(tester, find.text(_l10n.commonSearch).first);
        await _settle(tester, 20);

        expect(find.text(_l10n.communitySearchSheetHintTags), findsWidgets);
        expect(find.text(_l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(_l10n.commonRetry), findsOneWidget);

        await _press(tester, find.text(_l10n.commonRetry));
        await _settle(tester, 20);
        expect(
          find.text(_l10n.communitySearchEmptyStartTyping),
          findsOneWidget,
        );
        expect(find.text(_l10n.commonDidNotLoad), findsNothing);
        await tester.binding.handlePopRoute();
        await _settle(tester);

        api.searchFailures = 1;
        await _press(tester, find.text(_l10n.commonSearch).first);
        await _settle(tester, 8);
        final search = find.byType(TextField).last;
        await tester.enterText(search, 'no such tag');
        await _settle(tester, 20);
        expect(
          find.text(_l10n.communitySearchEmptyNoResults),
          findsNothing,
        );
        expect(find.text(_l10n.commonDidNotLoad), findsOneWidget);
        expect(find.text(_l10n.commonRetry), findsOneWidget);
        await _press(tester, find.text(_l10n.commonRetry));
        await _settle(tester, 20);
        expect(find.text(_l10n.commonDidNotLoad), findsNothing);
        expect(
          find.text(_l10n.communitySearchEmptyNoResults),
          findsOneWidget,
        );
        await tester.binding.handlePopRoute();
        await _settle(tester);
        await flush(tester);
      },
          skip: surface != 'mobile' && surface != 'inline',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('Post is locked while the post is being sent',
          (tester) async {
        api.holdCreate = Completer<void>();
        await openComposer(tester, 1);
        await _press(tester, postButton());
        await _settle(tester, 30);
        expect(api.creates, hasLength(1));
        expect(
            tester.widget<KubusSquareButton>(postButton()).onPressed, isNull);
        for (final label in [
          _l10n.communityComposerMediaAddPhotos,
          _l10n.communityComposerMediaAddVideo,
        ]) {
          final addAction = find.ancestor(
            of: find.text(label),
            matching: find.bySubtype<TextButton>(),
          );
          expect(tester.widget<TextButton>(addAction).onPressed, isNull,
              reason: '$label is disabled while the post is being sent');
        }
        api.holdCreate!.complete();
        await _settle(tester, 60);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a held Back is released after 90 seconds', (tester) async {
        api.holdCreate = Completer<void>();
        await openComposer(tester, 1);
        await _press(tester, postButton());
        await _settle(tester, 30);
        Future<void> leave() async {
          if (surface == 'group') {
            await tester.binding.handlePopRoute();
          } else {
            await _press(
                tester,
                surface == 'mobile'
                    ? find.byTooltip(_l10n.commonBack, skipOffstage: false)
                    : find.byTooltip(_l10n.commonClose).last);
          }
          await _settle(tester);
        }

        // The question a composer with a picture asks when it is left.
        final question = find.text(switch (surface) {
          'dialog' => _l10n.communityComposerLeaveBody,
          'group' => _l10n.creatorLeaveTitle,
          _ => _l10n.communityComposerDiscardDraft,
        });
        await leave();
        expect(question, findsNothing, reason: 'held while sending');
        await tester.pump(const Duration(seconds: 90));
        await leave();
        expect(question, findsOneWidget, reason: 'released after 90 s');
        api.holdCreate!.complete();
        await _settle(tester, 30);
        await flush(tester);
      },
          skip: surface == 'inline',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a tag entered from the keyboard is added', (tester) async {
        await openComposer(tester, 0);
        final field = find.descendant(
            of: find.byWidgetPredicate((w) =>
                w is CreatorTextBox &&
                w.label == _l10n.communityComposerTagsLabel),
            matching: find.byType(EditableText));
        await tester.ensureVisible(field);
        await tester.pump();
        await tester.enterText(field, 'tram');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await _settle(tester, 3);
        expect(find.text('#tram'), findsOneWidget);
        await flush(tester);
      },
          skip: surface != 'mobile' && surface != 'dialog',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('a post the server already holds offers the feed',
          (tester) async {
        api.alreadyCommitted = true;
        await openComposer(tester, 1);
        await _press(tester, postButton());
        await _settle(tester, 60);
        expect(find.text(_l10n.communityComposerCheckFeed), findsOneWidget);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'a group membership refusal offers Join without losing the text',
          (tester) async {
        api.groupMembershipRequired = true;
        await openComposer(tester, 0);
        final field = find
            .descendant(
              of: find.byType(CommunityComposerTextField),
              matching: find.byType(EditableText),
            )
            .first;
        await tester.enterText(field, 'Please keep this group draft.');
        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(find.text(_l10n.groupFeedJoinToPostLabel), findsOneWidget);
        expect(find.text(_l10n.commonJoin), findsOneWidget);
        expect(find.text(_l10n.commonRetry), findsNothing);
        expect(find.text('Please keep this group draft.'), findsOneWidget);
      },
          skip: surface != 'group',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('further linked subjects are counted beside the first',
          (tester) async {
        await openComposer(tester, 0);
        final hub = Provider.of<CommunityHubProvider>(
            tester.element(find.byType(CommunityComposerFormBody)),
            listen: false);
        if (surface == 'mobile') {
          // The phone's page keeps the draft it was opened with, so a prepared
          // post is asked for the way a record page does it.
          await _press(
              tester, find.byTooltip(_l10n.commonBack, skipOffstage: false));
          await _settle(tester);
        }
        hub.setDraftSubject(type: 'artwork', id: 'art-a');
        hub.setDraftSubject(type: 'artwork', id: 'art-b');
        hub.setDraftArtwork(
            const CommunityArtworkReference(id: 'art-a', title: 'Old quay'));
        if (surface == 'mobile') {
          hub.requestComposerOpen();
          await _settle(tester);
        }
        await _settle(tester, 3);
        expect(find.textContaining('+1'), findsOneWidget);
        await flush(tester);
      }, timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('the real page does not overflow at 320 px and text size 2',
          (tester) async {
        await openComposer(tester, 2, size: const Size(320, 844), textScale: 2);
        final hub = Provider.of<CommunityHubProvider>(
            tester.element(find.byType(CommunityComposerFormBody)),
            listen: false);
        hub.addTag('a-rather-long-tag-name');
        hub.addMention('somebody_with_a_long_name');
        hub.setDraftSubject(type: 'artwork', id: 'art-a');
        hub.setDraftArtwork(const CommunityArtworkReference(
            id: 'art-a', title: 'Old quay by the river'));
        hub.setDraftLocation('Old quay by the river');
        await _settle(tester, 3);
        final page = find
            .ancestor(
                of: find.byType(CommunityComposerFormBody),
                matching: find.byType(Scrollable))
            .first;
        // Painted through from the top, so an overflow anywhere is reported.
        await tester.drag(page, const Offset(0, 4000));
        await _settle(tester, 3);
        for (var i = 0; i < 7; i++) {
          await saveFrame(tester, 'composer-320-text2-$i');
          await tester.drag(page, const Offset(0, -400));
          await _settle(tester, 3);
        }
        expect(tester.takeException(), isNull);
        await flush(tester);
      },
          skip: surface != 'mobile',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets('leaving the group page with words typed asks first',
          (tester) async {
        await openComposer(tester, 0);
        await tester.enterText(
            find.descendant(
                of: find.byType(CommunityComposerTextField),
                matching: find.byType(EditableText)),
            'Half a thought');
        await _settle(tester, 3);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.text(_l10n.creatorLeaveTitle), findsOneWidget);
        await _press(tester, find.text(_l10n.creatorKeepEditing));
        await _settle(tester);
        expect(find.text('Half a thought'), findsOneWidget);
        await flush(tester);
      },
          skip: surface != 'group',
          timeout: const Timeout(Duration(seconds: 120)));

      testWidgets(
          'with multi-media off, one attachment publishes and a second is refused',
          (tester) async {
        await openComposer(tester, 3);
        expect(find.text('1 of 1 selected'), findsWidgets);

        await _press(tester, postButton());
        await _settle(tester, 60);

        expect(api.created, 1);
        expect(api.creates.single['mediaUrls'],
            ['/uploads/profiles/posts/photo-0.png']);
        await flush(tester);
      },
          skip: AppConfig.enableCommunityMultiMedia,
          timeout: const Timeout(Duration(seconds: 120)));
    });
  }
}
