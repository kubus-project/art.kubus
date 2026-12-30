import 'dart:async';

import 'package:art_kubus/widgets/detail/profile_relationship_actions.dart';
import 'package:art_kubus/widgets/inline_loading.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/providers/profile_package_controller.dart';
import 'package:art_kubus/providers/chat_provider.dart';
import 'package:art_kubus/models/conversation.dart';
import 'package:art_kubus/models/message.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:art_kubus/screens/community/messages_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/cache_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';

import '../../support/profile_screen_harness.dart';

Widget _harness(
  Widget child, {
  double width = 400,
  List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
}) {
  return MaterialApp(
    navigatorObservers: navigatorObservers,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

ProfileRelationshipActions _actions({
  bool isFollowing = false,
  bool isFollowLoading = false,
  VoidCallback? onFollow,
  VoidCallback? onMessage,
}) {
  return ProfileRelationshipActions(
    isFollowing: isFollowing,
    isFollowLoading: isFollowLoading,
    onFollow: onFollow ?? () {},
    onMessage: onMessage ?? () {},
    followLabel: 'Follow',
    followingLabel: 'Following',
    messageLabel: 'Message',
  );
}

void main() {
  testWidgets('renders Follow and Message with canonical KubusButtons',
      (tester) async {
    await tester.pumpWidget(_harness(_actions()));

    expect(find.text('Follow'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.byType(KubusButton), findsNWidgets(2));
    // No ad-hoc Material relationship buttons.
    expect(find.byType(ElevatedButton),
        findsNWidgets(2)); // internal to KubusButton
  });

  testWidgets('both actions meet the 44x44 minimum target', (tester) async {
    await tester.pumpWidget(_harness(_actions()));

    final followSize =
        tester.getSize(find.widgetWithText(KubusButton, 'Follow'));
    final messageSize =
        tester.getSize(find.widgetWithText(KubusButton, 'Message'));

    expect(followSize.height, greaterThanOrEqualTo(44));
    expect(followSize.width, greaterThanOrEqualTo(44));
    expect(messageSize.height, greaterThanOrEqualTo(44));
    expect(messageSize.width, greaterThanOrEqualTo(44));
  });

  testWidgets('Follow precedes Message in reading order at wide widths',
      (tester) async {
    await tester.pumpWidget(_harness(_actions(), width: 420));

    final followCenter =
        tester.getCenter(find.widgetWithText(KubusButton, 'Follow'));
    final messageCenter =
        tester.getCenter(find.widgetWithText(KubusButton, 'Message'));
    expect(followCenter.dx, lessThan(messageCenter.dx));
  });

  testWidgets('following state swaps to the Following label', (tester) async {
    await tester.pumpWidget(_harness(_actions(isFollowing: true)));
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('loading shows a spinner, blocks taps, and keeps 44px height',
      (tester) async {
    var follows = 0;
    await tester.pumpWidget(
      _harness(_actions(isFollowLoading: true, onFollow: () => follows++)),
    );

    expect(find.byType(InlineLoading), findsOneWidget);
    await tester.tap(find.byType(KubusButton).first, warnIfMissed: false);
    expect(follows, 0);

    final followSize = tester.getSize(find.byType(KubusButton).first);
    expect(followSize.height, greaterThanOrEqualTo(44));
  });

  testWidgets('taps invoke the follow and message callbacks', (tester) async {
    var follows = 0;
    var messages = 0;
    await tester.pumpWidget(
      _harness(_actions(
        onFollow: () => follows++,
        onMessage: () => messages++,
      )),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Follow'));
    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    expect(follows, 1);
    expect(messages, 1);
  });

  testWidgets(
      'Message requests one conversation through the profile controller',
      (tester) async {
    final chat = _CountingChatProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () => unawaited(
                ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await tester.pump();

    expect(chat.createCalls, 1);
    expect(chat.lastMembers, ['target-account']);
    expect(chat.lastOpenConversationOnCreate, isFalse);
    chat.dispose();
  });

  testWidgets('a rapid double tap starts only one conversation request',
      (tester) async {
    final chat = _DeferredChatProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () => unawaited(
                ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final message = find.widgetWithText(KubusButton, 'Message');
    await tester.tap(message);
    await tester.pump();
    await tester.tap(message);
    await tester.pump();

    expect(chat.createCalls, 1);
    chat.response.complete(const ConversationCreateOutcome(
      recipientUnavailable: true,
    ));
    await pumpProfileFrames(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('a delayed message request does not open over another page',
      (tester) async {
    final chat = _DeferredChatProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: _harness(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _actions(
                  onMessage: () => unawaited(
                    ProfilePackageController.openConversation(
                      context: context,
                      targetId: 'target-account',
                      displayName: 'Target profile',
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('open_other_page'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Center(child: Text('Other page')),
                      ),
                    ),
                  ),
                  child: const Text('Open other page'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('open_other_page')));
    await pumpProfileFrames(tester);

    chat.response.complete(
      ConversationCreateOutcome(
        conversation: Conversation(
          id: 'conv-old-profile',
          title: 'Target profile',
          memberWallets: const <String>['wallet-me'],
        ),
      ),
    );
    await pumpProfileFrames(tester);

    expect(find.text('Other page'), findsOneWidget);
    expect(find.byType(ConversationScreen), findsNothing);
    expect(chat.openOnCreateValues, <bool>[false]);
    expect(chat.openConversationCalls, 0,
        reason: 'a covered request must not mark the conversation open');
    expect(chat.markReadCalls, 0,
        reason: 'no visible conversation means no automatic read');
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('same-account chat generation change reports a failed outcome',
      (tester) async {
    final chat = _DeferredChatProvider();
    ConversationCreateOutcome? returned;
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () async {
                returned = await ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await tester.pump();
    chat.resetSessionForTesting('walletChanged');
    chat.response.complete(
      const ConversationCreateOutcome(recipientUnavailable: false),
    );
    await pumpProfileFrames(tester);

    expect(returned, isNotNull,
        reason: 'same-account wallet binding changes keep a real outcome');
    expect(returned!.conversation, isNull,
        reason: 'the old session cannot open its conversation');
    expect(find.byType(ConversationScreen), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets(
      'chat generation change after opening keeps the successful outcome',
      (tester) async {
    final chat = _DeferredChatProvider()
      ..response.complete(
        ConversationCreateOutcome(
          conversation: Conversation(
            id: 'conv-generation-after-open',
            title: 'Target profile',
            memberWallets: const <String>['wallet-me'],
          ),
        ),
      );
    late Future<ConversationCreateOutcome?> openRequest;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () {
                openRequest = ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await pumpProfileFrames(tester);
    expect(find.byType(ConversationScreen), findsOneWidget);

    chat.resetSessionForTesting('walletChanged');
    await tester.pump();
    final screen = find.byType(ConversationScreen);
    final screenContext = tester.element(screen);
    final backTooltip =
        MaterialLocalizations.of(screenContext).backButtonTooltip;
    await tester.tap(find.descendant(
      of: screen,
      matching: find.byTooltip(backTooltip),
    ));
    // The page leaves in a 300 ms transition and one frame after it.
    await pumpProfileFrames(tester, count: 8);

    final outcome = await openRequest;
    expect(outcome?.conversation?.id, 'conv-generation-after-open');
    expect(find.byType(ConversationScreen), findsNothing);
    expect(chat.openConversationCalls, greaterThan(0));
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('Back during conversation load does not reopen or mark read',
      (tester) async {
    final chat = _DeferredChatProvider()
      ..response.complete(
        ConversationCreateOutcome(
          conversation: Conversation(
            id: 'conv-back-during-load',
            title: 'Target profile',
            memberWallets: const <String>['wallet-me'],
          ),
        ),
      );
    final messages = Completer<List<ChatMessage>>();
    chat.messagesResponse = messages;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () => unawaited(
                ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    // The loading state keeps moving until the held-back messages arrive, so
    // wait for the page transition instead of for stillness.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final screen = find.byType(ConversationScreen);
    expect(screen, findsOneWidget);
    expect(chat.loadMessagesCalls, 1);
    final screenContext = tester.element(screen);
    final backTooltip =
        MaterialLocalizations.of(screenContext).backButtonTooltip;
    await tester.tap(find.descendant(
      of: screen,
      matching: find.byTooltip(backTooltip),
    ));
    // The page leaves in a 300 ms transition and one frame after it.
    await pumpProfileFrames(tester, count: 8);

    messages.complete(const <ChatMessage>[]);
    await tester.pump();
    await pumpProfileFrames(tester);
    expect(find.byType(ConversationScreen), findsNothing);
    expect(chat.openConversationCalls, 0,
        reason: 'a delayed load must not reopen a route that already left');
    expect(chat.markReadCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('a delayed message request does not open after its page unmounts',
      (tester) async {
    final chat = _DeferredChatProvider();
    await tester.pumpWidget(
      ChangeNotifierProvider<ChatProvider>.value(
        value: chat,
        child: _harness(
          Builder(
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _actions(
                  onMessage: () => unawaited(
                    ProfilePackageController.openConversation(
                      context: context,
                      targetId: 'target-account',
                      displayName: 'Target profile',
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('replace_profile_page'),
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(
                        body: Center(child: Text('Replacement page')),
                      ),
                    ),
                  ),
                  child: const Text('Replace profile page'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('replace_profile_page')));
    await pumpProfileFrames(tester);

    chat.response.complete(
      ConversationCreateOutcome(
        conversation: Conversation(
          id: 'conv-unmounted-profile',
          title: 'Target profile',
          memberWallets: const <String>['wallet-me'],
        ),
      ),
    );
    await pumpProfileFrames(tester);

    expect(find.text('Replacement page'), findsOneWidget);
    expect(find.byType(ConversationScreen), findsNothing);
    expect(chat.openOnCreateValues, <bool>[false]);
    expect(chat.openConversationCalls, 0);
    expect(chat.markReadCalls, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets(
      'switching profile targets on one route starts an independent request',
      (tester) async {
    final chat = _DeferredChatProvider();
    var targetId = 'target-account-x';
    late StateSetter updateTarget;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          StatefulBuilder(
            builder: (context, setState) {
              updateTarget = setState;
              return _actions(
                onMessage: () => unawaited(
                  ProfilePackageController.openConversation(
                    context: context,
                    targetId: targetId,
                    displayName: targetId,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    final message = find.widgetWithText(KubusButton, 'Message');
    await tester.tap(message);
    await tester.pump();
    expect(chat.createCalls, 1);

    updateTarget(() => targetId = 'target-account-y');
    await tester.pump();
    await tester.tap(message);
    await tester.pump();

    expect(chat.createCalls, 2,
        reason:
            'the first target must not block a different target on the same route');
    expect(chat.lastMembersByCall, <List<String>>[
      <String>['target-account-x'],
      <String>['target-account-y'],
    ]);
    expect(chat.openOnCreateValues, <bool>[false, false]);

    chat.response.complete(
      ConversationCreateOutcome(
        conversation: Conversation(
          id: 'conv-profile-x',
          title: 'target-account-x',
          memberWallets: const <String>['wallet-me'],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ConversationScreen), findsNothing,
        reason:
            'the old profile target cannot navigate after the same page switches');
    chat.additionalResponses.single.complete(
      ConversationCreateOutcome(
        conversation: Conversation(
          id: 'conv-profile-y',
          title: 'target-account-y',
          memberWallets: const <String>['wallet-me'],
        ),
      ),
    );
    await pumpProfileFrames(tester);
    expect(chat.openOnCreateValues, <bool>[false, false]);
    expect(find.byType(ConversationScreen), findsOneWidget,
        reason: 'the current profile target can still open its conversation');
    expect(
      tester
          .widget<ConversationScreen>(find.byType(ConversationScreen))
          .conversation
          .id,
      'conv-profile-y',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets(
      'conversation preload falls back to the profile target, not my wallet',
      (tester) async {
    final observer = _CapturingNavigatorObserver();
    final chat = _DeferredChatProvider()
      ..response.complete(
        ConversationCreateOutcome(
          conversation: Conversation(
            id: 'conv-own-wallet-only',
            title: 'Target profile',
            memberWallets: const <String>['wallet-me'],
          ),
        ),
      );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          Builder(
            builder: (context) => _actions(
              onMessage: () => unawaited(
                ProfilePackageController.openConversation(
                  context: context,
                  targetId: 'target-account',
                  displayName: 'Target profile',
                ),
              ),
            ),
          ),
          navigatorObservers: <NavigatorObserver>[observer],
        ),
      ),
    );

    final initialPushCount = observer.pushCount;
    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(observer.pushCount, greaterThan(initialPushCount),
        reason: 'the message action reaches the conversation route');
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(chat.openConversationCalls, greaterThan(0),
        reason: 'the visible conversation screen opens the chat');
    expect(chat.markReadCalls, 1,
        reason: 'the provider owns one read after the conversation is visible');
    final conversationScreen = tester.widget<ConversationScreen>(
      find.byType(ConversationScreen),
    );
    expect(conversationScreen.preloadedMembers, <String>['target-account']);
    expect(conversationScreen.preloadedMembers, isNot(contains('wallet-me')));
    final screen = find.byType(ConversationScreen);
    final screenContext = tester.element(screen);
    final screenNavigator = Navigator.of(screenContext);
    final conversationRoute = ModalRoute.of(screenContext)!;
    var routeCompleted = false;
    unawaited(conversationRoute.completed.then((_) {
      routeCompleted = true;
    }));
    expect(observer.navigator, same(screenNavigator),
        reason: 'the observer and visible conversation share the same stack');
    final backTooltip =
        MaterialLocalizations.of(screenContext).backButtonTooltip;
    final backButton = find.descendant(
      of: screen,
      matching: find.byTooltip(backTooltip),
    );
    expect(backButton, findsOneWidget);
    final popCount = observer.popCount;
    await tester.tap(backButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(observer.popCount, greaterThan(popCount));
    for (var frame = 0; frame < 12 && !routeCompleted; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(routeCompleted, isTrue,
        reason: 'the MaterialPageRoute reverse transition has completed');
    expect(screenNavigator.canPop(), isFalse,
        reason:
            'the conversation route was removed from its hosting navigator');
    expect(find.byType(ConversationScreen), findsNothing);
    expect(find.byType(ProfileRelationshipActions), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('beside the menu of a wide window Message opens in the app',
      (tester) async {
    final chat = _DeferredChatProvider()
      ..response.complete(
        ConversationCreateOutcome(
          conversation: Conversation(id: 'conv-1', title: 'Target profile'),
        ),
      );
    final pushed = <Widget>[];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
          ChangeNotifierProvider(create: (_) => CacheProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ],
        child: _harness(
          DesktopShellScope(
            pushScreen: pushed.add,
            popScreen: () {},
            navigateToRoute: (_) {},
            openNotifications: () {},
            openFunctionsPanel: (_, {content}) {},
            setFunctionsPanelContent: (_) {},
            closeFunctionsPanel: () {},
            canPop: false,
            child: Builder(
              builder: (context) => _actions(
                onMessage: () => unawaited(
                  ProfilePackageController.openConversation(
                    context: context,
                    targetId: 'target-account',
                    displayName: 'Target profile',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.widgetWithText(KubusButton, 'Message'));
    await pumpProfileFrames(tester);
    expect(find.byType(ConversationScreen), findsNothing);
    expect(pushed.single, isA<MessagesScreen>());
    expect((pushed.single as MessagesScreen).initialConversationId, 'conv-1');
    await tester.pumpWidget(const SizedBox.shrink());
    chat.dispose();
  });

  testWidgets('stacks vertically on very narrow widths without overflow',
      (tester) async {
    await tester.pumpWidget(_harness(_actions(), width: 200));
    await pumpProfileFrames(tester);

    // Both still present and tappable, stacked (Message below Follow).
    final followCenter =
        tester.getCenter(find.widgetWithText(KubusButton, 'Follow'));
    final messageCenter =
        tester.getCenter(find.widgetWithText(KubusButton, 'Message'));
    expect(messageCenter.dy, greaterThan(followCenter.dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Follow and Message are discoverable through semantics',
      (tester) async {
    await tester.pumpWidget(_harness(_actions()));
    expect(find.bySemanticsLabel('Follow'), findsOneWidget);
    expect(find.bySemanticsLabel('Message'), findsOneWidget);
  });
}

class _CountingChatProvider extends ChatProvider {
  int createCalls = 0;
  List<String> lastMembers = const <String>[];
  bool? lastOpenConversationOnCreate;

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async {
    createCalls += 1;
    lastMembers = List<String>.from(members);
    lastOpenConversationOnCreate = openConversationOnCreate;
    return const ConversationCreateOutcome(recipientUnavailable: true);
  }
}

class _DeferredChatProvider extends ChatProvider {
  final Completer<ConversationCreateOutcome> response =
      Completer<ConversationCreateOutcome>();
  final List<Completer<ConversationCreateOutcome>> additionalResponses =
      <Completer<ConversationCreateOutcome>>[];
  int createCalls = 0;
  final List<bool> openOnCreateValues = <bool>[];
  final List<List<String>> lastMembersByCall = <List<String>>[];
  Completer<List<ChatMessage>>? messagesResponse;
  int loadMessagesCalls = 0;
  int openConversationCalls = 0;
  int markReadCalls = 0;

  @override
  Future<ConversationCreateOutcome> createConversationOutcome(
    String title,
    bool isGroup,
    List<String> members, {
    bool openConversationOnCreate = true,
  }) async {
    createCalls += 1;
    openOnCreateValues.add(openConversationOnCreate);
    lastMembersByCall.add(List<String>.from(members));
    final pending =
        createCalls == 1 ? response : Completer<ConversationCreateOutcome>();
    if (createCalls > 1) additionalResponses.add(pending);
    final outcome = await pending.future;
    if (openConversationOnCreate && outcome.conversation != null) {
      await openConversation(outcome.conversation!.id);
    }
    return outcome;
  }

  @override
  Map<String, dynamic> getPreloadedProfileMapsForConversation(
    String conversationId,
  ) =>
      <String, dynamic>{
        'members': <String>[],
        'avatars': <String, String?>{},
        'names': <String, String?>{},
      };

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    loadMessagesCalls += 1;
    final response = messagesResponse;
    if (response == null) return const <ChatMessage>[];
    return response.future;
  }

  @override
  Future<void> openConversation(String conversationId) async {
    openConversationCalls += 1;
    await markRead(conversationId);
  }

  @override
  Future<void> markRead(String conversationId, {int? sessionGeneration}) async {
    markReadCalls += 1;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchMembers(String conversationId,
          {bool force = false}) async =>
      <Map<String, dynamic>>[];
}

class _CapturingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;
  int popCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount += 1;
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    popCount += 1;
    super.didPop(route, previousRoute);
  }
}
