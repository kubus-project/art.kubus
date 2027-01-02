import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/map_marker_subject.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/utils/map_marker_subject_loader.dart';
import 'package:art_kubus/widgets/common/kubus_check_square.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'package:art_kubus/widgets/common/kubus_pressable.dart';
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

class _CancelledCover extends FilePicker with MockPlatformInterfaceMixin {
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
  }) async =>
      null;
}

Future<void> _open(
  WidgetTester tester, {
  required ProfileProvider? profile,
  required List<MapMarkerFormResult> submitted,
  Future<void> Function()? persist,
  String? nearbyRecordTitle,
  VoidCallback? onOpenNearbyRecord,
  MarkerFormLeave? leave,
  VoidCallback? onCancel,
  bool allowManualPosition = false,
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
          body: KubusMarkerFormContent(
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
            allowManualPosition: allowManualPosition,
            nearbyRecordTitle: nearbyRecordTitle,
            onOpenNearbyRecord: onOpenNearbyRecord,
            onSubmit: (result) async {
              submitted.add(result);
              await persist?.call();
            },
            onCancel: onCancel ?? () {},
            leave: leave,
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

bool _checked(WidgetTester tester) => tester
    .widget<KubusCheckSquare>(find.descendant(
        of: find.ancestor(of: _toggle, matching: find.byType(Row)).first,
        matching: find.byType(KubusCheckSquare)))
    .value;

bool _artistReadOnly(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: _field(_l10n.mapMarkerDialogArtistNameLabel),
        matching: find.byType(TextField),
      ),
    )
    .readOnly;

void main() {
  testWidgets('a typed place takes a comma, and NaN is no place',
      (tester) async {
    final submitted = <MapMarkerFormResult>[];
    await _open(tester,
        profile: null, submitted: submitted, allowManualPosition: true);
    await _fillRequired(tester);
    await tester.ensureVisible(find.text(_l10n.commonDetails));
    await tester.tap(find.text(_l10n.commonDetails));
    await tester.pumpAndSettle();
    final latitude = _field(_l10n.mapMarkerDialogLatitudeLabel);
    await tester.enterText(latitude, 'NaN');
    await _submit(tester);
    expect(submitted, isEmpty);
    expect(find.text(_l10n.mapMarkerDialogValidLatitudeError), findsOneWidget);
    await tester.enterText(latitude, '46,06');
    await _submit(tester);
    expect(submitted.single.positionOverride, const LatLng(46.06, 14.5));
  });

  testWidgets('cancelling the cover picker is silent', (tester) async {
    await _open(tester, profile: null, submitted: []);
    FilePicker.platform = _CancelledCover();
    await tester.ensureVisible(find.text(_l10n.mapMarkerDialogUploadCover));
    await tester.tap(find.text(_l10n.mapMarkerDialogUploadCover));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text(_l10n.commonActionFailedToast), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop create form keeps adding and offers the nearby record',
      (tester) async {
    var opens = 0;
    await _open(
      tester,
      profile: null,
      submitted: [],
      nearbyRecordTitle: 'Gallery by the river',
      onOpenNearbyRecord: () => opens++,
    );

    final l10n =
        AppLocalizations.of(tester.element(find.byType(MarkerComposer)))!;
    final offer = l10n.mapMarkerNearbyExisting('Gallery by the river');
    expect(find.text(offer), findsOneWidget);
    expect(find.text(l10n.mapMarkerAdd), findsOneWidget);
    await tester.tap(find.text(offer));
    await tester.pumpAndSettle();
    expect(opens, 1);
  });

  testWidgets('the nearby record asks before it takes what was written',
      (tester) async {
    var opens = 0;
    await _open(
      tester,
      profile: null,
      submitted: [],
      nearbyRecordTitle: 'Gallery by the river',
      onOpenNearbyRecord: () => opens++,
    );
    final l10n =
        AppLocalizations.of(tester.element(find.byType(MarkerComposer)))!;
    final offer =
        find.text(l10n.mapMarkerNearbyExisting('Gallery by the river'));
    await tester.enterText(find.byType(TextFormField).first, 'My own words');
    await tester.pumpAndSettle();
    await tester.tap(offer);
    await tester.pumpAndSettle();
    expect(opens, 0);
    await tester.tap(find.text(l10n.creatorKeepEditing));
    await tester.pumpAndSettle();
    expect(opens, 0);
    expect(find.text('My own words'), findsWidgets);
    await tester.tap(offer);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.creatorLeave));
    await tester.pumpAndSettle();
    expect(opens, 1);
  });

  testWidgets(
      'a nearby record is a quiet, tappable offer within the place form',
      (tester) async {
    final title = TextEditingController();
    final description = TextEditingController();
    final category = TextEditingController();
    final radius = TextEditingController(text: '50');
    addTearDown(title.dispose);
    addTearDown(description.dispose);
    addTearDown(category.dispose);
    addTearDown(radius.dispose);
    var opens = 0;

    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MarkerComposer(
          formKey: GlobalKey<FormState>(),
          subject: MarkerSubjectType.misc,
          types: const <MarkerSubjectType>{MarkerSubjectType.misc},
          changeSubject: (_) {},
          layer: ArtMarkerType.other,
          layers: const <ArtMarkerType>{ArtMarkerType.other},
          changeLayer: (_) {},
          title: title,
          description: description,
          category: category,
          link: const SizedBox.shrink(),
          placement: const SizedBox(height: 144),
          coordinates: '46.05, 14.50',
          radius: radius,
          flags: const [],
          submit: () {},
          submitLabel: 'Add',
          nearbyRecordTitle: 'Gallery by the river',
          onOpenNearbyRecord: () => opens++,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final l10n =
        AppLocalizations.of(tester.element(find.byType(MarkerComposer)))!;
    final offer = l10n.mapMarkerNearbyExisting('Gallery by the river');
    expect(find.text(offer), findsOneWidget);
    await tester.ensureVisible(find.text(offer));
    await tester.pumpAndSettle();
    await tester.tap(find.text(offer));
    expect(opens, 1);
  });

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

  testWidgets('the panel asks on its close and on the holder\'s Back',
      (tester) async {
    final leave = MarkerFormLeave();
    var closed = 0;
    await _open(tester,
        profile: null, submitted: [], leave: leave, onCancel: () => closed++);
    // Nothing written: nothing asked.
    expect(await leave.mayLeave(), isTrue);

    final fields = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .map((field) => field.controller!)
        .toList();
    expect(fields, isNotEmpty);
    // A changed category alone counts, and so does every other field.
    for (final field in fields) {
      final before = field.text;
      field.text = '${before}1';
      final answer = leave.mayLeave();
      await tester.pumpAndSettle();
      expect(find.text(_l10n.creatorLeaveTitle), findsOneWidget);
      await tester.tap(find.text(_l10n.creatorKeepEditing));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
      field.text = before;
    }
    expect(await leave.mayLeave(), isTrue);

    fields.first.text = 'My own words';
    // Asked twice, one question and one answer.
    final answers = [leave.mayLeave(), leave.mayLeave()];
    await tester.pumpAndSettle();
    expect(find.text(_l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(_l10n.creatorLeave));
    await tester.pumpAndSettle();
    expect(await Future.wait(answers), [true, true]);

    await tester.tap(find.byTooltip(_l10n.commonClose));
    await tester.pumpAndSettle();
    expect(closed, 0);
    await tester.tap(find.text(_l10n.creatorLeave));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('another subject keeps what was written and fills the rest',
      (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final leave = MarkerFormLeave();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: KubusMarkerFormContent(
          subjectData: const MarkerSubjectData(
              artworks: [],
              exhibitions: [],
              institutions: [],
              events: [],
              delegates: []),
          onRefreshSubjects: ({bool force = false}) async => null,
          initialPosition: const LatLng(46.05, 14.5),
          initialSubjectType: MarkerSubjectType.streetArt,
          allowedSubjectTypes: const {
            MarkerSubjectType.streetArt,
            MarkerSubjectType.misc,
          },
          onSubmit: (_) async {},
          onCancel: () {},
          leave: leave,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    TextEditingController category() =>
        tester.widget<MarkerComposer>(find.byType(MarkerComposer)).category;
    void choose(MarkerSubjectType type) => tester
        .widget<MarkerComposer>(find.byType(MarkerComposer))
        .changeSubject(type);

    expect(category().text, MarkerSubjectType.streetArt.label);
    choose(MarkerSubjectType.misc);
    await tester.pump();
    expect(category().text, MarkerSubjectType.misc.label);
    // Written by hand, even where it reads like another kind's own name.
    category().text = MarkerSubjectType.misc.label;
    choose(MarkerSubjectType.streetArt);
    await tester.pump();
    expect(category().text, MarkerSubjectType.streetArt.label);
    category().text = MarkerSubjectType.misc.label;
    choose(MarkerSubjectType.misc);
    choose(MarkerSubjectType.streetArt);
    await tester.pump();
    expect(category().text, MarkerSubjectType.misc.label);
    choose(MarkerSubjectType.misc);
    await tester.pump();
    category().text = 'Paste-up';
    await tester.enterText(_field(_l10n.commonTitle), 'My own words');
    choose(MarkerSubjectType.streetArt);
    await tester.pump();
    expect(category().text, 'Paste-up');
    expect(find.text('My own words'), findsWidgets);
  });

  testWidgets('the panel holds the desktop layout while something is written',
      (tester) async {
    await _open(tester, profile: null, submitted: []);
    expect(CreatorUnsavedGuard.isHolding, isFalse);
    await tester.enterText(_field(_l10n.commonTitle), 'Fox');
    await tester.pump();
    expect(CreatorUnsavedGuard.isHolding, isTrue);
    // Another place of the shell loses nothing, so its route is not blocked.
    final route = ModalRoute.of(tester.element(find.byType(MarkerComposer)));
    expect(CreatorUnsavedGuard.blocks(route), isFalse);
    expect(route!.popDisposition, isNot(RoutePopDisposition.doNotPop));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(CreatorUnsavedGuard.isHolding, isFalse);
  });

  testWidgets('a failed write keeps the phone sheet and says why on it',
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
    var writes = 0;
    var write = Completer<bool?>();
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
      persist: (form, notices) async {
        writes++;
        final saved = await write.future;
        if (saved != true) {
          notices.showKubusSnackBar(const SnackBar(content: Text('No line.')));
        }
        return saved;
      },
    );
    await tester.pumpAndSettle();
    await _fillRequired(tester);
    await tester.enterText(
        _field(_l10n.mapMarkerDialogArtistNameLabel), 'Somebody else');
    await _submit(tester);
    // While it is being written nothing in the form changes.
    expect(writes, 1);
    expect(tester.testTextInput.hasAnyClients, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(_l10n.creatorStillSaving), findsOneWidget);
    write.complete(false);
    await tester.pumpAndSettle();
    final sheet = find.byType(MapMarkerDialog);
    expect(sheet, findsOneWidget);
    expect(find.text('No line.').hitTestable(), findsOneWidget);
    expect(find.text('Fox'), findsWidgets);
    write = Completer<bool?>()..complete(true);
    await _submit(tester);
    await tester.pumpAndSettle();
    expect(writes, 2);
    expect(sheet, findsNothing);
    expect((await result)?.title, 'Fox');
  });

  testWidgets('the phone sheet asks before Back or its close takes the words',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(),
    ));
    void show() => unawaited(MapMarkerDialog.show(
          context: tester.element(find.byType(Scaffold).first),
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
        ));
    final sheet = find.byType(MapMarkerDialog);

    // Untouched, it just goes.
    show();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);

    show();
    await tester.pumpAndSettle();
    await tester.enterText(_field(_l10n.commonTitle), 'Fox');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(_l10n.creatorLeaveTitle), findsOneWidget);
    await tester.tap(find.text(_l10n.creatorKeepEditing));
    await tester.pumpAndSettle();
    expect(sheet, findsOneWidget);
    expect(find.text('Fox'), findsWidgets);
    await tester.tap(find.byTooltip(_l10n.commonClose));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.creatorLeave));
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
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
      beforeSubmit: (_) async {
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
