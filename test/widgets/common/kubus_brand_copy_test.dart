import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_family_brand.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/common/kubus_screen_header.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/profile_screen_harness.dart';

/// The brand is lowercase everywhere and `kubus` is always bold italic where
/// the UI can style it. The pilot strings below are plain l10n values, so the
/// styling comes from [KubusFamilyBrandText] at the point they are shown.
void main() {
  final pilotStrings = <String, String Function(AppLocalizations)>{
    'spatialReconstructionFree': (l) => l.spatialReconstructionFree,
    'spatialReconstructionFreeDetail': (l) => l.spatialReconstructionFreeDetail,
    'spatialReconstructionCancelling': (l) => l.spatialReconstructionCancelling,
    'spatialReconstructionWaiting': (l) => l.spatialReconstructionWaiting,
    'spatialReconstructionProcessing': (l) => l.spatialReconstructionProcessing,
    'spatialSourceProviderDisclosure': (l) => l.spatialSourceProviderDisclosure,
    'spatialReviewProcessingConsent': (l) => l.spatialReviewProcessingConsent,
    'spatialReviewPublicConsequences': (l) => l.spatialReviewPublicConsequences,
    'spatialProgressRemoteBody': (l) => l.spatialProgressRemoteBody,
    'spatialProcessNetworkTitle': (l) => l.spatialProcessNetworkTitle,
    'spatialRemotePrivacyTitle': (l) => l.spatialRemotePrivacyTitle,
    'authSignInTitle': (l) => l.authSignInTitle,
    'spatialProgressLeaveHint': (l) => l.spatialProgressLeaveHint,
    'spatialPilotNodeExplanation': (l) => l.spatialPilotNodeExplanation,
    'kubusNodeOfferGpu': (l) => l.kubusNodeOfferGpu,
    'kubusNodeOfferGpuBody': (l) => l.kubusNodeOfferGpuBody,
    'kubusNodeDownloadAction': (l) => l.kubusNodeDownloadAction,
  };

  List<TextSpan> brandRuns(InlineSpan root) {
    final runs = <TextSpan>[];
    root.visitChildren((span) {
      if (span is TextSpan && span.text?.toLowerCase() == 'kubus') {
        runs.add(span);
      }
      return true;
    });
    return runs;
  }

  test('no ARB value spells the brand with a capital K', () {
    for (final locale in ['en', 'sl']) {
      final text = File('lib/l10n/app_$locale.arb').readAsStringSync();
      expect(RegExp(r'Kubus').allMatches(text).length, 0,
          reason: 'app_$locale.arb must say kubus, never Kubus');
    }
  });

  for (final locale in ['en', 'sl']) {
    group('pilot strings in $locale', () {
      final l10n = lookupAppLocalizations(Locale(locale));
      pilotStrings.forEach((key, read) {
        test('$key renders kubus bold italic, lowercase', () {
          final text = read(l10n);
          expect(text, isNot(contains('Kubus')));
          final span = KubusFamilyBrandText.span(text);
          expect(span.toPlainText(), text);
          if (!KubusFamilyBrandText.containsBrandToken(text)) {
            // Not every key names the brand in every locale.
            expect(text.toLowerCase(), isNot(matches(r'(^|\W)kubus(\W|$)')));
            return;
          }
          final runs = brandRuns(span);
          expect(runs, isNotEmpty);
          for (final run in runs) {
            expect(run.text, 'kubus');
            expect(run.style?.fontStyle, FontStyle.italic);
            expect(run.style?.fontWeight, FontWeight.w800);
          }
        });
      });
    });
  }

  testWidgets('KubusFamilyBrandText paints the brand bold italic',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: KubusFamilyBrandText('Processing on the kubus network.'),
    ));
    final rich = tester.widget<RichText>(find.byType(RichText).last);
    final runs = brandRuns(rich.text);
    expect(runs.single.style?.fontStyle, FontStyle.italic);
    expect(runs.single.style?.fontWeight, FontWeight.w800);
    expect(find.text('Processing on the kubus network.'), findsOneWidget);
  });

  testWidgets('plain copy without the brand is left untouched', (tester) async {
    final span = KubusFamilyBrandText.span('Sign in to continue',
        style: const TextStyle(fontSize: 12));
    expect(span.children, isNull);
    expect(span.text, 'Sign in to continue');
  });

  test('hashtag styling covers only the family name letters', () {
    final artKubus = KubusFamilyBrandText.styledRanges('#art.kubus');
    expect(artKubus, hasLength(1));
    expect(artKubus.single.start, 5);
    expect(artKubus.single.end, 10);
    final kubus = KubusFamilyBrandText.styledRanges('#kubus');
    expect(kubus, hasLength(1));
    expect(kubus.single.start, 1);
    expect(kubus.single.end, 6);
    for (final text in <String>[
      '#artkubus',
      'kubus.site/#kubus',
      'https://x.test/a.mp4#kubus-media=video',
      '@kubus',
    ]) {
      expect(KubusFamilyBrandText.styledRanges(text), isEmpty, reason: text);
    }
  });

  testWidgets(
      'the public-entry header bar renders art.kubus with kubus bold '
      'italic', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KubusScreenHeaderBar(
          title: 'art.kubus',
          compact: true,
          titleStyle: KubusTextStyles.screenTitle,
        ),
      ),
    ));
    final rich = tester.widget<RichText>(find.byType(RichText).first);
    final runs = brandRuns(rich.text);
    expect(runs, hasLength(1));
    expect(runs.single.style?.fontStyle, FontStyle.italic);
    expect(runs.single.style?.fontWeight, FontWeight.w800);
    expect(rich.text.toPlainText(), 'art.kubus');
  });

  testWidgets('a header names kubus the same way in what a person wrote',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KubusScreenHeaderBar(
          title: 'Friends of kubus',
          subtitle: 'Write to hello@kubus.site about kubus',
          compact: true,
        ),
      ),
    ));
    final lines = tester.widgetList<RichText>(find.byType(RichText)).toList();
    final title =
        lines.singleWhere((r) => r.text.toPlainText() == 'Friends of kubus');
    final subtitle = lines.singleWhere(
        (r) => r.text.toPlainText() == 'Write to hello@kubus.site about kubus');
    expect(brandRuns(title.text), hasLength(1));
    // The address keeps its own letters.
    expect(brandRuns(subtitle.text), hasLength(1));
  });

  testWidgets(
      'the unavailable shared page says what is missing without a brand '
      'strip', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: UnavailableEntityScaffold(
        reason: UnavailableEntityReason.notFound,
        place: KubusPlace.map,
        onRetry: () {},
      ),
    ));
    await tester.pump();
    expect(
        find.descendant(
            of: find.byType(AppBar), matching: find.byType(RichText)),
        findsNothing);
    expect(find.byType(UnavailableEntityScaffold), findsOneWidget);
    final title = tester.widget<KubusSquareTitle>(
      find.byType(KubusSquareTitle),
    );
    expect(
      title.title,
      AppLocalizations.of(tester.element(find.byType(KubusSquareTitle)))!
          .goneTitle,
    );
  });

  test('brand-bearing pilot strings are never handed to a plain Text', () {
    // Each of these l10n values names kubus, so the UI must show it through
    // KubusFamilyBrandText; a plain Text(...) would render kubus upright.
    final plain = RegExp(
      r'\bText\(\s*(?:_?l10n|AppLocalizations\.of\(context\)!?)\.'
      r'(spatialProgressLeaveHint|spatialPilotNodeExplanation|'
      r'kubusNodeOfferGpu|kubusNodeOfferGpuBody|kubusNodeDownloadAction|'
      r'spatialReconstructionFree|spatialReconstructionFreeDetail|'
      r'spatialReconstructionCancelling|'
      r'spatialReconstructionWaiting|spatialReconstructionProcessing|'
      r'spatialSourceProviderDisclosure|spatialProgressRemoteBody|'
      r'spatialReviewProcessingConsent|spatialReviewPublicConsequences|'
      r'spatialProcessNetworkTitle|spatialRemotePrivacyTitle|'
      r'spatialResultReviewBody|spatialFailedLocalBody|'
      r'spatialProcessOwnNodeSubtitle|availabilityNodeTitle)\b',
    );
    // Positive controls: the pattern must bite a plain Text and spare the
    // brand widget, otherwise this scan is silently vacuous.
    expect(plain.hasMatch('Text(l10n.kubusNodeOfferGpu)'), isTrue);
    expect(
        plain.hasMatch('child: Text(   l10n.availabilityNodeTitle,'), isTrue);
    expect(plain.hasMatch('KubusFamilyBrandText(l10n.kubusNodeOfferGpu)'),
        isFalse);
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.contains('l10n')) continue;
      final source = entity.readAsStringSync();
      if (plain.hasMatch(source)) offenders.add(entity.path);
    }
    expect(offenders, isEmpty);
  });

  test('no sentence of ours that names kubus is handed to a plain Text', () {
    final named = <String>{};
    for (final locale in ['en', 'sl']) {
      final arb =
          jsonDecode(File('lib/l10n/app_$locale.arb').readAsStringSync())
              as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in arb.entries) {
        if (key.startsWith('@') || value is! String) continue;
        if (KubusFamilyBrandText.containsBrandToken(value)) named.add(key);
      }
    }
    expect(named, contains('supportFaqQuestion1'));
    // A notice styles its own words, see the test below.
    final plain = RegExp(
      r'(?<!content:\s{0,40})\bText\(\s*'
      r'(?:_?l10n|l|AppLocalizations\.of\(context\)!?)\.'
      '(${named.join('|')})\\b',
    );
    expect(plain.hasMatch('child: Text(l10n.supportFaqQuestion1)'), isTrue);
    expect(plain.hasMatch('KubusFamilyBrandText(l10n.supportFaqQuestion1)'),
        isFalse);
    expect(
      [
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File &&
              file.path.endsWith('.dart') &&
              !file.path.contains('l10n') &&
              !file.path.contains('api_keys'))
            for (final match in plain.allMatches(file.readAsStringSync()))
              '${file.path}: ${match.group(1)}',
      ],
      isEmpty,
    );
  });

  testWidgets('notices, buttons and links say kubus as every page does',
      (tester) async {
    const words = 'Pair kubus Node';
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(builder: (context) {
          page = context;
          return Column(children: [
            KubusButton(label: words, onPressed: () {}),
            KubusFlatLink(label: words, onPressed: () {}),
          ]);
        }),
      ),
    ));
    ScaffoldMessenger.of(page)
        .showKubusSnackBar(const SnackBar(content: Text(words)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final shown = find.text(words);
    expect(shown, findsNWidgets(3));
    for (final text in tester.widgetList<Text>(shown)) {
      expect(
          brandRuns(text.textSpan!).single.style?.fontStyle, FontStyle.italic);
    }
  });

  test('record and people copy goes through the family brand renderer', () {
    final plainFields = <String, List<RegExp>>{
      'lib/widgets/common/programme_detail_head.dart': [
        RegExp(r'\bText\(\s*title,\s*key:\s*textKey'),
      ],
      'lib/widgets/detail/gallery_presentation.dart': [
        RegExp(r'\bText\(\s*artwork\.(?:title|artist|description)'),
      ],
      'lib/widgets/community/community_post_card_flat.dart': [
        RegExp(r'\bText\(\s*event\.title'),
      ],
      'lib/screens/community/profile_screen_methods.dart': [
        RegExp(r'\bText\(\s*artwork\.title'),
      ],
      'lib/screens/community/profile_posts_screen.dart': [
        RegExp(r'\bText\(\s*name,\s*style:\s*titleStyle'),
      ],
      'lib/widgets/community/community_subject_picker.dart': [
        RegExp(r'\bText\(\s*preview\.(?:title|subtitle)'),
      ],
      'lib/widgets/community/community_search_institution_tile.dart': [
        RegExp(r'\bText\(\s*name,\s*style:'),
      ],
      'lib/widgets/common/programme_relation_row.dart': [
        RegExp(r'\bText\(title,\s*style:\s*type\.rowTitle'),
      ],
      'lib/widgets/common/artwork_wall.dart': [
        RegExp(r'\bText\(title,\s*style:\s*type\.rowTitle'),
        RegExp(r'\bText\(credit,\s*style:\s*type\.small'),
      ],
      'lib/widgets/home/home_parts.dart': [
        RegExp(r'\bText\(entry\.title'),
      ],
      'lib/screens/events/event_detail_screen.dart': [
        RegExp(r'\bText\(exhibition\.title'),
      ],
      'lib/screens/events/exhibition_detail_screen.dart': [
        RegExp(r'\bText\(event\.title'),
      ],
      'lib/screens/events/exhibition_list_screen.dart': [
        RegExp(r'\bText\(exhibition\.title'),
      ],
      'lib/screens/events/exhibition_creator_screen.dart': [
        RegExp(r'\bText\(event\.title'),
      ],
      'lib/screens/art/collection_settings_screen.dart': [
        RegExp(r'\bText\(art\.title'),
      ],
      'lib/screens/art/found_screen.dart': [
        RegExp(r'\bText\(find\.artwork\.title'),
        RegExp(r'\bText\(title,\s*semanticsLabel:'),
      ],
      'lib/screens/art/artwork_edit_screen.dart': [
        RegExp(
            r'\bText\(l10n\.artistGalleryDeleteConfirmBody\(artwork\.title\)'),
        RegExp(r'\bText\(l10n\.artistGalleryDeletedToast\(artwork\.title\)'),
      ],
      'lib/widgets/artwork_detail/management.dart': [
        RegExp(
            r'\bText\(l10n\.artistGalleryDeleteConfirmBody\(artwork\.title\)'),
        RegExp(r'\bText\(l10n\.artistGalleryDeletedToast\(artwork\.title\)'),
      ],
      'lib/screens/web3/artist/artist_portfolio_screen.dart': [
        RegExp(r'\bText\(l10n\.artistGalleryDeleteConfirmBody\(title\)'),
        RegExp(r'\bText\(l10n\.artistGalleryDeletedToast\(artwork\.title\)'),
      ],
      'lib/screens/art/ar_screen.dart': [
        RegExp(r'\bText\(l10n\.arMarkerNearbyToast\(marker\.name\)'),
      ],
      'lib/widgets/ar_marker_scanner.dart': [
        RegExp(r"\bText\(artworkData\['title'\]"),
        RegExp(r"\bText\(artworkData\['description'\]"),
        RegExp(r'\bText\(dialogL10n\.arMarkerScannerByArtist'),
      ],
      'lib/screens/spatial/artwork_spatial_source_screen.dart': [
        RegExp(r'\bText\(artwork\.title\.trim\(\)'),
      ],
      'lib/screens/spatial/spatial_library_detail_screen.dart': [
        RegExp(r'\bText\(display\.title'),
      ],
      'lib/widgets/verification/institution_verification_panel.dart': [
        RegExp(r'\bText\(membership\.institutionName'),
      ],
      'lib/screens/community/group_feed_screen.dart': [
        RegExp(r'\bText\(summary\.name'),
      ],
    };
    final offenders = <String>[];
    for (final entry in plainFields.entries) {
      final source = File(entry.key).readAsStringSync();
      if (entry.value.any((pattern) => pattern.hasMatch(source))) {
        offenders.add(entry.key);
      }
    }
    expect(offenders, isEmpty);
  });

  testWidgets('the shared profile has no brand strip', (tester) async {
    await pumpProfileSurface(
      tester,
      surface: ProfileSurface.mobilePublic,
      publicEntityView: true,
    );
    expect(
      find
          .descendant(
            of: find.byType(AppBar),
            matching: find.byType(RichText),
          )
          .evaluate()
          .where((element) => (element.widget as RichText)
              .text
              .toPlainText()
              .contains('kubus')),
      isEmpty,
    );
  });
}
