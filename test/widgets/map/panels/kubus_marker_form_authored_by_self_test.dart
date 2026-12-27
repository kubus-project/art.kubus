import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/utils/map_marker_subject_loader.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/map/panels/kubus_create_marker_panel.dart';
import 'package:art_kubus/widgets/map/panels/marker_composer.dart';
import 'package:art_kubus/widgets/map/panels/kubus_marker_form_content.dart';
import 'package:art_kubus/widgets/map_marker_dialog.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import '../../../support/account_session_fixture.dart';

/// "I am the creator" on the street-art marker form, mirroring the artwork
/// create and edit forms: the box fills the artist field with the signed-in
/// profile name, makes it read-only, and only then does the result carry the
/// bare `authoredBySelf` flag.
const _profileId = '8c03b35a-a4d6-4c08-95fc-503c879fbc45';

final _l10n = AppLocalizationsEn();

ProfileProvider _signedIn({String displayName = 'Damjan Stevovic'}) =>
    ProfileProvider()
      ..setCurrentUser(
        UserProfile(
          id: _profileId,
          userId: _profileId,
          // Walletless: the declaration speaks for the account, not a wallet.
          walletAddress: '',
          username: 'damjan_stevovic',
          displayName: displayName,
          bio: '',
          avatar: '',
          createdAt: DateTime(2020),
          updatedAt: DateTime(2020),
        ),
      );

/// A decodable 1x1 PNG: the form previews the picked cover.
final Uint8List _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _PickedCover extends FilePicker with MockPlatformInterfaceMixin {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    return FilePickerResult([
      PlatformFile(
        name: 'cover.png',
        size: _onePixelPng.length,
        bytes: _onePixelPng,
      ),
    ]);
  }
}

