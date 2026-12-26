import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/community/community_composer_media.dart';
import 'package:art_kubus/community/community_post_text_limits.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/community/community_composer_character_counter.dart';
import 'package:art_kubus/widgets/community/community_composer_controls.dart';
import 'package:art_kubus/widgets/community/community_composer_media_tray.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import '../../support/fake_video_player_platform.dart';

// ignore_for_file: depend_on_referenced_packages

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

/// A valid 1x1 PNG, so a captured poster decodes in the tray.
const String _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

CommunityComposerPickedMedia _image(String name) =>
    CommunityComposerPickedMedia(
      file: XFile.fromData(_png, path: name, mimeType: 'image/png'),
      kind: CommunityComposerMediaKind.image,
      imageBytes: _png,
    );

CommunityComposerPickedMedia _video(String name) =>
    CommunityComposerPickedMedia(
      file: XFile.fromData(
        Uint8List.fromList(<int>[0, 0, 0]),
        path: name,
        mimeType: 'video/mp4',
      ),
      kind: CommunityComposerMediaKind.video,
    );

Widget _harness(CommunityComposerMediaController controller) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CommunityComposerAddActions(children: [
                CommunityComposerMediaAddAction(
                  controller: controller,
                  glyph: KubusGlyph.camera,
                  label: _l10n.communityComposerMediaAddPhotos,
                  onPressed: () {},
                ),
                CommunityComposerMediaAddAction(
                  controller: controller,
                  glyph: KubusGlyph.video,
                  label: _l10n.communityComposerMediaAddVideo,
                  onPressed: () {},
                ),
              ]),
              CommunityComposerMediaTray(controller: controller),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('R74 hides the empty count and the empty media controls',
      (tester) async {
    final controller = CommunityComposerMediaController();
    await tester.pumpWidget(_harness(controller));

    expect(find.text('0 of 10 selected'), findsNothing);
    expect(find.byTooltip(_l10n.commonRemove), findsNothing);
    expect(
        find.byTooltip(_l10n.communityComposerMediaMoveEarlier), findsNothing);
    expect(find.byTooltip(_l10n.communityComposerMediaMoveLater), findsNothing);
  });

  testWidgets('R74 remove is on the image and arrows appear for two images',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('one.png')]);
    await tester.pumpWidget(_harness(controller));

    expect(find.byTooltip(_l10n.commonRemove), findsOneWidget);
    expect(
        find.byTooltip(_l10n.communityComposerMediaMoveEarlier), findsNothing);
    expect(find.byTooltip(_l10n.communityComposerMediaMoveLater), findsNothing);
    expect(tester.widget<Image>(find.byType(Image).first).fit, BoxFit.contain);

    controller.add([_image('two.png')]);
    await tester.pumpAndSettle();
    expect(find.byTooltip(_l10n.commonRemove), findsNWidgets(2));
    expect(find.byTooltip(_l10n.communityComposerMediaMoveEarlier),
        findsNWidgets(2));
    expect(find.byTooltip(_l10n.communityComposerMediaMoveLater),
        findsNWidgets(2));
    expect(find.text('1'), findsNothing,
        reason: 'R74 keeps positions out of the picture');
    expect(find.text('2'), findsNothing,
        reason: 'R74 keeps positions out of the picture');
    for (final finder in [
      find.byTooltip(_l10n.commonRemove).first,
      find.byTooltip(_l10n.communityComposerMediaMoveEarlier).first,
      find.byTooltip(_l10n.communityComposerMediaMoveLater).first,
    ]) {
      expect(tester.getSize(finder), const Size(44, 44));
    }
  });

  testWidgets('shared attachment actions use the link and words row',
      (tester) async {
    var photos = 0;
    var videos = 0;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: CommunityComposerAddActions(children: [
          CommunityComposerAddAction(
            glyph: KubusGlyph.camera,
            label: _l10n.communityComposerMediaAddPhotos,
            onPressed: () => photos++,
          ),
          CommunityComposerAddAction(
            glyph: KubusGlyph.video,
            label: _l10n.communityComposerMediaAddVideo,
            onPressed: () => videos++,
          ),
        ]),
      ),
    ));
    await tester.tap(find.text(_l10n.communityComposerMediaAddPhotos));
    await tester.tap(find.text(_l10n.communityComposerMediaAddVideo));
    expect(photos, 1);
    expect(videos, 1);
  });

  testWidgets('one tile has a remove target but no move targets',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('one.png')]);
    await tester.pumpWidget(_harness(controller));
    expect(find.byTooltip(_l10n.commonRemove), findsOneWidget);
    expect(
        find.byTooltip(_l10n.communityComposerMediaMoveEarlier), findsNothing);
    expect(find.byTooltip(_l10n.communityComposerMediaMoveLater), findsNothing);
  });

  testWidgets('lists images and videos in order with a running count',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('one.png'), _video('clip.mp4'), _image('two.png')]);
    await tester.pumpWidget(_harness(controller));
    await tester.pumpAndSettle();

    expect(find.text('3 of 10 selected'), findsOneWidget);
    expect(find.byTooltip(_l10n.commonRemove), findsNWidgets(3));
    expect(find.text('clip.mp4'), findsOneWidget);
    final remove = find.byTooltip(_l10n.commonRemove).first;
    final moveEarlier =
        find.byTooltip(_l10n.communityComposerMediaMoveEarlier).first;
    expect(tester.getSize(remove), const Size(44, 44));
    expect(
      tester.getSize(moveEarlier),
      const Size(44, 44),
    );
  });

  testWidgets('removing an item updates the composer', (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('one.png'), _image('two.png')]);
    await tester.pumpWidget(_harness(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(_l10n.commonRemove).first);
    await tester.pumpAndSettle();

    expect(controller.length, 1);
    expect(controller.items.single.name, 'two.png');
    expect(find.text('1 of 10 selected'), findsOneWidget);
  });

  testWidgets('move-later nudges an item one place down the order',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('first.png'), _image('second.png'), _image('third.png')]);
    await tester.pumpWidget(_harness(controller));
    await tester.pumpAndSettle();

    await tester
        .tap(find.byTooltip(_l10n.communityComposerMediaMoveLater).first);
    await tester.pumpAndSettle();

    expect(
      controller.items.map((item) => item.name).toList(),
      ['second.png', 'first.png', 'third.png'],
    );
  });

  testWidgets('a full composer shows the limit and disables adding',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([for (var i = 0; i < 9; i++) _image('img$i.png')]);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Column(
            children: [
              CommunityComposerAddActions(children: [
                CommunityComposerMediaAddAction(
                  controller: controller,
                  glyph: KubusGlyph.camera,
                  label: _l10n.communityComposerMediaAddPhotos,
                  onPressed: () {},
                ),
                CommunityComposerMediaAddAction(
                  controller: controller,
                  glyph: KubusGlyph.video,
                  label: _l10n.communityComposerMediaAddVideo,
                  onPressed: () {},
                ),
              ]),
              CommunityComposerMediaTray(controller: controller),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    Iterable<VoidCallback?> add() => [
          _l10n.communityComposerMediaAddPhotos,
          _l10n.communityComposerMediaAddVideo,
        ].map((label) => tester
            .widget<TextButton>(find.ancestor(
              of: find.text(label),
              matching: find.bySubtype<TextButton>(),
            ))
            .onPressed);
    expect(add(), everyElement(isNotNull));

    controller.add([_image('img9.png')]);
    await tester.pumpAndSettle();

    expect(find.text('10 of 10 selected'), findsOneWidget);
    expect(
      find.text(_l10n.communityComposerMediaLimitReached(10)),
      findsOneWidget,
    );
    expect(add(), everyElement(isNull));
  });

  testWidgets(
      'a delayed create keeps every media control locked until it settles',
      (tester) async {
    final controller = CommunityComposerMediaController()
      ..add([_image('one.png'), _image('two.png')]);
    final create = Completer<String>();
    final publishing = controller.publish<String>(
      upload: (item, _) async => '/uploads/${item.name}',
      submit: (urls) => create.future,
    );
    await tester.pumpWidget(_harness(controller));
    await tester.pump();

    // Every upload has finished; only the create call is still running.
    expect(controller.uploadedUrls, hasLength(2));
    expect(_tileButtons(tester).every((button) => button.onPressed == null),
        isTrue);
    final addButtons = [
      _l10n.communityComposerMediaAddPhotos,
      _l10n.communityComposerMediaAddVideo,
    ].map((label) => tester
        .widget<TextButton>(find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<TextButton>(),
        ))
        .onPressed);
    expect(addButtons.length, 2);
    expect(addButtons, everyElement(isNull),
        reason: 'the actual add actions are disabled while publishing');

    create.complete('post-1');
    await publishing;
    await tester.pump();

    expect(find.text('0 of 10 selected'), findsNothing);
  });

  counterTests();
}

