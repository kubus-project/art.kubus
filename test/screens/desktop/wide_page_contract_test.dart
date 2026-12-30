import 'dart:convert';

import 'package:art_kubus/screens/auth/sign_in_screen.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/screens/desktop/community/desktop_user_profile_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/community/post_detail_screen.dart';
import 'package:art_kubus/screens/events/exhibition_list_screen.dart';
import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/screens/web3/institution/institution_detail_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/http_client_factory.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/auth_entry_shell.dart';
import 'package:art_kubus/widgets/profile/profile_gone_body.dart';
import 'package:art_kubus/widgets/profile/profile_opening.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/security/two_step_entry_page.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/widgets/profile/family_page_measure.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';
import '../../support/wide_page.dart';
import '../../support/messages_inbox_fixture.dart';
import 'package:provider/provider.dart';

class _UpdatesWithOneRow extends RecentActivityProvider {
  @override
  List<RecentActivity> activities = <RecentActivity>[
    RecentActivity(
      id: 'wide-comment',
      category: ActivityCategory.comment,
      title: 'Ana',
      description: 'A new response to your work',
      timestamp: DateTime.utc(2026, 12, 29),
      isRead: false,
    ),
  ];

  @override
  bool initialized = true;

  @override
  bool isLoading = false;

  @override
  String? error;

  @override
  Future<void> refresh({bool force = false}) async {}
}

