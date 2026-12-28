import 'dart:async';

import 'package:art_kubus/widgets/avatar_widget.dart';
import 'package:art_kubus/widgets/home/home_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _url = 'https://images.example.test/artist-1.png';

Future<void> _expectFirstFrame(
  WidgetTester tester,
  Widget widget,
  Finder fallback, {
  ImageProvider<Object> source = const NetworkImage(_url),
}) async {
  // Supply an undecoded network image without a real request or wall-clock waits.
  final key = await source.obtainKey(ImageConfiguration.empty);
  final frame = Completer<ImageInfo>();
  imageCache.putIfAbsent(key, () => OneFrameImageStreamCompleter(frame.future));
  addTearDown(() => imageCache.evict(key));

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
        body: Center(child: SizedBox.square(dimension: 96, child: widget))),
  ));
  expect(fallback, findsOneWidget);

  final image =
      await tester.runAsync(() => createTestImage(width: 2, height: 2));
  frame.complete(ImageInfo(image: image!));
  await tester.pump();
  await tester.pump();
  expect(fallback, findsNothing);
  expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
}

void main() {
  testWidgets(
      'avatar keeps its canonical portrait until the first frame',
      (tester) => _expectFirstFrame(
          tester,
          const AvatarWidget(
            wallet: 'artist-1',
            subjectId: 'artist-1',
            displayName: 'Artist One',
            avatarUrl: _url,
            enableProfileNavigation: false,
            fetchMissingAvatar: false,
          ),
          find.byKey(const ValueKey('default-portrait'))));

  testWidgets(
      'HomePhoto swaps its stable fallback for the decoded image',
      (tester) => _expectFirstFrame(
          tester,
          const HomePhoto(_url),
          find.descendant(
              of: find.byType(HomePhoto), matching: find.byType(ColoredBox)),
          // Decoded at the drawn size: 96 px, half as wide again, three times.
          source: const ResizeImage(NetworkImage(_url), width: 432)));
}
