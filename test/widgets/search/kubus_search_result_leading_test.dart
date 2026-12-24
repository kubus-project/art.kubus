import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:art_kubus/widgets/search/kubus_general_search.dart';
import 'package:art_kubus/widgets/common/artwork_cover_fallback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

const _ipfsCid = 'bafybeigdyrzt5sfp7udm7hu76uh7y26nf3efuylqabf3oclgtqy55fbzdi';

Widget _wrap(KubusSearchResult result) {
  return MaterialApp(
    home: Scaffold(
      body: Center(child: KubusSearchResultLeading(result: result)),
    ),
  );
}

/// The HTTP client in widget tests answers 400, so each image candidate fails
/// in real async time. Pump until the chain has had time to step.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
  }
}

String? _imageUrl(WidgetTester tester) {
  final images = tester.widgetList<Image>(find.byType(Image));
  if (images.isEmpty) return null;
  ImageProvider<Object> provider = images.first.image;
  if (provider is ResizeImage) provider = provider.imageProvider;
  return provider is NetworkImage ? provider.url : null;
}

void main() {
  testWidgets(
    'a renamed profile keeps its portrait and announces its current name',
    (tester) async {
      for (final name in ['Maja Novak', 'Maja Kovač']) {
        await tester.pumpWidget(
          _wrap(
            KubusSearchResult(
              label: name,
              kind: KubusSearchResultKind.profile,
              id: 'fixture-profile',
              data: const {
                'walletAddress': 'fixture-wallet',
                'userId': 'fixture-account',
                'avatar': '/api/avatar/fixture-account',
                'avatarSource': 'generated',
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        final tile = find.byType(DefaultPortrait);
        final portrait = tester.widget<DefaultPortrait>(tile);
        expect(portrait.subjectId, 'fixture-account');
        expect(portrait.isInstitution, isFalse);
        expect(tester.getSize(tile), const Size.square(44));
        expect(find.byType(Image), findsNothing);
        expect(find.bySemanticsLabel(name), findsOneWidget);
        expect(find.byType(Text), findsNothing);
      }
    },
  );

  testWidgets('a profile without identifiers keeps the anonymous portrait',
      (tester) async {
    await tester.pumpWidget(_wrap(const KubusSearchResult(
      label: 'Anonymous artist',
      kind: KubusSearchResultKind.profile,
    )));
    await tester.pumpAndSettle();
    expect(
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait)).subjectId,
        'anonymous');
    expect(find.bySemanticsLabel('Anonymous artist'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets(
      'an institution uses its stable identity portrait when no cover exists',
      (tester) async {
    await tester.pumpWidget(_wrap(const KubusSearchResult(
      label: 'Kunsthalle Beispiel',
      kind: KubusSearchResultKind.institution,
      id: 'institution-42',
    )));
    await tester.pumpAndSettle();

    final portrait =
        tester.widget<DefaultPortrait>(find.byType(DefaultPortrait));
    expect(portrait.subjectId, 'institution-42');
    expect(portrait.isInstitution, isTrue);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets(
    'an IPFS artwork row starts on the first gateway and steps to the next',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const KubusSearchResult(
            label: 'Gateway artwork',
            kind: KubusSearchResultKind.artwork,
            id: 'a-ipfs',
            data: <String, dynamic>{'imageUrl': 'ipfs://$_ipfsCid'},
          ),
        ),
      );

      expect(_imageUrl(tester), startsWith('https://dweb.link/ipfs/$_ipfsCid'));

      // dweb.link fails in the test client. The row must step to ipfs.io next,
      // not drop to the glyph after the first gateway.
      String? next;
      for (var i = 0; i < 80 && next == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
        final url = _imageUrl(tester);
        if (url != null && !url.startsWith('https://dweb.link/')) next = url;
      }
      expect(next, startsWith('https://ipfs.io/ipfs/$_ipfsCid'));
    },
  );

  testWidgets('a failed image shows the work drawing in the same 44 px slot', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const KubusSearchResult(
          label: 'Missing study',
          kind: KubusSearchResultKind.artwork,
          id: 'a-missing',
          data: <String, dynamic>{
            'imageUrl': 'https://cdn.example.com/missing-study.png',
          },
        ),
      ),
    );
    await _settle(tester);

    expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    expect(find.byIcon(Icons.auto_awesome), findsNothing);
    expect(find.byType(SvgPicture), findsOneWidget);
    // In a row the drawing is cut to the object, so it fills the box.
    expect(
        tester
            .widget<ArtworkCoverFallback>(find.byType(ArtworkCoverFallback))
            .small,
        isTrue);
    final slot = tester.getSize(find.byType(KubusSearchResultLeading));
    expect(slot, const Size(44, 44));
  });

  testWidgets('a 44 px search preview decodes at the current physical DPR', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        const KubusSearchResult(
          label: 'Search artwork',
          kind: KubusSearchResultKind.artwork,
          id: 'a-search',
          data: <String, dynamic>{
            'imageUrl': 'https://cdn.example.com/search-artwork.png',
          },
        ),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<ResizeImage>());
    final resized = image.image as ResizeImage;
    // The 44 px slot's border leaves 42 px for the image itself.
    expect(resized.width, 126);
    expect(resized.height, isNull);
  });

  testWidgets(
    'a row without an image shows the kind glyph and no network image',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const KubusSearchResult(
            label: 'Collection without a cover',
            kind: KubusSearchResultKind.collection,
            id: 'c-empty',
          ),
        ),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.byIcon(Icons.collections_bookmark_outlined), findsOneWidget);
    },
  );

  testWidgets(
    'an unsafe reference renders the drawing and never a network image',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const KubusSearchResult(
            label: 'Unsafe study',
            kind: KubusSearchResultKind.artwork,
            id: 'a-unsafe',
            data: <String, dynamic>{
              'imageUrl': 'http://10.0.0.5/private/x.png',
            },
          ),
        ),
      );

      expect(find.byType(Image), findsNothing);
      expect(find.byType(SvgPicture), findsOneWidget);
    },
  );
}