UserProfile _signedProfile() => UserProfile(
      id: 'wide-owner',
      userId: 'wide-owner',
      walletAddress: '',
      username: 'wide-owner',
      displayName: 'Wide owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

const _person = <String, Object?>{
  'id': 'other',
  'userId': 'other',
  'username': 'ana',
  'displayName': 'Ana',
  'bio': 'Paints walls by the river.',
  'isArtist': true,
};

/// Pages that stand in the window by themselves, without the desktop shell.
/// Each of them once centred its words and left Back or its controls at the
/// edge of a very wide window.
void main() {
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    FlutterSecureStorage.setMockInitialValues(const <String, String>{});
    BackendApiService().resetCredentialStoreForTesting();
    BackendApiService().setHttpClient(MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/profiles/other')) {
        return http.Response(
            jsonEncode({'success': true, 'data': _person}), 200,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', path.contains('broken') ? 500 : 404);
    }));
  });
  tearDown(() => BackendApiService().setHttpClient(createPlatformHttpClient()));

  const person = 'the public view of a profile';
  final pages = <(String, Widget, {bool back, String stateText})>[
    (
      'sign-in',
      AuthEntryShell(title: 'Hello', form: const Text('A form'), onBack: () {}),
      back: true,
      stateText: 'A form',
    ),
    (
      'the sign-in screen',
      const SignInScreen(),
      back: true,
      stateText: 'Sign in',
    ),
    (
      'the second step',
      TwoStepEntryPage(
          title: 'Code', onBack: () {}, children: const [Text('Six digits')]),
      back: true,
      stateText: 'Six digits',
    ),
    (
      'updates',
      const HomeUpdatesScreen(),
      back: true,
      stateText: 'A new response to your work',
    ),
    (
      'a post opened outside the shell',
      const PostDetailScreen(postId: 'broken'),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      'the standalone exhibition list',
      const ExhibitionListScreen(canCreate: false),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      'a plain unavailable record',
      FamilyPageMeasure(
        child: UnavailableEntityScaffold(
          reason: UnavailableEntityReason.loadFailed,
          place: KubusPlace.map,
          onRetry: () {},
        ),
      ),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      'a profile that is gone',
      const UserProfileScreen(userId: 'gone'),
      back: true,
      stateText: 'Oops',
    ),
    (
      'a profile that did not load',
      const UserProfileScreen(userId: 'broken'),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      person,
      const UserProfileScreen(userId: 'other', publicPreview: true),
      back: true,
      stateText: 'Ana',
    ),
    (
      'the public view of a profile that is gone',
      const UserProfileScreen(userId: 'gone', publicPreview: true),
      back: true,
      stateText: 'Oops',
    ),
    (
      'an institution that is gone',
      const InstitutionDetailScreen(institutionId: 'gone'),
      back: true,
      stateText: 'Oops',
    ),
    (
      'an institution that did not load',
      const InstitutionDetailScreen(institutionId: 'broken'),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      'a work that is gone',
      const DesktopArtworkDetailScreen(artworkId: 'gone'),
      back: true,
      stateText: 'It may have been removed or made private.',
    ),
    (
      'a work that did not load',
      const DesktopArtworkDetailScreen(artworkId: 'broken'),
      back: true,
      stateText: 'This did not load.',
    ),
    (
      'a record that is gone',
      const Scaffold(body: PublicEntityNotFoundBody()),
      back: false,
      stateText: 'Oops',
    ),
    (
      'a person who is gone',
      const Scaffold(body: ProfileGoneBody()),
      back: false,
      stateText: 'Oops',
    ),
    (
      'a page that did not load',
      Scaffold(
          body: KubusStateView.reading(
              kind: KubusFailureKind.server,
              title: 'This did not load',
              onRetry: () {})),
      back: false,
      stateText: 'This did not load',
    ),
  ];

  for (final (name, page, :back, :stateText) in pages) {
    testWidgets('$name is the same page, centred, on a very wide window',
        (tester) async {
      final navigator = GlobalKey<NavigatorState>();
      final updates = name == 'updates' ? _UpdatesWithOneRow() : null;
      final previous = FlutterError.onError;
      await pumpProductSurface(tester,
          child: MediaQuery.fromView(
              view: tester.view, child: const SizedBox.expand()),
          size: const Size(1440, 1000),
          signedInProfile: name == 'updates' ? _signedProfile() : null,
          extraProviders: name == 'updates'
              ? <ChangeNotifierProvider<RecentActivityProvider>>[
                  ChangeNotifierProvider<RecentActivityProvider>.value(
                    value: updates!,
                  ),
                ]
              : const [],
          navigatorKey: navigator);
      FlutterError.onError = previous;
      navigator.currentState!
          .push(MaterialPageRoute<void>(builder: (_) => page));
      Future<Map<String, ({double left, double width})>> at(
        double width,
      ) async {
        tester.view.physicalSize = Size(width, 1000);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(find.byTooltip('Back'), back ? findsOneWidget : findsNothing);
        return columnsOf(
          tester,
          find.byWidget(page),
          pageName: name,
          stateName: 'ready',
          stateAnchor: saidOnPage(stateText),
        );
      }

      final drawn = await at(1440);
      expect(drawn, isNotEmpty);
      if (name == person) {
        expect(find.byType(ProfilePreviewBar), findsOneWidget);
        expect(find.textContaining('Ana'), findsWidgets);
      }
      for (final width in <double>[1600, 2560]) {
        expectCentred(drawn, await at(width), KubusGrid.outside(width),
            pageName: name, stateName: 'ready', reason: '$name at $width');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 30));
      updates?.dispose();
    });
  }

  testWidgets(
      'public preview bar stays within the person column at 1100 and 1366',
      (tester) async {
    addTearDown(tester.view.reset);
    final navigator = GlobalKey<NavigatorState>();
    await pumpProductSurface(
      tester,
      child: MediaQuery.fromView(
        view: tester.view,
        child: const SizedBox.expand(),
      ),
      size: const Size(1440, 1000),
      navigatorKey: navigator,
    );
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const UserProfileScreen(
        userId: 'other',
        publicPreview: true,
      ),
    ));

    for (final width in const <double>[1100, 1366]) {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      for (var index = 0; index < 6; index++) {
        await tester.pump(const Duration(milliseconds: 300));
      }

      final bar = tester.getRect(find.byType(ProfilePreviewBar));
      final person = tester.getRect(
        find.byKey(const ValueKey<String>('profile-opening-person-column')),
      );
      expect(
        bar.width,
        lessThanOrEqualTo(person.width + 0.5),
        reason: 'public preview at ${width.toInt()} px',
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('wide Messages keeps both columns inside the centred page',
      (tester) async {
    final chat = InboxChat(rows: inboxRows().take(1).toList());
    final navigator = GlobalKey<NavigatorState>();
    final prior = FlutterError.onError;
    await pumpProductSurface(
      tester,
      child: const SizedBox.expand(),
      size: const Size(1440, 1000),
      signedInProfile: _signedProfile(),
      extraProviders: <ChangeNotifierProvider<ChatProvider>>[
        ChangeNotifierProvider<ChatProvider>.value(value: chat),
      ],
      navigatorKey: navigator,
    );
    FlutterError.onError = prior;
    navigator.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const MessagesScreen(initialConversationId: 'c1'),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<({Rect title, Rect list, Rect thread})> at(double width) async {
      tester.view.physicalSize = Size(width, 1000);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      return (
        title: tester.getRect(find.byType(KubusSquareTitle)),
        list: tester.getRect(find.byType(CustomScrollView).first),
        thread: tester.getRect(find.byKey(const ValueKey('desktop-thread-c1'))),
      );
    }

    final drawn = await at(1440);
    final wide = await at(2560);
    expect(wide.title.left, closeTo(drawn.title.left + 560, .6));
    expect(wide.list.left, closeTo(drawn.list.left + 560, .6));
    expect(wide.list.width, closeTo(drawn.list.width, .6));
    expect(wide.thread.left, closeTo(drawn.thread.left + 560, .6));
    expect(wide.thread.width, closeTo(drawn.thread.width, .6));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 30));
    chat.dispose();
  });

  testWidgets('wide-page checks reject missing and repeated content',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pageKey = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          key: pageKey,
          width: 1440,
          child: const Text('A named page'),
        ),
      ),
    ));
    expect(
      () => columnsOf(
        tester,
        find.byKey(pageKey),
        pageName: 'missing-row',
        stateName: 'ready',
        stateAnchor: find.text('Required row'),
      ),
      throwsA(isA<TestFailure>()),
    );

    Future<Map<String, ({double left, double width})>> repeatedAt(
      double width,
    ) async {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(MaterialApp(
        // A page's own type size: without a Material, words are drawn at 48.
        home: Material(
          child: Center(
            child: SizedBox(
              key: pageKey,
              width: 1440,
              child: LayoutBuilder(
                builder: (context, _) => Row(
                  children: [
                    Tooltip(
                      message: 'Control',
                      child: SizedBox(
                        width: 48,
                        child: IconButton(
                          onPressed: () {},
                          icon: const Icon(Icons.arrow_back),
                        ),
                      ),
                    ),
                    SizedBox(width: width > 1440 ? 240 : 80),
                    Tooltip(
                      message: 'Control',
                      child: SizedBox(
                        width: 48,
                        child: IconButton(
                          onPressed: () {},
                          icon: const Icon(Icons.arrow_forward),
                        ),
                      ),
                    ),
                    const Text('Repeated control fixture'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
      return columnsOf(
        tester,
        find.byKey(pageKey),
        pageName: 'repeated controls',
        stateName: 'ready',
        stateAnchor: find.text('Repeated control fixture'),
      );
    }

    final repeatedNarrow = await repeatedAt(1440);
    final repeatedWide = await repeatedAt(1600);
    expect(
      () => expectCentred(
        repeatedNarrow,
        repeatedWide,
        80,
        pageName: 'repeated controls',
        stateName: 'ready',
      ),
      throwsA(isA<TestFailure>()),
    );
    expect(
      () => expectCentred(
        const <String, ({double left, double width})>{},
        const <String, ({double left, double width})>{},
        80,
        pageName: 'empty pages',
        stateName: 'ready',
      ),
      throwsA(isA<TestFailure>()),
    );
  });

  for (final (from, to) in <(double, double)>[
    (1023, 1024),
    (1024, 1023),
    (1440, 1441),
  ]) {
    testWidgets('two-step form keeps focus and selection at $from to $to',
        (tester) async {
      final controller = TextEditingController();
      final navigator = GlobalKey<NavigatorState>();
      final previous = FlutterError.onError;
      await pumpProductSurface(
        tester,
        size: Size(from, 900),
        child: const SizedBox.expand(),
        navigatorKey: navigator,
      );
      FlutterError.onError = previous;
      navigator.currentState!.push<void>(MaterialPageRoute<void>(
        builder: (_) => TwoStepEntryPage(
          title: 'Code',
          onBack: () {},
          children: <Widget>[
            TextField(
              key: const Key('two-step-code-field'),
              controller: controller,
            ),
          ],
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final field = find.byKey(const Key('two-step-code-field'));
      await tester.tap(field);
      await tester.enterText(field, '12');
      final focus = tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode;
      controller.selection = const TextSelection.collapsed(offset: 1);

      tester.view.physicalSize = Size(to, 900);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final editable =
          tester.state<EditableTextState>(find.byType(EditableText));
      expect(editable.widget.focusNode, same(focus));
      expect(focus.hasFocus, isTrue);
      expect(controller.text, '12');
      expect(controller.selection, const TextSelection.collapsed(offset: 1));
      expect(tester.testTextInput.hasAnyClients, isTrue);
      tester.testTextInput.updateEditingValue(const TextEditingValue(
        text: '132',
        selection: TextSelection.collapsed(offset: 2),
      ));
      await tester.pump();
      expect(controller.text, '132');
      expect(controller.selection, const TextSelection.collapsed(offset: 2));

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  }
}
