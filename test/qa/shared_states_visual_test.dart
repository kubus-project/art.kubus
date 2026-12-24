import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/analytics_consent_prompt.dart';
import 'package:art_kubus/widgets/app_mode_unavailable_state.dart';
import 'package:art_kubus/widgets/common/kubus_sheet.dart';
import 'package:art_kubus/widgets/empty_state_card.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/widgets/states/kubus_product_states.dart';
import 'package:art_kubus/widgets/unavailable_entity_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// Pictures of the shared sheet, state views and small states. Set
/// `KUBUS_SHARED_FRAMES` to a folder to write them.
void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  if (folder == null) {
    test('shared state frames', () {}, skip: 'Set KUBUS_SHARED_FRAMES.');
    return;
  }
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  void shot(
    String name,
    Widget body, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    Locale locale = const Locale('en'),
    double scale = 1,
    bool island = false,
    Future<void> Function(BuildContext)? act,
  }) {
    testWidgets(name, (tester) async {
      SharedPreferences.setMockInitialValues({});
      final previous = FlutterError.onError;
      final errors = await pumpProductSurface(
        tester,
        size: size,
        brightness: brightness,
        locale: locale,
        settle: const Duration(milliseconds: 100),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              extendBody: true,
              backgroundColor: KubusFamilyColors.of(context).ground,
              bottomNavigationBar: island
                  ? const KubusPhoneIsland(current: KubusPlace.home)
                  : null,
              body: KeyedSubtree(key: const Key('page'), child: body),
            ),
          ),
        ),
      );
      if (act != null) {
        await tester.pump(const Duration(milliseconds: 200));
        await act(tester.element(find.byKey(const Key('page'))));
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      FlutterError.onError = previous;
      await tester.runAsync(() async {
        final layer =
            tester.binding.renderViews.first.debugLayer! as OffsetLayer;
        final image = await layer.toImage(Offset.zero & size);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    });
  }

  const wide = Size(1440, 900);
  const narrow = Size(320, 640);
  const sl = Locale('sl');
  const dark = Brightness.dark;

  Future<void> sheet(BuildContext context) async {
    showKubusSheet<void>(
      context: context,
      title: 'More',
      builder: (_) => Column(children: [
        for (final row in const [
          'Share',
          'Save',
          'Add to a collection',
          'Report'
        ])
          ListTile(contentPadding: EdgeInsets.zero, title: Text(row)),
      ]),
    );
  }

  shot('c-sheet-390', const SizedBox(), act: sheet);
  shot('c-sheet-390-dark', const SizedBox(), act: sheet, brightness: dark);
  shot('c-sheet-1440', const SizedBox(), act: sheet, size: wide);
  shot('c-sheet-320-text2', const SizedBox(),
      act: sheet, size: narrow, scale: 2);

  Widget offline() => KubusStateView(
      kind: KubusFailureKind.offline, onRetry: () {}, onBack: () {});
  shot('c-offline-390', offline(), island: true);
  shot('c-offline-390-dark-sl', offline(), brightness: dark, locale: sl);
  shot('c-offline-1440', offline(), size: wide);
  shot('c-offline-1440-dark', offline(), size: wide, brightness: dark);
  shot(
      'c-server-320-text2-sl',
      KubusStateView(
          kind: KubusFailureKind.server, onRetry: () {}, onBack: () {}),
      size: narrow,
      scale: 2,
      locale: sl);
  Widget section() => ListView(
        padding: const EdgeInsets.fromLTRB(21, 89, 21, 21),
        children: [
          const KubusSectionLoading(),
          KubusStateView(
              kind: KubusFailureKind.network, compact: true, onRetry: () {}),
          EmptyStateCard(
            title: 'No works yet',
            description: 'Add the first one and it stands here.',
            showAction: true,
            actionLabel: 'Add a work',
            onAction: () {},
          ),
        ],
      );
  shot('c-sections-390', section());
  shot('c-sections-390-dark', section(), brightness: dark);
  shot('c-sections-1440', section(), size: wide);

  Widget consent() => AnalyticsConsentHost(
        consent: OptionalAnalyticsConsent.instance,
        collectionPossible: () => true,
        child: const SizedBox.expand(),
      );
  const gone = Center(child: PublicEntityNotFoundBody());
  shot('g-gone-390', gone);
  shot('g-gone-390-dark-sl', gone, brightness: dark, locale: sl);
  shot('g-gone-1440', gone, size: wide);
  shot('g-gone-320-text2-sl', gone, size: narrow, scale: 2, locale: sl);
  Widget dead(UnavailableEntityReason reason) => UnavailableEntityScaffold(
        entityLabel: 'Event',
        reason: reason,
        publicEntityView: true,
        onRetry: () {},
      );
  shot('g-private-390-sl', dead(UnavailableEntityReason.notFound), locale: sl);
  shot('g-loadfail-390', dead(UnavailableEntityReason.loadFailed));
  shot(
      'g-mode-390-sl',
      const AppModeUnavailableState(
          featureLabel: 'Sporočila', title: 'Sporočila'),
      locale: sl);
  shot('g-consent-390-sl', consent(), locale: sl);
  shot('g-consent-320-text2-sl', consent(), size: narrow, scale: 2, locale: sl);
  shot('g-consent-320-text2-sl-end', consent(),
      size: narrow, scale: 2, locale: sl, act: (context) async {
    // The words scrolled to their end; the two choices stay where they are.
    final scrolls = find.descendant(
        of: find.byKey(const ValueKey('analytics-consent-prompt')),
        matching: find.byType(Scrollable));
    final state = scrolls.evaluate().first as StatefulElement;
    final position = (state.state as ScrollableState).position;
    position.jumpTo(position.maxScrollExtent);
  });
  shot(
      'g-server-320-text2-sl',
      KubusStateView(
          kind: KubusFailureKind.server, onRetry: () {}, onBack: () {}),
      size: narrow,
      scale: 2,
      locale: sl);
}
