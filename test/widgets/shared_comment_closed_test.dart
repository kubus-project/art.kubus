import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork_comment.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_inputs_while_busy.dart';
import 'package:art_kubus/widgets/detail/artwork_engagement_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../support/account_session_fixture.dart';
import '../support/artwork_page_fixture.dart';

class _HeldEdit extends SampleProvider {
  final edit = Completer<void>();
  int editCalls = 0;
  String lastContent = '';

  @override
  Future<void> editArtworkComment({
    required String artworkId,
    required String commentId,
    required String content,
  }) {
    editCalls += 1;
    lastContent = content;
    if (editCalls == 1) return edit.future;
    if (!edit.isCompleted) {
      return Future<void>.error(
        const ArtworkCommentEditAlreadyInFlightException(),
      );
    }
    return Future<void>.value();
  }
}

UserProfile _profile(String accountId) => UserProfile(
      id: accountId,
      userId: accountId,
      walletAddress: '',
      username: accountId,
      displayName: accountId,
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> press(WidgetTester tester, String id) async {
    final target = find.byKey(Key('work-$id'));
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
    await tester.pump();
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> closeThenFail(WidgetTester tester, _HeldEdit provider) async {
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);
    await tester.enterText(
        find.descendant(
            of: find.byType(Dialog), matching: find.byType(TextField)),
        'Changed');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    // Back while the request is still out.
    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.byType(Dialog), findsNothing);
    provider.edit.completeError(Exception('refused'));
    await frames(tester);
    expect(find.text(l10n.commentEditFailedToast), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  }

  Future<void> checkEmptyCommentCannotSave(
    WidgetTester tester,
    _HeldEdit provider,
  ) async {
    final field = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    expect(field, findsOneWidget, reason: 'N23');
    // The page behind has a button of the same words.
    final instruction = find.descendant(
      of: find.byType(Dialog),
      matching: find.text(l10n.workWriteComment),
    );

    await tester.enterText(field, '');
    await tester.pump();
    expect(instruction, findsOneWidget, reason: 'N23');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, l10n.commonSave),
          )
          .onPressed,
      isNull,
      reason: 'N23 an empty comment cannot be saved',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byType(Dialog), findsOneWidget, reason: 'N23 Enter');
    expect(provider.editCalls, 0, reason: 'N23 Enter sends nothing');

    await tester.enterText(field, '   ');
    await tester.pump();
    expect(instruction, findsOneWidget, reason: 'N23');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, l10n.commonSave),
          )
          .onPressed,
      isNull,
      reason: 'N23 whitespace is empty',
    );
    expect(provider.editCalls, 0, reason: 'N23 whitespace sends nothing');

    await tester.enterText(field, 'Corrected words');
    await tester.pump();
    expect(instruction, findsNothing, reason: 'N23');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, l10n.commonSave),
          )
          .onPressed,
      isNotNull,
      reason: 'N23 typing again enables Save',
    );
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();
    expect(provider.editCalls, 1, reason: 'N23 corrected text saves once');
    expect(provider.lastContent, 'Corrected words', reason: 'N23');
    provider.edit.complete();
    await frames(tester);
    expect(find.byType(Dialog), findsNothing, reason: 'N23 successful save');
  }

  for (final locale in ['en', 'sl']) {
    testWidgets(
        'N437: comment edit field keeps its name when empty or typed ($locale)',
        (tester) async {
      final provider = _HeldEdit();
      await showWork(tester, const Size(390, 844),
          edited: true, sample: provider, sl: locale == 'sl');
      await press(tester, 'comments');
      await press(tester, 'more-first');
      final words = lookupAppLocalizations(Locale(locale));
      await tester.tap(find.text(words.commonEdit).last);
      await frames(tester);

      final field = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      void expectNamed() {
        expect(
          tester.getSemantics(field).getSemanticsData().label,
          words.commentEditTitle,
          reason: 'N437: the field keeps its own name with any value',
        );
      }

      expectNamed();
      await tester.enterText(field, '');
      await tester.pump();
      expectNamed();
      await tester.enterText(field, 'Typed words');
      await tester.pump();
      expectNamed();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('on the artwork page', (tester) async {
    final provider = _HeldEdit();
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    await press(tester, 'comments');
    await press(tester, 'more-first');
    await closeThenFail(tester, provider);
  });

  testWidgets('in the comments card', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = _HeldEdit();
    // The artwork page's fixture seeds the provider and the session.
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    final artwork = provider.getArtworkById(artworkKey)!;
    final viewer = provider.viewer;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: viewer),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArtworkCommentsExpandableCard(
                artwork: artwork, isSignedIn: true),
          ),
        ),
      ),
    ));
    final ground = find.byKey(const ValueKey<String>('map-comments-ground'));
    expect(ground, findsOneWidget);
    expect(
      tester.widget<ColoredBox>(ground).color,
      KubusFamilyColors.light.ground,
    );
    // The heading carries the count the artwork reports.
    final title = artwork.reportedCommentsCount == null
        ? l10n.commonComments
        : '${l10n.commonComments} (${artwork.commentsCount})';
    final heading = tester.widget<Text>(find.text(title));
    expect(
      heading.style?.fontSize,
      KubusFamilyType.of(tester.element(find.text(title))).subheading.fontSize,
    );
    await frames(tester);
    await tester.tap(find.byTooltip(l10n.commonMore).first);
    await frames(tester);
    await closeThenFail(tester, provider);
  });

  testWidgets('N23 empty comment stays disabled on the artwork page',
      (tester) async {
    final provider = _HeldEdit();
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    await press(tester, 'comments');
    await press(tester, 'more-first');
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);
    await checkEmptyCommentCannotSave(tester, provider);
  });

  testWidgets('N23 empty comment stays disabled in the comments card',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final provider = _HeldEdit();
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    final artwork = provider.getArtworkById(artworkKey)!;
    final viewer = provider.viewer;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: viewer),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArtworkCommentsExpandableCard(
              artwork: artwork,
              isSignedIn: true,
            ),
          ),
        ),
      ),
    ));
    await frames(tester);
    await tester.tap(find.byTooltip(l10n.commonMore).first);
    await frames(tester);
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);
    await checkEmptyCommentCannotSave(tester, provider);
  });

  testWidgets(
      'N397 comment edit stays locked while saving and keeps a refused draft open',
      (tester) async {
    final provider = _HeldEdit();
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    await press(tester, 'comments');
    await press(tester, 'more-first');
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);

    var field = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'First words');
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();

    final busyInput = tester.widget<KubusInputsWhileBusy>(
      find.byType(KubusInputsWhileBusy),
    );
    expect(busyInput.busy, isTrue);
    await tester.enterText(field, 'Unsent words');
    expect(tester.widget<TextField>(field).controller!.text, 'First words');

    await tester.binding.handlePopRoute();
    await frames(tester);
    expect(find.byType(Dialog), findsNothing);
    await press(tester, 'more-first');
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);
    field = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'Second words');
    await tester.tap(find.text(l10n.commonSave));
    await frames(tester);

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text(l10n.commentEditStillSaving), findsOneWidget);
    expect(find.text(l10n.commentUpdatedToast), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, 'Second words');
    expect(provider.editCalls, 2);

    provider.edit.completeError(Exception('refused'));
    await frames(tester);
    await tester.enterText(field, 'Second corrected');
    expect(
        tester.widget<TextField>(field).controller!.text, 'Second corrected');
    await tester.tap(find.text(l10n.commonSave));
    await frames(tester);

    expect(provider.lastContent, 'Second corrected');
    expect(find.byType(Dialog), findsNothing);
    expect(find.text(l10n.commentUpdatedToast), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a long name in the comments card keeps its line',
      (tester) async {
    final provider = _HeldEdit();
    await showWork(tester, const Size(390, 844),
        edited: true, sample: provider);
    final artwork = provider.getArtworkById(artworkKey)!;
    final viewer = provider.viewer;
    const name = 'Neža Brezovar Kranjc iz Šentjerneja na Dolenjskem';
    provider.discussion = [
      ArtworkComment(
        id: 'first',
        artworkId: artworkKey,
        userId: 'fixture-owner',
        userName: name,
        content: 'Šele z druge strani trga sem videla ves gozd.',
        createdAt: DateTime.now().subtract(const Duration(days: 800)),
        isEdited: true,
        originalContent: 'Prej',
      ),
    ];
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: viewer),
      ],
      child: MaterialApp(
        locale: const Locale('sl'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArtworkCommentsExpandableCard(
                artwork: artwork, isSignedIn: true),
          ),
        ),
      ),
    ));
    await frames(tester);
    expect(tester.takeException(), isNull);
    final sl = lookupAppLocalizations(const Locale('sl'));
    final row = tester.getRect(find.text(name));
    expect(row.width, greaterThan(150));
    // The time stands under the name, whole.
    final time = find.textContaining(sl.commonTimeAgoYears(2));
    expect(time, findsOneWidget);
    expect(tester.getRect(time).top, greaterThanOrEqualTo(row.bottom));
    expect(tester.getRect(time).left, closeTo(row.left, .5));
  });

  testWidgets('a held successful edit shows no notice after an account switch',
      (tester) async {
    final provider = _HeldEdit();
    await showWork(
      tester,
      const Size(390, 844),
      edited: true,
      sample: provider,
      initialProfile: _profile('fixture-owner'),
    );
    final artwork = provider.getArtworkById(artworkKey)!;
    final viewer = provider.viewer;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<ArtworkProvider>.value(value: provider),
        ChangeNotifierProvider<ProfileProvider>.value(value: viewer),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ArtworkCommentsExpandableCard(
              artwork: artwork,
              isSignedIn: true,
            ),
          ),
        ),
      ),
    ));
    await frames(tester);
    await tester.tap(find.byTooltip(l10n.commonMore).first);
    await frames(tester);
    await tester.tap(find.text(l10n.commonEdit).last);
    await frames(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      ),
      'Changed',
    );
    await tester.tap(find.text(l10n.commonSave));
    await tester.pump();

    AccountSessionFixture.start(accountId: 'next-account');
    viewer.setCurrentUser(_profile('next-account'));
    await frames(tester);
    if (find.byType(Dialog).evaluate().isNotEmpty) {
      await tester.binding.handlePopRoute();
      await frames(tester);
    }
    expect(find.byType(Dialog), findsNothing);

    provider.edit.complete();
    await frames(tester);
    expect(find.text(l10n.commentUpdatedToast), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
  });
}
