import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/providers/community_subject_provider.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/common/kubus_tap_area.dart';
import 'package:art_kubus/widgets/community/community_post_media_carousel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _imageUrl = 'https://example.test/uploads/cursor-image.jpg';

Widget _app(Widget child) => ChangeNotifierProvider<CommunitySubjectProvider>(
      create: (_) => CommunitySubjectProvider(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: ThemeData(extensions: [KubusColorRoles.light]),
        home: Scaffold(body: Center(child: child)),
      ),
    );

bool _hasClickCursor(WidgetTester tester, Finder target) {
  final regions = <MouseRegion>[
    ...tester.widgetList<MouseRegion>(
      find.ancestor(of: target, matching: find.byType(MouseRegion)),
    ),
    ...tester.widgetList<MouseRegion>(
      find.descendant(of: target, matching: find.byType(MouseRegion)),
    ),
  ];
  return regions.any((region) => region.cursor == SystemMouseCursors.click);
}

void main() {
  testWidgets('a tap area shows the pointer only while it answers',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_app(KubusTapArea(
      onTap: () => taps++,
      child: const Text('Open'),
    )));
    expect(_hasClickCursor(tester, find.text('Open')), isTrue);
    await tester.tap(find.text('Open'));
    expect(taps, 1);

    await tester
        .pumpWidget(_app(const KubusTapArea(onTap: null, child: Text('Open'))));
    expect(_hasClickCursor(tester, find.text('Open')), isFalse);
  });

  testWidgets('avatar cursor follows profile navigation, not prefetch',
      (tester) async {
    await tester.pumpWidget(_app(const AvatarWidget(
      wallet: 'cursor-avatar',
      showStatusIndicator: false,
      fetchMissingAvatar: false,
      enableProfileNavigation: true,
    )));
    expect(_hasClickCursor(tester, find.byType(AvatarWidget)), isTrue);

    await tester.pumpWidget(_app(const AvatarWidget(
      wallet: 'cursor-avatar',
      showStatusIndicator: false,
      fetchMissingAvatar: false,
      enableProfileNavigation: false,
    )));
    expect(_hasClickCursor(tester, find.byType(AvatarWidget)), isFalse);
  });

  testWidgets('a picture shows the pointer only when it opens', (tester) async {
    await tester.pumpWidget(_app(CommunityPostMediaCarousel(
      mediaUrls: const <String>[_imageUrl],
      onOpenMedia: (_) {},
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isTrue,
    );

    await tester.pumpWidget(_app(const CommunityPostMediaCarousel(
      mediaUrls: <String>[_imageUrl],
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isFalse,
    );

    await tester.pumpWidget(_app(CommunityPostMediaCarousel(
      mediaUrls: const <String>[_imageUrl, 'https://example.test/clip.mp4'],
      compact: true,
      onOpenMedia: (_) {},
    )));
    expect(
      _hasClickCursor(tester, find.byType(CommunityPostMediaCarousel)),
      isTrue,
    );
  });
}