Future<void> _open(
  WidgetTester tester, {
  required ProfileProvider? profile,
  required List<MapMarkerFormResult> submitted,
  Future<void> Function()? persist,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FilePicker.platform = _PickedCover();

  Widget scope(Widget child) => profile == null
      ? child
      : ChangeNotifierProvider<ProfileProvider>.value(
          value: profile,
          child: child,
        );

  await tester.pumpWidget(
    scope(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: KubusCreateMarkerPanel(
            subjectData: const MarkerSubjectData(
              artworks: [],
              exhibitions: [],
              institutions: [],
              events: [],
              delegates: [],
            ),
            onRefreshSubjects: ({bool force = false}) async => null,
            initialPosition: const LatLng(46.05, 14.5),
            initialSubjectType: MarkerSubjectType.streetArt,
            allowedSubjectTypes: const {MarkerSubjectType.streetArt},
            onSubmit: (result) async {
              submitted.add(result);
              await persist?.call();
            },
            onCancel: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

/// The field framed by [label] (the label is a separate frame text, not an
/// input decoration).
Finder _field(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (widget) => widget is MarkerFieldFrame && widget.label == label,
      ),
      matching: find.byType(TextFormField),
    );

Future<void> _fillRequired(WidgetTester tester) async {
  await tester.enterText(_field(_l10n.commonTitle), 'Fox');
  await tester.enterText(
    _field(_l10n.communityArtFeedAboutButton),
    'A fox painted on the river wall.',
  );
  await tester.enterText(
    _field(_l10n.mapMarkerDialogImageAuthorLabel),
    'Photographer',
  );
  await tester.enterText(
    _field(_l10n.mapMarkerDialogImageLicenseLabel),
    'CC BY 4.0',
  );
  await tester.ensureVisible(find.text(_l10n.mapMarkerDialogUploadCover));
  await tester.tap(find.text(_l10n.mapMarkerDialogUploadCover));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _submit(WidgetTester tester) async {
  final button = find.text(_l10n.mapMarkerAdd);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump(const Duration(milliseconds: 100));
}

Finder get _toggle => find.text(_l10n.artworkAuthoredBySelfLabel);

bool _checked(WidgetTester tester) =>
    tester.widget<KubusCheckSquare>(find.byType(KubusCheckSquare)).value;

bool _artistReadOnly(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: _field(_l10n.mapMarkerDialogArtistNameLabel),
        matching: find.byType(TextField),
      ),
    )
    .readOnly;

void main() {
  KubusPressable createAction(WidgetTester tester) =>
      tester.widget<KubusPressable>(find.ancestor(
        of: find.text(_l10n.mapMarkerAdd),
        matching: find.byType(KubusPressable),
      ));

  Future<void> ready(WidgetTester tester, List<MapMarkerFormResult> requests,
      Future<void> Function() persist) async {
    await _open(tester,
        profile: _signedIn(), submitted: requests, persist: persist);
    await _fillRequired(tester);
    await tester.enterText(
        _field(_l10n.mapMarkerDialogArtistNameLabel), 'Somebody else');
    await tester.ensureVisible(find.text(_l10n.mapMarkerAdd));
  }

  testWidgets('two taps during persistence create just one marker',
      (tester) async {
    final requests = <MapMarkerFormResult>[];
    final pending = Completer<void>();
    await ready(tester, requests, () => pending.future);
    final add = find.text(_l10n.mapMarkerAdd);
    // Both taps can reach the same callback before the next build.
    await tester.tap(add);
    await tester.tap(add);
    await tester.pump();
    expect(requests, hasLength(1));
    expect(createAction(tester).onPressed, isNull);
    pending.complete();
    await tester.pump();
  });

  testWidgets('a failed create enables retry with the same draft',
      (tester) async {
    final requests = <MapMarkerFormResult>[];
    final result = Completer<bool>();
    await ready(tester, requests, () async {
      // The desktop handler handles a false result and leaves the form open.
      if (!await result.future) return;
      fail('Unexpected success');
    });
    await _submit(tester);
    expect(createAction(tester).onPressed, isNull);
    result.complete(false);
    await tester.pumpAndSettle();
    expect(createAction(tester).onPressed, isNotNull);
    await _submit(tester);
    expect(requests, hasLength(2));
    expect(requests.last.title, requests.first.title);
    expect(requests.last.coverImageBytes, requests.first.coverImageBytes);
  });

  testWidgets('phone create stays disabled while the sheet closes',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FilePicker.platform = _PickedCover();
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(),
    ));
    final result = MapMarkerDialog.show(
      context: tester.element(find.byType(Scaffold)),
      subjectData: const MarkerSubjectData(
          artworks: [],
          exhibitions: [],
          institutions: [],
          events: [],
          delegates: []),
      onRefreshSubjects: ({bool force = false}) async => null,
      initialPosition: const LatLng(46.05, 14.5),
      initialSubjectType: MarkerSubjectType.streetArt,
      allowedSubjectTypes: const {MarkerSubjectType.streetArt},
    );
    await tester.pumpAndSettle();
    await _fillRequired(tester);
    await tester.enterText(
        _field(_l10n.mapMarkerDialogArtistNameLabel), 'Somebody else');
    await _submit(tester);
    expect(createAction(tester).onPressed, isNull);
    await tester.pumpAndSettle();
    expect((await result)?.title, 'Fox');
    expect(find.byType(MapMarkerDialog), findsNothing);
  });

  testWidgets('a refused final signature keeps the phone form and its draft',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FilePicker.platform = _PickedCover();
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(),
    ));
    var signatureChecks = 0;
    unawaited(MapMarkerDialog.show(
      context: tester.element(find.byType(Scaffold)),
      subjectData: const MarkerSubjectData(
        artworks: [],
        exhibitions: [],
        institutions: [],
        events: [],
        delegates: [],
      ),
      onRefreshSubjects: ({bool force = false}) async => null,
      initialPosition: const LatLng(46.05, 14.5),
      initialSubjectType: MarkerSubjectType.streetArt,
      allowedSubjectTypes: const {MarkerSubjectType.streetArt},
      beforeSubmit: () async {
        signatureChecks++;
        return false;
      },
    ));
    await tester.pumpAndSettle();
    await _fillRequired(tester);
    await tester.enterText(
        _field(_l10n.mapMarkerDialogArtistNameLabel), 'Somebody else');
    await _submit(tester);
    await tester.pumpAndSettle();

    expect(signatureChecks, 1);
    expect(find.byType(MapMarkerDialog), findsOneWidget);
    expect(
      tester.widget<TextFormField>(_field(_l10n.commonTitle)).controller!.text,
      'Fox',
    );
    expect(
      tester
          .widget<TextFormField>(_field(_l10n.mapMarkerDialogArtistNameLabel))
          .controller!
          .text,
      'Somebody else',
    );
  });

  testWidgets('the four rows and radius reach the marker result',
      (tester) async {
    final submitted = <MapMarkerFormResult>[];
    await _open(tester, profile: _signedIn(), submitted: submitted);
    await _fillRequired(tester);
    for (final label in [
      _l10n.commonDistanceM(30),
      _l10n.manageMarkersPublishedToggleTitle,
      _l10n.commonPublic,
      _l10n.mapMarkerCommunityAdd,
      _l10n.mapMarkerNeedsYou
    ]) {
      final control = find.text(label);
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pump();
    }
    final add = find.text(_l10n.mapMarkerAdd);
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pump();
    final result = submitted.single;
    expect(result.activationRadius, 30);
    expect(result.isActive, isFalse);
    expect(result.isCommunity, isFalse);
    expect(result.isPublic, isFalse);
    expect(result.requiresProximity, isFalse);
  });
  for (final width in [320.0, 390.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('marker editor scrolls at $width × $scale with keyboard',
          (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
                data: MediaQueryData(
                    size: Size(width, 844),
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true,
                    viewInsets: const EdgeInsets.only(bottom: 310)),
                child: Scaffold(
                    body: KubusMarkerFormContent(
                        subjectData: const MarkerSubjectData(
                            artworks: [],
                            exhibitions: [],
                            institutions: [],
                            events: [],
                            delegates: []),
                        onRefreshSubjects: ({bool force = false}) async => null,
                        initialPosition: const LatLng(46, 14),
                        initialSubjectType: MarkerSubjectType.streetArt,
                        allowedSubjectTypes: MarkerSubjectType.values.toSet(),
                        onSubmit: (_) async {},
                        onCancel: () {})))));
        await tester.pumpAndSettle();
        expect(find.text(_l10n.mapMarkerHere), findsOneWidget);
        expect(tester.takeException(), isNull);
        final button = find.text(_l10n.mapMarkerAdd);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(button).dy, lessThanOrEqualTo(535));
        await tester.tap(button);
        await tester.pump();
        expect(find.text(_l10n.mapMarkerDialogEnterTitleError), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // A signed-in surface has a live session behind its held profile.
  setUp(() => AccountSessionFixture.start(accountId: _profileId));
  tearDown(AccountSessionFixture.end);

  testWidgets('ticking fills the artist field, locks it and sends the flag',
      (tester) async {
    final submitted = <MapMarkerFormResult>[];
    await _open(tester, profile: _signedIn(), submitted: submitted);

    expect(_checked(tester), isFalse);
    expect(_artistReadOnly(tester), isFalse);

    await tester.ensureVisible(_toggle);
    await tester.tap(_toggle);
    await tester.pump();

    expect(_checked(tester), isTrue);
    expect(_artistReadOnly(tester), isTrue);
    expect(find.text('Damjan Stevovic'), findsOneWidget);

    await _fillRequired(tester);
    await _submit(tester);

    expect(submitted, hasLength(1));
    expect(submitted.single.authoredBySelf, isTrue);
    expect(submitted.single.artistName, 'Damjan Stevovic');
    expect(submitted.single.subjectType, MarkerSubjectType.streetArt);
  });

  testWidgets('unticking makes the field editable and drops the flag',
      (tester) async {
    final submitted = <MapMarkerFormResult>[];
    await _open(tester, profile: _signedIn(), submitted: submitted);

    await tester.ensureVisible(_toggle);
    await tester.tap(_toggle);
    await tester.pump();
    await tester.tap(_toggle);
    await tester.pump();

    expect(_checked(tester), isFalse);
    expect(_artistReadOnly(tester), isFalse);

    await _fillRequired(tester);
    await _submit(tester);

    expect(submitted, hasLength(1));
    expect(submitted.single.authoredBySelf, isFalse);
  });

  testWidgets('an untouched box sends no declaration', (tester) async {
    final submitted = <MapMarkerFormResult>[];
    await _open(tester, profile: _signedIn(), submitted: submitted);

    await _fillRequired(tester);
    await tester.enterText(
      _field(_l10n.mapMarkerDialogArtistNameLabel),
      'Somebody else',
    );
    await _submit(tester);

    expect(submitted.single.authoredBySelf, isFalse);
    expect(submitted.single.artistName, 'Somebody else');
  });

  testWidgets('a guest or a profile without a name cannot tick it',
      (tester) async {
    for (final profile in <ProfileProvider?>[
      null,
      _signedIn(displayName: ' '),
    ]) {
      final submitted = <MapMarkerFormResult>[];
      await _open(tester, profile: profile, submitted: submitted);

      await tester.ensureVisible(_toggle);
      await tester.tap(_toggle);
      await tester.pump();

      expect(_checked(tester), isFalse);
      expect(_artistReadOnly(tester), isFalse);
      expect(find.text(_l10n.artworkAuthoredBySelfUnavailable), findsOneWidget);

      await _fillRequired(tester);
      await _submit(tester);
      expect(submitted.single.authoredBySelf, isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
