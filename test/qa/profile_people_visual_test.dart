import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/community/profile_people_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/qa_font_loader.dart';
import '../support/spatial_page_test_harness.dart';

const _subject = 'people-subject-000000000000000000000000000000000000';

List<Map<String, dynamic>> _people(
  int start,
  int count, {
  bool longNames = false,
}) =>
    List<Map<String, dynamic>>.generate(
      count,
      (index) => <String, dynamic>{
        'walletAddress':
            'person-${start + index}-000000000000000000000000000000000000',
        'displayName': longNames
            ? 'Ana Kovač Institute for Contemporary Muralism and Community Art '
                '${start + index}'
            : 'Oseba ${start + index}',
        'username': 'oseba_${start + index}',
      },
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final frameRoot = Platform.environment['KUBUS_PROFILE_FRAMES'];
  if (frameRoot == null || frameRoot.isEmpty) {
    test(
      'profile people visual frames are opt-in',
      () {},
      skip: 'Set KUBUS_PROFILE_FRAMES to write people screenshots.',
    );
    return;
  }

  final output = Directory(frameRoot);
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    output.createSync(recursive: true);
  });

  testWidgets('writes the followers and following visual matrix',
      (tester) async {
    AccountIdentity.resetForTesting();
    addTearDown(AccountIdentity.resetForTesting);
    final profile = ProfileProvider();
    addTearDown(profile.dispose);

    final scenes = <_PeopleScene>[
      _PeopleScene(
        name: 'followers-long-names',
        kind: ProfilePeopleScreenKind.followers,
        total: 2,
        loader: (page, {required force}) async =>
            _people(0, 2, longNames: true),
      ),
      _PeopleScene(
        name: 'following',
        kind: ProfilePeopleScreenKind.following,
        total: 3,
        loader: (page, {required force}) async => _people(3, 3),
      ),
      _PeopleScene(
        name: 'empty',
        kind: ProfilePeopleScreenKind.followers,
        total: 0,
        loader: (page, {required force}) async => const [],
      ),
      _PeopleScene(
        name: 'failed-first',
        kind: ProfilePeopleScreenKind.followers,
        total: 1,
        loader: (page, {required force}) async => throw StateError('fixture'),
      ),
      _PeopleScene(
        name: 'failed-next',
        kind: ProfilePeopleScreenKind.following,
        total: 100,
        loadNextBeforeCapture: true,
        loader: (page, {required force}) async {
          if (page == 1) return _people(0, 50);
          throw StateError('fixture');
        },
      ),
      _PeopleScene(
        name: 'guest',
        kind: ProfilePeopleScreenKind.followers,
        total: 1,
        loader: (page, {required force}) async => _people(0, 1),
      ),
    ];
    const sizes = <Size>[Size(390, 844), Size(1440, 900)];
    const appearances = <({Brightness brightness, Locale locale})>[
      (brightness: Brightness.light, locale: Locale('en')),
      (brightness: Brightness.dark, locale: Locale('en')),
      (brightness: Brightness.light, locale: Locale('sl')),
      (brightness: Brightness.dark, locale: Locale('sl')),
    ];

    for (final scene in scenes) {
      for (final size in sizes) {
        for (final appearance in appearances) {
          await _capturePeople(
            tester,
            output,
            profile: profile,
            scene: scene,
            size: size,
            locale: appearance.locale,
            brightness: appearance.brightness,
          );
        }
      }
    }

    await _capturePeople(
      tester,
      output,
      profile: profile,
      scene: scenes.first,
      size: const Size(320, 844),
      locale: const Locale('sl'),
      brightness: Brightness.dark,
      textScale: 2,
      nameSuffix: 'text2',
    );
  });
}

class _PeopleScene {
  const _PeopleScene({
    required this.name,
    required this.kind,
    required this.total,
    required this.loader,
    this.loadNextBeforeCapture = false,
  });

  final String name;
  final ProfilePeopleScreenKind kind;
  final int? total;
  final ProfilePeoplePageLoader loader;
  final bool loadNextBeforeCapture;
}

Future<void> _capturePeople(
  WidgetTester tester,
  Directory output, {
  required ProfileProvider profile,
  required _PeopleScene scene,
  required Size size,
  required Locale locale,
  required Brightness brightness,
  double textScale = 1,
  String? nameSuffix,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final embedded = size.width >= 1024;
  final screen = ProfilePeopleScreen(
    walletAddress: _subject,
    kind: scene.kind,
    totalCount: scene.total,
    pageLoader: scene.loader,
    embedded: embedded,
    prefetchPeople: false,
  );
  final hosted =
      embedded ? DesktopSubScreen(title: 'People', child: screen) : screen;
  final host = spatialPageTestHarness(
    accountId: 'people-visual-guest',
    profileProvider: profile,
    child: MaterialApp(
      key: ValueKey<String>(
        'people-app-${scene.name}-${size.width}-${locale.languageCode}-'
        '${brightness.name}-$textScale',
      ),
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: brightness == Brightness.dark
          ? ThemeProvider().darkTheme
          : ThemeProvider().lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: _PeopleRouteLauncher(
        child: RepaintBoundary(
          key: const ValueKey<String>('people-frame-boundary'),
          child: hosted,
        ),
      ),
    ),
  );
  await tester.pumpWidget(host);
  await tester.pumpAndSettle();
  if (embedded) {
    expect(find.byType(KubusBackSquare), findsOneWidget);
  }
  // One Back: the host's own on the desktop, the page's on the phone.
  expect(find.byKey(const Key('page_back')), findsOneWidget);

  if (scene.loadNextBeforeCapture) {
    final loadMore = find.text(
      locale.languageCode == 'sl' ? 'Naloži več' : 'Load more',
    );
    await tester.ensureVisible(loadMore);
    await tester.pump();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
  }
  if (textScale >= 2) expect(tester.takeException(), isNull);

  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey<String>('people-frame-boundary')),
  );
  late final List<int> png;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    png = data!.buffer.asUint8List();
    image.dispose();
  });
  final appearance = '${brightness.name}-${locale.languageCode}';
  final suffix = nameSuffix == null ? '' : '-$nameSuffix';
  final filename =
      'people-${scene.name}-${size.width.toInt()}-$appearance$suffix.png';
  File('${output.path}/$filename').writeAsBytesSync(png);
  await tester.pump(const Duration(seconds: 2));
}

class _PeopleRouteLauncher extends StatefulWidget {
  const _PeopleRouteLauncher({required this.child});

  final Widget child;

  @override
  State<_PeopleRouteLauncher> createState() => _PeopleRouteLauncherState();
}

class _PeopleRouteLauncherState extends State<_PeopleRouteLauncher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => widget.child),
      );
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
