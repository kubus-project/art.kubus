import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/navigation/kubus_island_mount.dart';
import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:art_kubus/widgets/settings_confirmation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/product_surface_harness.dart';
import '../support/qa_font_loader.dart';

/// Pictures of the shared notice and dialog. Set `KUBUS_SHARED_FRAMES` to a
/// folder to write them.
void main() {
  final folder = Platform.environment['KUBUS_SHARED_FRAMES'];
  if (folder == null) {
    test('shared part frames', () {}, skip: 'Set KUBUS_SHARED_FRAMES.');
    return;
  }
  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    Directory(folder).createSync(recursive: true);
  });

  void shot(
    String name,
    Future<void> Function(BuildContext context) act, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double scale = 1,
    double keyboard = 0,
    bool island = false,
    Locale locale = const Locale('en'),
  }) {
    testWidgets(name, (tester) async {
      final previous = FlutterError.onError;
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      final errors = await pumpProductSurface(
        tester,
        size: size,
        brightness: brightness,
        locale: locale,
        settle: const Duration(milliseconds: 100),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                viewInsets: EdgeInsets.only(bottom: keyboard)),
            child: Scaffold(
              extendBody: true,
              backgroundColor: KubusFamilyColors.of(context).ground,
              bottomNavigationBar: island
                  ? const KubusPhoneIsland(current: KubusPlace.home)
                  : null,
              body: ListView(
                key: const Key('page'),
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(21, 89, 21, 21),
                children: [
                  for (var i = 0; i < 9; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 34),
                      child: Text('A work near you, row ${i + 1}',
                          style: KubusFamilyType.of(context).rowTitle),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      // Large text is set for the overlay too.
      await act(tester.element(find.byKey(const Key('page'))));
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

  Future<void> Function(BuildContext) notice(
    String text, {
    String? action,
    KubusSnackBarTone tone = KubusSnackBarTone.neutral,
  }) =>
      (context) async {
        ScaffoldMessenger.of(context).showKubusSnackBar(
          SnackBar(
            content: Text(text),
            action: action == null
                ? null
                : SnackBarAction(label: action, onPressed: () {}),
          ),
          tone: tone,
        );
      };

  Widget scaled(BuildContext context, double scale, Widget child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child,
      );

  Future<void> Function(BuildContext) dialog({
    required String title,
    required Widget Function(BuildContext) content,
    required List<Widget> Function(BuildContext) actions,
    double scale = 1,
    Widget? icon,
  }) =>
      (context) async {
        showKubusDialog<void>(
          context: context,
          builder: (ctx) => scaled(
            ctx,
            scale,
            Builder(
              builder: (ctx) => KubusAlertDialog(
                icon: icon,
                title: Text(title),
                content: content(ctx),
                actions: actions(ctx),
              ),
            ),
          ),
        );
      };

  List<Widget> two(BuildContext context) => [
        TextButton(onPressed: () {}, child: const Text('Cancel')),
        FilledButton(onPressed: () {}, child: const Text('Save')),
      ];
  Widget short(BuildContext _) =>
      const Text('Your changes are kept on this phone until you save them.');

  shot('notice-saved-390', notice('Saved.', tone: KubusSnackBarTone.success));
  shot('notice-saved-390-dark',
      notice('Saved.', tone: KubusSnackBarTone.success),
      brightness: Brightness.dark);
  shot(
      'notice-two-lines-action-390',
      notice('That did not save because there is no connection right now.',
          action: 'Try again', tone: KubusSnackBarTone.error));
  shot(
      'notice-warning-island-390',
      notice('You are offline. Showing what is saved.',
          tone: KubusSnackBarTone.warning),
      island: true);
  shot('notice-action-island-390-dark',
      notice('Removed from saved.', action: 'Undo'),
      island: true, brightness: Brightness.dark);
  shot('notice-keyboard-390', notice('Copied.'), keyboard: 300);
  shot('notice-in-dialog-390', (context) async {
    showKubusDialog<void>(
      context: context,
      builder: (ctx) => KubusAlertDialog(
        title: const Text('Invite'),
        content:
            const Text('A notice from inside this dialog stays behind it.'),
        actions: two(ctx),
      ),
    );
    await Future<void>.value();
    ScaffoldMessenger.of(context)
        .showKubusSnackBar(const SnackBar(content: Text('Copied.')));
  });
  shot('notice-1440', notice('Removed from saved.', action: 'Undo'),
      size: const Size(1440, 900));
  shot(
      'notice-320-text2',
      notice('That did not save. Nothing was changed.',
          action: 'Try again', tone: KubusSnackBarTone.error),
      size: const Size(320, 700),
      scale: 2);

  shot(
      'dialog-one-action-390',
      dialog(
          title: 'Report sent',
          content: short,
          actions: (_) => [
                FilledButton(onPressed: () {}, child: const Text('Done')),
              ]));
  shot('dialog-two-actions-390',
      dialog(title: 'Save changes?', content: short, actions: two));
  shot('dialog-two-actions-390-dark',
      dialog(title: 'Save changes?', content: short, actions: two),
      brightness: Brightness.dark);
  shot(
      'dialog-three-actions-390',
      dialog(
          title: 'Leave without saving?',
          content: short,
          actions: (_) => [
                TextButton(onPressed: () {}, child: const Text('Cancel')),
                TextButton(
                    onPressed: () {}, child: const Text('Discard draft')),
                FilledButton(onPressed: () {}, child: const Text('Save draft')),
              ]));
  shot(
      'dialog-long-390',
      dialog(
          title: 'Terms of the invitation',
          content: (_) => Text(List.filled(40,
                  'The work stays yours and you can withdraw it at any time. ')
              .join()),
          actions: two));
  shot(
      'dialog-textfield-keyboard-390',
      dialog(
          title: 'Name the collection',
          content: (_) => const TextField(
              autofocus: true, decoration: InputDecoration(labelText: 'Name')),
          actions: two),
      keyboard: 300);
  shot(
      'dialog-destructive-390',
      dialog(
          title: 'Delete this post?',
          icon: const Icon(Icons.delete_outline),
          content: (_) => const Text('The post and its comments are removed.'),
          actions: (ctx) => [
                TextButton(onPressed: () {}, child: const Text('Cancel')),
                ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: KubusColorRoles.of(ctx).destructive,
                        foregroundColor: KubusFamilyColors.of(ctx).ground),
                    onPressed: () {},
                    child: const Text('Delete post')),
              ]));
  shot(
      'dialog-busy-390',
      dialog(
          title: 'Saving',
          content: (_) => const Text('This takes a moment.'),
          actions: (_) => const [
                TextButton(onPressed: null, child: Text('Cancel')),
                FilledButton(onPressed: null, child: Text('Saving…')),
              ]));
  shot(
      'dialog-320-text2',
      dialog(
          title: 'Leave without saving?',
          content: short,
          scale: 2,
          actions: two),
      size: const Size(320, 640),
      scale: 2);
  shot('dialog-1440',
      dialog(title: 'Save changes?', content: short, actions: two),
      size: const Size(1440, 900));
  shot('dialog-1440-dark',
      dialog(title: 'Save changes?', content: short, actions: two),
      size: const Size(1440, 900), brightness: Brightness.dark);
  const sl = Locale('sl');
  List<Widget> slovene(BuildContext context) => [
        TextButton(onPressed: () {}, child: const Text('Prekliči')),
        FilledButton(onPressed: () {}, child: const Text('Shrani')),
      ];
  shot(
      'notice-error-action-390-sl',
      notice('Ni shranjeno, ker trenutno ni povezave.',
          action: 'Poskusi znova', tone: KubusSnackBarTone.error),
      island: true,
      locale: sl);
  shot('notice-1440-dark-sl', notice('Odstranjeno.', action: 'Razveljavi'),
      size: const Size(1440, 900), brightness: Brightness.dark, locale: sl);
  shot(
      'notice-320-text2-sl',
      notice('Ni shranjeno. Nič se ni spremenilo.',
          action: 'Poskusi znova', tone: KubusSnackBarTone.error),
      size: const Size(320, 700),
      scale: 2,
      locale: sl);
  shot(
      'dialog-two-actions-390-sl',
      dialog(
          title: 'Shranim spremembe?',
          content: (_) => const Text(
              'Spremembe ostanejo na tem telefonu, dokler ne shraniš.'),
          actions: slovene),
      locale: sl);
  shot(
      'dialog-320-text2-sl',
      dialog(
          title: 'Zapustiš brez shranjevanja?',
          content: (_) => const Text('Spremembe se bodo izgubile.'),
          scale: 2,
          actions: slovene),
      size: const Size(320, 640),
      scale: 2,
      locale: sl);
  shot(
      'dialog-1440-dark-sl',
      dialog(
          title: 'Shranim spremembe?',
          content: (_) => const Text(
              'Spremembe ostanejo na tem telefonu, dokler ne shraniš.'),
          actions: slovene),
      size: const Size(1440, 900),
      brightness: Brightness.dark,
      locale: sl);

  Future<void> settings(BuildContext context) async {
    showSettingsConfirmation<void>(
      context,
      (_) => SettingsConfirmation(
        title: 'Delete this post?',
        body: 'The post and its comments are removed.',
        confirm: 'Delete post',
        icon: KubusGlyph.trash,
        account: false,
        onConfirm: () {},
      ),
    );
  }

  shot('model-settings-confirmation-390', settings);
  shot('model-settings-confirmation-1440', settings,
      size: const Size(1440, 900));
}
