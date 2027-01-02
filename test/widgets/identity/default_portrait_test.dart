import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/frames.dart';

void main() {
  test('the complete SVG matches the shared Node artwork byte for byte', () {
    final vectors = jsonDecode(
      File('test/widgets/identity/portrait_vectors.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    for (final entry in vectors.entries) {
      final hashes = <String>[];
      for (final place in [false, true]) {
        for (final mode in [Brightness.light, Brightness.dark]) {
          final svg =
              portraitSvg(entry.key, isInstitution: place, brightness: mode);
          hashes.add(base64Encode(sha256.convert(utf8.encode(svg)).bytes));
          expect(svg, isNot(contains(entry.key)));
        }
      }
      expect(hashes, entry.value, reason: entry.key);
    }
  });

  testWidgets(
      'the actual avatar renders at 44 and 132 logical pixels in both themes',
      (tester) async {
    // Each column exercises the same one of the six hues in both kinds.
    const samples = [0, 26, 84, 8, 53, 10];
    Widget pair(int seed, bool place) => Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final radius in [66.0, 22.0])
              AvatarWidget(
                wallet: 'fixture-$seed',
                radius: radius,
                isInstitution: place,
                fetchMissingAvatar: false,
                enableProfileNavigation: false,
                showStatusIndicator: false,
              ),
          ],
        );
    Widget row(Brightness mode, bool place) => Theme(
          data: ThemeData(brightness: mode),
          child: ColoredBox(
            color: mode == Brightness.light ? Colors.white : Colors.black,
            child: SizedBox(
              height: 200,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [for (final seed in samples) pair(seed, place)],
              ),
            ),
          ),
        );
    tester.view.physicalSize = const Size(960, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Column(children: [
          for (final mode in [Brightness.light, Brightness.dark])
            for (final place in [false, true]) row(mode, place),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(DefaultPortrait), findsNWidgets(48));
    expect(find.byType(Image), findsNothing);
    for (final side in [44.0, 132.0]) {
      final tiles =
          find.byWidgetPredicate((w) => w is DefaultPortrait && w.size == side);
      expect(tiles, findsNWidgets(24));
      expect(tester.getSize(tiles.first), Size.square(side));
    }
    await saveFrame(tester, 'default-portraits');
  });
}