Iterable<IconButton> _tileButtons(WidgetTester tester) =>
    tester.widgetList<IconButton>(find.byType(IconButton));

// The counter sits under the same composer text field, so it is covered here.
void counterTests() {
  testWidgets('character counter is silent until the text nears the limit',
      (tester) async {
    final controller = TextEditingController(text: 'short post');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: CommunityComposerCharacterCounter(controller: controller),
        ),
      ),
    );
    expect(find.textContaining('characters left'), findsNothing);

    controller.text = 'a' * (kCommunityPostMaxCharacters - 50);
    await tester.pump();
    expect(find.text('50 characters left'), findsOneWidget);

    controller.text = 'a' * (kCommunityPostMaxCharacters + 1);
    await tester.pump();
    expect(
      find.text(_l10n.communityComposerCharacterLimitExceeded(
          kCommunityPostMaxCharacters)),
      findsOneWidget,
    );
  });

  group('video preview', () {
    late FakeVideoPlayerPlatform platform;
    late VideoPlayerPlatform previous;

    setUp(() {
      previous = VideoPlayerPlatform.instance;
      platform = FakeVideoPlayerPlatform();
      VideoPlayerPlatform.instance = platform;
    });

    tearDown(() => VideoPlayerPlatform.instance = previous);

    /// Gives the controller's async work real event-loop turns. Polls instead of
    /// waiting a fixed time, so a loaded machine only makes the test slower.
    Future<void> settle(WidgetTester tester, {Finder? until}) async {
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        if (until != null && until.evaluate().isNotEmpty) break;
        if (until == null && i >= 3) break;
      }
    }

    testWidgets('a picked video shows its captured poster and starts no player',
        (tester) async {
      final poster = base64Decode(_onePixelPng);
      final controller = CommunityComposerMediaController(
        posterCapture: (file) async => poster,
      )..add([_image('one.png'), _video('clip.mp4')]);
      await tester.pumpWidget(_harness(controller));
      await settle(tester);

      expect(controller.items.last.posterBytes, poster);
      expect(find.byType(VideoPlayer), findsNothing,
          reason: 'the tray no longer decodes each clip');
      expect(platform.live, isEmpty);
      // The tile keeps its accessible name even though the file name is gone.
      expect(find.bySemanticsLabel(RegExp('^Video, Media 2 of 2')),
          findsOneWidget);

      controller.remove(controller.items.last.id);
      await tester.pump();
      await settle(tester);
      expect(platform.live, isEmpty);

      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    });

    testWidgets('a picked video with no poster keeps the typed tile',
        (tester) async {
      final controller = CommunityComposerMediaController(
        posterCapture: (file) async => null,
      )..add([_video('clip.mp4')]);
      await tester.pumpWidget(_harness(controller));
      await settle(tester);

      expect(find.byType(VideoPlayer), findsNothing);
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(platform.live, isEmpty);
    });

    testWidgets('an undecodable video keeps the typed tile', (tester) async {
      platform.failInitialize = true;
      final controller = CommunityComposerMediaController()
        ..add([_video('clip.mp4')]);
      await tester.pumpWidget(_harness(controller));
      await settle(tester);

      expect(find.byType(VideoPlayer), findsNothing);
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(platform.live, isEmpty);
    });
  });
}
