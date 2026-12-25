import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/recent_activity.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_mode_provider.dart';
import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/screens/home_updates_screen.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

final _frameRoot = Platform.environment['KUBUS_UPDATES_FRAMES'];

class _VisualRecentActivityProvider extends RecentActivityProvider {
  _VisualRecentActivityProvider(this.activities)
      : initialized = true,
        isLoading = false;

  @override
  List<RecentActivity> activities;

  @override
  bool initialized;

  @override
  bool isLoading;

  @override
  String? error;

  @override
  Future<void> refresh({bool force = false}) async {}
}

class _OfflineUpdatesMode extends AppModeProvider {
  @override
  bool get isIpfsFallbackMode => true;
}

UserProfile _ownerProfile() => UserProfile(
      id: 'updates-visual-owner',
      userId: 'updates-visual-owner',
      walletAddress: '',
      username: 'updates-owner',
      displayName: 'Updates owner',
      bio: '',
      avatar: '',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

List<RecentActivity> _rows(String state, Locale locale) {
  if (state != 'list' && state != 'failed') return const <RecentActivity>[];
  final body = locale.languageCode == 'sl'
      ? 'Nov odziv na tvoje delo'
      : 'A new response to your work';
  final now = DateTime.now();
  return <RecentActivity>[
    RecentActivity(
      id: 'updates-today',
      category: ActivityCategory.comment,
      title: 'Ana',
      description: body,
      timestamp: now,
      isRead: false,
    ),
    if (state == 'list')
      RecentActivity(
        id: 'updates-earlier',
        category: ActivityCategory.like,
        title: 'Maja',
        description: locale.languageCode == 'sl'
            ? 'Nov odziv na tvojo objavo'
            : 'A new response to your post',
        timestamp: now.subtract(const Duration(days: 8)),
        isRead: true,
      ),
  ];
}

Future<void> _captureUpdatesFrame(
  WidgetTester tester, {
  required String state,
  required Size size,
  required Brightness brightness,
  required Locale locale,
  double textScale = 1,
}) async {
  final provider = _VisualRecentActivityProvider(_rows(state, locale));
  if (state == 'failed') provider.error = 'notification read failed';
  final offlineMode = state == 'offline' ? _OfflineUpdatesMode() : null;
  addTearDown(provider.dispose);
  if (offlineMode != null) addTearDown(offlineMode.dispose);
  final renderErrors = await pumpProductSurface(
    tester,
    size: size,
    brightness: brightness,
    locale: locale,
    textScale: textScale,
    signedInProfile: state == 'guest' ? null : _ownerProfile(),
    settle: const Duration(milliseconds: 100),
    extraProviders: <SingleChildWidget>[
      ChangeNotifierProvider<RecentActivityProvider>.value(value: provider),
      if (offlineMode != null)
        ChangeNotifierProvider<AppModeProvider>.value(value: offlineMode),
    ],
    child: const HomeUpdatesScreen(),
  );
  expect(renderErrors, isEmpty);
  final updatesTitle = AppLocalizations.of(
    tester.element(find.byType(HomeUpdatesScreen).first),
  )!
      .homeBoardUpdates;
  expect(
    find.byWidgetPredicate(
      (widget) => widget is KubusSquareTitle && widget.title == updatesTitle,
    ),
    findsOneWidget,
  );

  if (state == 'preferences') {
    final title = AppLocalizations.of(
      tester.element(find.byType(HomeUpdatesScreen).first),
    )!;
    final settings = find.byTooltip(title.homeBoardNotify);
    await tester.ensureVisible(settings);
    await tester.pump();
    await tester.tap(settings);
    await tester.pumpAndSettle();
  }

  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final name = [
    'updates',
    state,
    '${size.width.toInt()}',
    brightness.name,
    locale.languageCode,
    if (textScale != 1) 'text${textScale.toStringAsFixed(1)}',
  ].join('-');
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('${_frameRoot!}/$name.png')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  expect(tester.takeException(), isNull);
}

void main() {
  final folder = _frameRoot;
  if (folder == null) {
    test('Updates visual frames', () {},
        skip: 'Set KUBUS_UPDATES_FRAMES to a folder for PNG frames.');
    return;
  }

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  const states = <String>[
    'list',
    'preferences',
    'guest',
    'failed',
    'offline',
    'empty',
  ];
  const sizes = <Size>[Size(390, 844), Size(1440, 900)];
  const brightnesses = <Brightness>[Brightness.light, Brightness.dark];
  const locales = <Locale>[Locale('en'), Locale('sl')];

  for (final state in states) {
    for (final size in sizes) {
      for (final brightness in brightnesses) {
        for (final locale in locales) {
          testWidgets(
            '$state Updates frame at ${size.width.toInt()} ${brightness.name} ${locale.languageCode}',
            (tester) async {
              await _captureUpdatesFrame(
                tester,
                state: state,
                size: size,
                brightness: brightness,
                locale: locale,
              );
            },
          );
        }
      }
    }
  }

  testWidgets('Updates stays readable at 320 px with text size 2',
      (tester) async {
    await _captureUpdatesFrame(
      tester,
      state: 'list',
      size: const Size(320, 844),
      brightness: Brightness.dark,
      locale: const Locale('sl'),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
