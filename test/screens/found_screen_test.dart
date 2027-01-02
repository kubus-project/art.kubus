import 'dart:async';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/desktop/art/desktop_artwork_detail_screen.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/desktop_rail_harness.dart';
import '../support/found_fixtures.dart';
import '../support/qa_font_loader.dart';

const goodEye = ('good_eye', 'Good eye', 5, 'common');

void main() {
  installEmptySecureStorage();

  Finder inFound(Finder finder) =>
      find.descendant(of: find.byKey(foundPage), matching: finder);

  const wide = Size(1440, 900);

  testWidgets('a new find opens Found once with the work and its date',
      (tester) async {
    final scene = await pumpVisit(tester);
    await pressVisit(tester);
    await settleFound(tester);

    expect(find.byKey(foundPage), findsOneWidget);
    expect(inFound(find.text('The blue door')), findsOneWidget);
    expect(inFound(find.text('Ana Sample')), findsOneWidget);
    final date = DateFormat('d MMMM', 'en').format(DateTime.now());
    expect(inFound(find.text('Visit recorded, $date')), findsOneWidget);
    expect(inFound(find.text('4')), findsOneWidget);
    expect(inFound(find.text('works found')), findsOneWidget);
    expect(inFound(find.text('Back to the work')), findsOneWidget);
    expect(inFound(find.text('Back to the map')), findsOneWidget);
    expect(inFound(find.text('New badge')), findsNothing);
    expect(scene.errors, isEmpty);
  });

  testWidgets('opened elsewhere than the map, there is no way to the map',
      (tester) async {
    await pumpVisit(tester, openedFromMap: false);
    await pressVisit(tester);
    await settleFound(tester);
    expect(find.byKey(foundPage), findsOneWidget);
    expect(find.text('Back to the map'), findsNothing);
  });

  for (final locale in ['en', 'sl']) {
    testWidgets('$locale: a very wide window shows the 1440 page, centred',
        (tester) async {
      await tester.runAsync(QaFontLoader.ensureLoaded);
      await pumpVisit(tester,
          size: wide, shellIndex: 0, locale: Locale(locale));
      try {
        await pressVisit(tester);
        await settleFound(tester);
        Future<List<Rect>> at(double width) async {
          tester.view.physicalSize = Size(width, 900);
          await settleFound(tester);
          return [
            tester.getRect(inFound(find.byKey(const Key('found-cube')))),
            tester.getRect(inFound(find.byType(KubusSquareTitle))),
          ];
        }

        final drawn = await at(1440);
        for (final width in <double>[1520, 1920, 2560]) {
          final shown = await at(width);
          for (final (i, rect) in drawn.indexed) {
            final moved = rect.translate((width - 1440) / 2, 0);
            expect(shown[i].left, closeTo(moved.left, .6), reason: '$width $i');
            expect(shown[i].top, closeTo(moved.top, .6), reason: '$width $i');
            expect(shown[i].width, closeTo(moved.width, .6),
                reason: '$width $i');
          }
        }
      } finally {
        await closeShell(tester);
      }
    });
  }

  testWidgets('a work found before opens nothing', (tester) async {
    final scene =
        await pumpVisit(tester, answer: foundAnswer(discovery: false));
    await pressVisit(tester);
    await settleFound(tester);
    expect(scene.api.confirms, 1);
    expect(find.byKey(foundPage), findsNothing);
  });

  testWidgets('a failed confirm opens nothing', (tester) async {
    final scene = await pumpVisit(tester);
    scene.api.fail = true;
    await pressVisit(tester);
    await settleFound(tester);
    expect(scene.api.confirms, 1);
    expect(find.byKey(foundPage), findsNothing);
  });

  testWidgets('a replayed answer of an earlier find opens nothing',
      (tester) async {
    final scene = await pumpVisit(tester);
    await tester
        .runAsync(() => scene.attendance.confirmAttendance(foundMarker));
    scene.attendance.stateFor(foundMarker).challenge = null;
    scene.api.alreadyAttended = true;
    await tester.pump();
    await pressVisit(tester);
    await settleFound(tester);
    expect(scene.api.confirms, 1);
    expect(find.byKey(foundPage), findsNothing);
  });

  testWidgets('two presses on confirm open one page', (tester) async {
    final scene = await pumpVisit(tester);
    scene.api.barrier = Completer<void>();
    await pressVisit(tester);
    await tester.pump();
    await tester.tap(visitButton, warnIfMissed: false);
    await tester.pump();
    scene.api.barrier!.complete();
    await settleFound(tester);
    expect(scene.api.confirms, 1);
    expect(find.byKey(foundPage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a late new find stays recorded after leaving the artwork route',
      (tester) async {
    final scene = await pumpVisit(tester);
    scene.api.barrier = Completer<void>();
    await pressVisit(tester);
    await tester.pump();

    final navigator = Navigator.of(tester.element(visitButton));
    unawaited(navigator.push<void>(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Center(child: Text('Elsewhere'))),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    scene.api.barrier!.complete();
    await settleFound(tester);

    expect(find.text('Elsewhere'), findsOneWidget);
    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
    expect(
      scene.attendance.stateFor(foundMarker).lastConfirm?.discoveryPathUpdated,
      isTrue,
    );

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Visit already recorded'), findsOneWidget);
    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
  });

  testWidgets('a late new find stays below a same-page dialog', (tester) async {
    final scene = await pumpVisit(tester);
    scene.api.barrier = Completer<void>();
    await pressVisit(tester);
    await tester.pump();

    unawaited(showDialog<void>(
      context: tester.element(visitButton),
      builder: (context) => AlertDialog(
        title: const Text('Visit confirmation pending'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close dialog'),
          ),
        ],
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    scene.api.barrier!.complete();
    await settleFound(tester);

    expect(find.text('Visit confirmation pending'), findsOneWidget);
    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
    expect(
      scene.attendance.stateFor(foundMarker).challenge?.alreadyAttended,
      isTrue,
    );
  });

  testWidgets('a late new find does not open above another desktop shell entry',
      (tester) async {
    final scene = await pumpVisit(tester, size: wide, shellIndex: 0);
    scene.api.barrier = Completer<void>();
    await pressVisit(tester);
    await tester.pump();

    railScope(tester).pushSubScreen(
      title: 'Elsewhere',
      child: const Scaffold(body: Center(child: Text('Another page'))),
    );
    await tester.pump();
    scene.api.barrier!.complete();
    await settleFound(tester);

    expect(find.text('Another page'), findsOneWidget);
    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
    expect(
      scene.attendance.stateFor(foundMarker).lastConfirm?.discoveryPathUpdated,
      isTrue,
    );
    await closeShell(tester);
  });

  testWidgets('desktop Back during a pending find does not open Found',
      (tester) async {
    final scene = await pumpVisit(tester, size: wide, shellIndex: 0);
    scene.api.barrier = Completer<void>();
    await pressVisit(tester);
    await tester.pump();

    // Resolve before the next frame, while the entry is still mounted.
    tester.widget<KubusBackSquare>(find.byType(KubusBackSquare)).onPressed();
    scene.api.barrier!.complete();
    await settleFound(tester);

    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
    expect(
      scene.attendance.stateFor(foundMarker).lastConfirm?.discoveryPathUpdated,
      isTrue,
    );
    await closeShell(tester);
  });

  testWidgets('a store build shows no web3 word', (tester) async {
    for (final discovery in [true, false]) {
      await pumpVisit(tester,
          answer: foundAnswer(discovery: discovery, rewards: true));
      await pressVisit(tester);
      await settleFound(tester);
      expect(find.textContaining('KUB8'), findsNothing);
      expect(find.textContaining('POAP'), findsNothing);
      expect(find.textContaining('Attendance record'), findsNothing);
      expect(find.textContaining('Claim badge'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  }, skip: AppConfig.web3Enabled);

  testWidgets('a web3 build keeps the reward and the claim link',
      (tester) async {
    await pumpVisit(tester, answer: foundAnswer(rewards: true));
    await pressVisit(tester);
    await settleFound(tester);
    expect(inFound(find.textContaining('KUB8')), findsOneWidget);
    expect(inFound(find.textContaining('Attendance record: Ready to record')),
        findsOneWidget);
    expect(inFound(find.byKey(const Key('found-claim'))), findsOneWidget);
  }, skip: !AppConfig.web3Enabled);

  testWidgets('no count without one from the server', (tester) async {
    await pumpVisit(tester, answer: foundAnswer(count: null));
    await pressVisit(tester);
    await settleFound(tester);
    expect(find.byKey(foundPage), findsOneWidget);
    expect(find.byKey(const Key('found-count')), findsNothing);
  });

  testWidgets('a badge the server has just given stands with its step',
      (tester) async {
    await pumpVisit(tester,
        answer: foundAnswer(count: 5, badges: const [goodEye]));
    await pressVisit(tester);
    await settleFound(tester);
    expect(inFound(find.text('New badge')), findsOneWidget);
    expect(inFound(find.text('Good eye')), findsOneWidget);
    expect(inFound(find.text('Your fifth find')), findsOneWidget);
  });

  testWidgets('a new badge says its rarity aloud', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpVisit(tester,
        answer: foundAnswer(count: 5, badges: const [goodEye]));
    await pressVisit(tester);
    await settleFound(tester);
    expect(
        tester.getSemantics(find.byKey(const Key('found-badge'))).label,
        allOf(contains('New badge'), contains('Good eye, Common'),
            contains('Your fifth find')));
    semantics.dispose();
  });

  testWidgets('a step passed earlier is not called this find', (tester) async {
    await pumpVisit(tester,
        answer: foundAnswer(count: 7, badges: const [goodEye]));
    await pressVisit(tester);
    await settleFound(tester);
    expect(inFound(find.text('Your fifth find')), findsNothing);
    expect(
        inFound(find.text('You have found 5 works of art.')), findsOneWidget);
  });

  /// How far the cube still has to travel, and the stop's blink colour, on the
  /// first frame the page is built.
  Future<(double, Color?)> firstFrame(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump();
      if (find.byKey(foundPage).evaluate().isNotEmpty) break;
    }
    final shift = tester.widget<Transform>(find
        .ancestor(
            of: find.byKey(const Key('found-cube')),
            matching: find.byType(Transform))
        .first);
    final title =
        tester.widget<KubusSquareTitle>(inFound(find.byType(KubusSquareTitle)));
    return (shift.transform.getTranslation().y, title.stopColor);
  }

  testWidgets('the cube travels down to its place', (tester) async {
    await pumpVisit(tester);
    await pressVisit(tester);
    final (shift, stop) = await firstFrame(tester);
    expect(shift, lessThan(0));
    expect(stop, isNull);
    await settleFound(tester);
  });

  testWidgets('with reduced motion the finished page stands at once',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpVisit(tester);
    await pressVisit(tester);
    final (shift, stop) = await firstFrame(tester);
    expect(shift, 0);
    expect(stop, isNull);
    await settleFound(tester);
  });

  testWidgets('the link is the size of the button and the page has no handle',
      (tester) async {
    // The test font is wide: room for the two to stand side by side.
    await pumpVisit(tester, size: const Size(700, 844));
    await pressVisit(tester);
    await settleFound(tester);
    TextStyle style(String words) =>
        DefaultTextStyle.of(tester.element(inFound(find.text(words)))).style;
    final link = style('Back to the map');
    expect(link.fontSize, style('Back to the work').fontSize);
    expect(link.fontSize, greaterThanOrEqualTo(15));
    expect(link.fontWeight, FontWeight.w800);
    expect(link.decoration, TextDecoration.underline);
    expect(inFound(find.byKey(const Key('family_handle'))), findsNothing);
    final button = tester.getRect(find.byType(FilledButton));
    final words = tester.getRect(inFound(find.text('Back to the map')));
    expect(words.left - button.right, 21);
  });

  testWidgets('a long title scrolls until the button is clear of the island',
      (tester) async {
    await pumpVisit(tester,
        answer: foundAnswer(count: 5, badges: const [goodEye]),
        title: 'The garden on the wall beneath the last lamp in the old city');
    await pressVisit(tester);
    await settleFound(tester);
    await tester.drag(
        inFound(find.byType(CustomScrollView)), const Offset(0, -600));
    await settleFound(tester);
    expect(
      tester.getRect(find.byType(FilledButton)).bottom,
      lessThan(tester.getRect(inFound(find.byType(KubusPhoneIsland))).top),
    );
  });

  testWidgets('Back to the work returns to the artwork', (tester) async {
    await pumpVisit(tester);
    await pressVisit(tester);
    await settleFound(tester);
    await tester.ensureVisible(find.text('Back to the work'));
    await tester.tap(find.text('Back to the work'));
    await settleFound(tester);
    expect(find.byKey(foundPage), findsNothing);
    expect(visitButton, findsOneWidget);
  });

  testWidgets('Escape leaves Found', (tester) async {
    await pumpVisit(tester);
    await pressVisit(tester);
    await settleFound(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleFound(tester);
    expect(find.byKey(foundPage), findsNothing);
  });

  testWidgets('an account change closes the page', (tester) async {
    final scene = await pumpVisit(tester);
    await pressVisit(tester);
    await settleFound(tester);
    scene.profile.setCurrentUser(UserProfile(
      id: 'another',
      walletAddress: '',
      username: 'another',
      displayName: 'Another',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ));
    await settleFound(tester);
    expect(find.byKey(foundPage, skipOffstage: false), findsNothing);
  });

  testWidgets('320 wide at twice the text size does not overflow',
      (tester) async {
    final scene = await pumpVisit(tester,
        size: const Size(320, 640),
        textScale: 2,
        answer: foundAnswer(count: 5, badges: const [goodEye]),
        title: 'The garden on the wall beneath the last lamp in the old city');
    await pressVisit(tester);
    final handler = FlutterError.onError;
    final errors = <String>[];
    FlutterError.onError = (d) => errors.add(d.exceptionAsString());
    await settleFound(tester);
    FlutterError.onError = handler;
    expect(find.byKey(foundPage), findsOneWidget);
    expect(errors, isEmpty);
    expect(scene.errors, isEmpty);
  });

  testWidgets('a work opened from the map search can lead back to the map',
      (tester) async {
    await pumpVisit(tester, size: wide, shellIndex: 1);
    await tester.enterText(find.byType(TextField).first, 'blue');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await settleFound(tester);
    expect(
        tester
            .widget<DesktopArtworkDetailScreen>(
                find.byType(DesktopArtworkDetailScreen))
            .openedFromMap,
        isTrue);
    await closeShell(tester);
  });

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    (
      'Escape',
      (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
    ),
    (
      'Back to the work',
      (tester) => tester.tap(find.text('Back to the work')),
    ),
  ]) {
    testWidgets('in the desktop shell $how returns the focus to the visit',
        (tester) async {
      await pumpVisit(tester, size: wide, shellIndex: 0);
      await pressVisit(tester);
      await settleFound(tester);
      expect(find.byKey(foundPage), findsOneWidget);
      await leave(tester);
      await settleFound(tester);
      expect(find.byKey(foundPage), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'work-visit');
      await closeShell(tester);
    });
  }

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    (
      'rail Back',
      (tester) => tester.tap(find.byType(KubusBackSquare)),
    ),
    (
      'system Back',
      (tester) => tester.binding.handlePopRoute(),
    ),
  ]) {
    testWidgets('in the desktop shell $how returns focus to the visit',
        (tester) async {
      await pumpVisit(tester, size: wide, shellIndex: 0);
      await pressVisit(tester);
      await settleFound(tester);
      expect(find.byKey(foundPage), findsOneWidget);

      await leave(tester);
      await settleFound(tester);
      expect(find.byKey(foundPage), findsNothing);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'work-visit');
      await closeShell(tester);
    });
  }

  testWidgets('leaving Found for another shell page does not focus the visit',
      (tester) async {
    await pumpVisit(tester, size: wide, shellIndex: 0);
    await pressVisit(tester);
    await settleFound(tester);

    railScope(tester).pushSubScreen(
      title: 'Elsewhere',
      child: const Scaffold(body: Center(child: Text('Another page'))),
    );
    await tester.pump();
    expect(find.text('Another page'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('work-visit'));
    railScope(tester).popScreen();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Back from the other page: Found is still open, the visit under it.
    expect(find.text('Another page'), findsNothing);
    expect(find.byKey(foundPage), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('work-visit'));
    await closeShell(tester);
  });

  // Last: the real fonts stay loaded once they are in.
  group('as drawn', () {
    setUpAll(QaFontLoader.ensureLoaded);

    testWidgets('at 1440 the title and the button stand where drawn',
        (tester) async {
      await pumpVisit(tester,
          size: wide,
          shellIndex: 0,
          answer: foundAnswer(count: 5, badges: const [goodEye]));
      await pressVisit(tester);
      await settleFound(tester);
      expect(tester.getRect(inFound(find.text('The blue door'))).top,
          closeTo(300, 4));
      expect(tester.getRect(inFound(find.byType(FilledButton))).top,
          closeTo(552, 4));
      await closeShell(tester);
    });
  });
}
