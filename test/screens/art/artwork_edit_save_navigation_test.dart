import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/app_refresh_provider.dart';
import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/art/artwork_edit_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/widgets/creator/flat/creator_fields.dart';
import 'package:art_kubus/widgets/creator/flat/creator_frame.dart';
import 'package:art_kubus/widgets/creator/flat/unsaved_guard.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/models/collab_member.dart';
import '../../support/account_session_fixture.dart';
import '../../support/product_v5_qa_fixtures.dart';

/// Pressing Save on an existing artwork must leave the app usable.
///
/// The desktop editor is pushed into the shell's own screen stack
/// (`DesktopShellScope.pushScreen`), which is not a Navigator route. Closing it
/// with `Navigator.of(context).pop()` instead pops the route that hosts the
/// whole shell, so a successful save blanked the app (the owner-reported black
/// screen on dev.kubus.site). These tests press the real Save button and assert
/// on what is left on screen, in the shell stack and on the Navigator.

const _artworkId = 'artwork-1';
const _wallet = '0xabc';

Artwork _artwork({
  String title = 'Original title',
  LatLng position = const LatLng(46.05, 14.5),
  String wallet = _wallet,
}) =>
    Artwork(
      id: _artworkId,
      walletAddress: wallet,
      title: title,
      artist: 'Artist',
      description: 'Original description',
      position: position,
      rewards: 0,
      createdAt: DateTime(2026, 1, 1),
    );

/// A deterministic [ArtworkBackendApi]. Every behaviour is a closure so each
/// test states exactly what the backend does.
class _FakeApi implements ArtworkBackendApi {
  final List<Map<String, dynamic>> putBodies = <Map<String, dynamic>>[];
  int getCalls = 0;

  FutureOr<Artwork?> Function(Map<String, dynamic> updates)? onUpdate;
  FutureOr<Artwork> Function()? onGet;

  @override
  Future<Artwork?> updateArtwork(
    String artworkId,
    Map<String, dynamic> updates,
  ) async {
    putBodies.add(Map<String, dynamic>.from(updates));
    final handler = onUpdate;
    if (handler == null) throw StateError('onUpdate not set');
    return handler(updates);
  }

  @override
  Future<Artwork> getArtwork(String artworkId) async {
    getCalls += 1;
    final handler = onGet;
    if (handler == null) throw StateError('onGet not set');
    return handler();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
        '${invocation.memberName} is not used by the save flow',
      );
}

/// The same, with the current-record read a private work needs.
class _ReadingApi extends _FakeApi implements ArtworkCurrentMediaApi {
  @override
  Future<ArtworkCurrentMediaDetail> getArtworkCurrentMediaDetail(
    String identifier, {
    bool includeAuth = true,
  }) async =>
      ArtworkCurrentMediaDetail(
        artwork: await getArtwork(identifier),
        publicMediaAllowed: true,
      );
}

class _Refresh extends AppRefreshProvider {
  int portfolioTriggers = 0;

  @override
  void triggerPortfolio() {
    portfolioTriggers += 1;
    super.triggerPortfolio();
  }
}

/// The signed-in account is in the work's team, known by its account only.
class _Team extends QaFixtureCollabApi {
  _Team(this.role);

  final String role;

  @override
  Future<List<CollabMember>> listCollaborators(
          String entityType, String entityId) async =>
      [CollabMember(userId: 'user-1', role: role)];
}

class _Rig {
  _Rig({_FakeApi? api, QaFixtureCollabApi? team})
      : api = api ?? _FakeApi(),
        team = team ?? QaFixtureCollabApi() {
    artworks = ArtworkProvider(backendApi: this.api)
      ..addOrUpdateArtwork(_artwork());
    profile = ProfileProvider();
    ownerIsHere();
  }

  /// The signed-in owner's profile has loaded, as after every sign-in.
  void ownerIsHere() => profile.setCurrentUser(
        UserProfile(
          id: 'user-1',
          walletAddress: _wallet,
          username: 'user',
          displayName: 'User',
          bio: '',
          avatar: '',
          createdAt: DateTime(2020, 1, 1),
          updatedAt: DateTime(2020, 1, 1),
        ),
      );

  final _FakeApi api;
  final QaFixtureCollabApi team;
  final refresh = _Refresh();

  /// The collaboration sidebar's role dropdown overflows by a few pixels under
  /// the test-only Ahem font. That is a font-metrics artefact unrelated to
  /// saving, so it is the one layout error this rig lets through; every other
  /// framework error still fails the test.
  void tolerateCollabDropdownOverflow() {
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.toString();
      if (text.contains('RenderFlex overflowed') &&
          text.contains('inviteRole')) {
        return;
      }
      previous?.call(details);
    };
    addTearDown(() => FlutterError.onError = previous);
  }

  late final ArtworkProvider artworks;
  late final ProfileProvider profile;

  Widget app(Widget home) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
        ChangeNotifierProvider<ArtworkProvider>.value(value: artworks),
        ChangeNotifierProvider<ProfileProvider>.value(value: profile),
        ChangeNotifierProvider<AppRefreshProvider>.value(value: refresh),
        // The panel beside the work reads its team; most works have none.
        ChangeNotifierProvider<CollabProvider>(
            create: (_) => CollabProvider(api: team)),
        ChangeNotifierProvider<NotificationProvider>(
            create: (_) => NotificationProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );
  }
}

/// Hands the editor one picked file. The upload that follows goes to the real
/// [BackendApiService], which under the test binding answers every request
/// with HTTP 400: a deterministic upload failure with no network.
final Uint8List _onePixelPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _PickedFile extends FilePicker with MockPlatformInterfaceMixin {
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
        name: type == FileType.image ? 'picked.png' : 'picked.glb',
        size: _onePixelPng.length,
        // A decodable image: the editor previews the picked cover.
        bytes: _onePixelPng,
      ),
    ]);
  }
}

/// A picker the person has not answered yet.
class _HeldPicker extends FilePicker with MockPlatformInterfaceMixin {
  final answer = Completer<FilePickerResult?>();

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
  }) =>
      answer.future;
}

/// Mirrors the contract of `_DesktopShellState`: screens pushed through the
/// scope live in an in-shell stack, the shell itself is a single Navigator
/// route, and its `PopScope` only intercepts *system* back, never a
/// programmatic `Navigator.pop`.
class _ShellHost extends StatefulWidget {
  const _ShellHost({required this.seed});

  /// Screens already in the stack when the host first builds, bottom first.
  final List<Widget> seed;

  @override
  State<_ShellHost> createState() => _ShellHostState();
}

class _ShellHostState extends State<_ShellHost> {
  late final List<Widget> stack = List<Widget>.of(widget.seed);

  void push(Widget screen) => setState(() => stack.add(screen));

  void pop() {
    if (stack.isEmpty) return;
    setState(() => stack.removeLast());
  }

  /// Test seam: drop the top screen the way a user navigating away would.
  void removeTop() => pop();

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: stack.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) pop();
      },
      child: DesktopShellScope(
        pushScreen: push,
        popScreen: pop,
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: stack.isNotEmpty,
        child: Scaffold(
          key: const ValueKey<String>('shell-scaffold'),
          body: stack.isEmpty
              ? const Center(child: Text('PORTFOLIO'))
              : stack.last,
        ),
      ),
    );
  }
}

/// Root route 'ROOT' -> pushes the shell host, like the app's home route.
class _Base extends StatelessWidget {
  const _Base({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => child),
          ),
          child: const Text('OPEN'),
        ),
      ),
    );
  }
}

/// An upload that fails the way the real one does after its retries.
Future<Map<String, dynamic>> _failingUpload({
  required List<int> fileBytes,
  required String fileName,
  required String fileType,
  Map<String, String>? metadata,
}) async {
  throw _http(503);
}

const _workspaceEditor = ArtworkEditScreen(
  artworkId: _artworkId,
  chrome: ArtworkEditChrome.workspace,
  uploadFile: _failingUpload,
);

/// The editor keeps a few ambient animations alive, so `pumpAndSettle` never
/// settles; a bounded run of frames is enough for every transition here.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _openWorkspaceEditor(
  WidgetTester tester,
  _Rig rig, {
  List<Widget> below = const <Widget>[],
  ArtworkEditScreen editor = _workspaceEditor,
}) async {
  rig.tolerateCollabDropdownOverflow();
  await _setSize(tester, const Size(1440, 900));
  await tester.pumpWidget(
    rig.app(
      _Base(
        child: _ShellHost(seed: <Widget>[...below, editor]),
      ),
    ),
  );
  await tester.tap(find.text('OPEN'));
  await _settle(tester);
  expect(find.byType(ArtworkEditScreen), findsOneWidget);
}

/// An editor whose uploads answer when the test says so.
ArtworkEditScreen _heldEditor(List<Completer<Map<String, dynamic>>> uploads) =>
    ArtworkEditScreen(
      artworkId: _artworkId,
      chrome: ArtworkEditChrome.workspace,
      uploadFile: ({
        required List<int> fileBytes,
        required String fileName,
        required String fileType,
        Map<String, String>? metadata,
      }) {
        final upload = Completer<Map<String, dynamic>>();
        uploads.add(upload);
        return upload.future;
      },
    );

Future<void> _pickCoverAndSave(WidgetTester tester) async {
  final uploadCover = find.text('Upload cover');
  await tester.ensureVisible(uploadCover);
  await tester.pump();
  await tester.tap(uploadCover);
  await _settle(tester);
  await tester.ensureVisible(_saveButton);
  await tester.pump();
  await tester.tap(_saveButton);
  await tester.pump();
}

bool _unsaved(WidgetTester tester) =>
    tester.widget<CreatorUnsavedGuard>(find.byType(CreatorUnsavedGuard)).dirty;

Finder get _saveButton => find.widgetWithText(CreatorButton, 'Save');

Finder _field(String label) => find.descendant(
      of: find.byWidgetPredicate(
          (widget) => widget is CreatorTextBox && widget.label == label),
      matching: find.byType(TextField),
    );

String _fieldValue(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

Future<void> _enterField(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, value);
  await tester.pump();
}

Future<void> _editTitle(WidgetTester tester, String value) async {
  final field = find.widgetWithText(TextField, 'Original title');
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, value);
  await tester.pump();
}

_ShellHostState _host(WidgetTester tester) =>
    tester.state<_ShellHostState>(find.byType(_ShellHost));

void main() {
  // A signed-in surface has a live session behind its held profile.
  setUp(
      () => AccountSessionFixture.start(accountId: 'user-1', wallet: _wallet));
  tearDown(AccountSessionFixture.end);

  TestWidgetsFlutterBinding.ensureInitialized();

  group('desktop workspace editor (in-shell stack)', () {
    testWidgets(
        'a confirmed save closes only the editor: the shell stays mounted, '
        'nothing else is popped, Back still works', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'New title');
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      // The PUT carried only the changed field.
      expect(rig.api.putBodies, hasLength(1));
      expect(rig.api.putBodies.single, {'title': 'New title'});

      // No black screen: the shell host is still the visible route.
      expect(find.byType(_ShellHost), findsOneWidget);
      expect(
          find.byKey(const ValueKey<String>('shell-scaffold')), findsOneWidget);
      expect(find.text('PORTFOLIO'), findsOneWidget);
      expect(find.byType(ArtworkEditScreen), findsNothing);
      expect(_host(tester).stack, isEmpty);

      // Provider cache and the portfolio were updated, success was announced.
      expect(rig.artworks.getArtworkById(_artworkId)?.title, 'New title');
      expect(rig.refresh.portfolioTriggers, 1);
      expect(find.text('Saved'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Normal system Back now leaves the shell exactly once, to the base.
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.byType(_ShellHost), findsNothing);
      expect(find.text('OPEN'), findsOneWidget);
    });

    testWidgets(
        'saving from the artwork detail returns to the detail, not to the '
        'portfolio and not to a blank shell', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'New title');
      await _openWorkspaceEditor(
        tester,
        rig,
        below: const <Widget>[Center(child: Text('DETAIL'))],
      );
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(find.byType(_ShellHost), findsOneWidget);
      expect(_host(tester).stack, hasLength(1));
      expect(find.text('DETAIL'), findsOneWidget);
      expect(find.byType(ArtworkEditScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'HTTP 200 acknowledged without an artwork payload and a failed '
        'read-back is a success: cache updated, editor closed', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => null;
      rig.api.onGet = () => throw StateError('read-back unavailable');
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(rig.artworks.getArtworkById(_artworkId)?.title, 'New title');
      expect(find.text('Saved'), findsOneWidget);
      expect(rig.refresh.portfolioTriggers, 1);
      expect(_host(tester).stack, isEmpty);
      expect(find.byType(_ShellHost), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    final l10n = AppLocalizationsEn();
    final failures = <String, ({Object error, String message})>{
      '400': (error: _http(400), message: l10n.artworkEditSaveFailed),
      '401': (
        error: _http(401),
        message: l10n.communityCommentAuthRequiredToast,
      ),
      '403': (
        error: _http(403),
        message: l10n.activationActionUnauthorizedToast,
      ),
      '409': (error: _http(409), message: l10n.artworkEditSaveFailed),
      '429': (error: _http(429), message: l10n.stateRateLimitDescription),
      '500': (error: _http(500), message: l10n.artworkEditSaveFailed),
      'timeout (504)': (
        error: _http(504),
        message: l10n.commonNetworkErrorToast
      ),
      'offline (0)': (error: _http(0), message: l10n.commonNetworkErrorToast),
    };
    for (final entry in failures.entries) {
      testWidgets(
          'a failed write (${entry.key}) keeps the editor and the typed '
          'values, claims nothing and never reads the old record back',
          (tester) async {
        final rig = _Rig();
        rig.api.onUpdate = (updates) => throw entry.value.error;
        // The old record is perfectly readable: the screen used to take that
        // read for proof of a save.
        rig.api.onGet = () => _artwork();
        await _openWorkspaceEditor(tester, rig);
        await _editTitle(tester, 'Edited but unsaved');

        await tester.ensureVisible(_saveButton);
        await tester.pump();
        await tester.tap(_saveButton);
        await _settle(tester);

        expect(find.byType(ArtworkEditScreen), findsOneWidget);
        expect(_host(tester).stack, hasLength(1));
        expect(find.byType(_ShellHost), findsOneWidget);
        expect(find.text('Edited but unsaved'), findsOneWidget);
        expect(find.text('Saved'), findsNothing);
        expect(find.text(entry.value.message), findsOneWidget);
        expect(rig.refresh.portfolioTriggers, 0);
        expect(rig.api.getCalls, 0);
        expect(
          rig.artworks.getArtworkById(_artworkId)?.title,
          'Original title',
        );
        // The button is usable again for a retry.
        expect(tester.widget<CreatorButton>(_saveButton).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'an artwork without a place stays without one when only its title is '
        'saved', (tester) async {
      final rig = _Rig();
      final unplaced = _artwork(position: const LatLng(0, 0));
      rig.artworks.addOrUpdateArtwork(unplaced);
      rig.api.onUpdate = (updates) => _artwork(
            title: 'New title',
            position: const LatLng(0, 0),
          );
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(rig.api.putBodies.single, {'title': 'New title'});
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'saving with no changed fields sends nothing and does not claim a '
        'save', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      await _openWorkspaceEditor(tester, rig);

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(rig.api.putBodies, isEmpty);
      expect(find.text('Saved'), findsNothing);
      expect(
        find.text(AppLocalizationsEn().artworkEditNoChanges),
        findsOneWidget,
      );
      expect(find.byType(_ShellHost), findsOneWidget);
      expect(_host(tester).stack, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a rapid double tap sends one request and closes once',
        (tester) async {
      final rig = _Rig();
      final gate = Completer<Artwork?>();
      rig.api.onUpdate = (updates) => gate.future;
      await _openWorkspaceEditor(
        tester,
        rig,
        below: const <Widget>[Center(child: Text('DETAIL'))],
      );
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await tester.tap(_saveButton, warnIfMissed: false);
      await tester.pump();
      expect(rig.api.putBodies, hasLength(1));

      gate.complete(_artwork(title: 'New title'));
      await _settle(tester);

      expect(rig.api.putBodies, hasLength(1));
      expect(rig.refresh.portfolioTriggers, 1);
      // One close: the editor left, the detail beneath it was not popped too.
      expect(_host(tester).stack, hasLength(1));
      expect(find.text('DETAIL'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a refused coordinate save returns to Place and preserves every typed value',
        (tester) async {
      final rig = _Rig();
      await _openWorkspaceEditor(tester, rig);
      final l10n = AppLocalizationsEn();

      await _enterField(tester, l10n.commonTitle, 'Typed title');
      await _enterField(tester, l10n.commonDescription, 'Typed description');
      await _enterField(tester, l10n.artworkEditArtistLabel, 'Typed artist');
      final placeStep = find.byKey(const Key('creator_step_1'));
      await tester.ensureVisible(placeStep);
      await tester.pump();
      await tester.tap(placeStep);
      await tester.pump();
      await _enterField(
          tester, l10n.exhibitionCreatorLocationLabel, 'Typed place');
      await _enterField(
          tester, l10n.mapMarkerDialogLatitudeLabel, 'not-a-coordinate');
      await _enterField(tester, l10n.mapMarkerDialogLongitudeLabel, '14.5');
      final reviewStep = find.byKey(const Key('creator_step_2'));
      await tester.ensureVisible(reviewStep);
      await tester.pump();
      await tester.tap(reviewStep);
      await tester.pump();
      await _enterField(
          tester, l10n.mapMarkerDialogCategoryLabel, 'Typed category');
      await _enterField(tester, l10n.artworkCreatorTags, 'first, second');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(tester.widget<CreatorFrame>(find.byType(CreatorFrame)).current, 1);
      expect(
          find.text(l10n.artistCreatorInvalidCoordinatesToast), findsOneWidget);
      expect(_fieldValue(tester, l10n.exhibitionCreatorLocationLabel),
          'Typed place');
      expect(_fieldValue(tester, l10n.mapMarkerDialogLatitudeLabel),
          'not-a-coordinate');
      expect(_fieldValue(tester, l10n.mapMarkerDialogLongitudeLabel), '14.5');

      final basicsStep = find.byKey(const Key('creator_step_0'));
      await tester.ensureVisible(basicsStep);
      await tester.pump();
      await tester.tap(basicsStep);
      await tester.pump();
      expect(_fieldValue(tester, l10n.commonTitle), 'Typed title');
      expect(_fieldValue(tester, l10n.commonDescription), 'Typed description');
      expect(_fieldValue(tester, l10n.artworkEditArtistLabel), 'Typed artist');

      await tester.ensureVisible(reviewStep);
      await tester.pump();
      await tester.tap(reviewStep);
      await tester.pump();
      expect(_fieldValue(tester, l10n.mapMarkerDialogCategoryLabel),
          'Typed category');
      expect(_fieldValue(tester, l10n.artworkCreatorTags), 'first, second');
      expect(rig.api.putBodies, isEmpty);
      expect(tester.takeException(), isNull);
    });

    for (final step in [0, 1, 2]) {
      testWidgets(
          'a second Save while the first is running sends once from step ${step + 1}',
          (tester) async {
        final rig = _Rig();
        final gate = Completer<Artwork?>();
        rig.api.onUpdate = (updates) => gate.future;
        await _openWorkspaceEditor(tester, rig);
        await _editTitle(tester, 'New title');
        if (step > 0) {
          final stepButton = find.byKey(Key('creator_step_$step'));
          await tester.ensureVisible(stepButton);
          await tester.pump();
          await tester.tap(stepButton);
          await tester.pump();
        }

        await tester.ensureVisible(_saveButton);
        await tester.pump();
        await tester.tap(_saveButton);
        await tester.tap(_saveButton, warnIfMissed: false);
        await tester.pump();
        expect(rig.api.putBodies, hasLength(1));

        gate.complete(_artwork(title: 'New title'));
        await _settle(tester);
        expect(rig.api.putBodies, hasLength(1));
        expect(rig.refresh.portfolioTriggers, 1);
        expect(_host(tester).stack, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets(
        'leaving the editor while the save is in flight neither throws nor '
        'pops anything else, and the portfolio still learns of the edit',
        (tester) async {
      final rig = _Rig();
      final gate = Completer<Artwork?>();
      rig.api.onUpdate = (updates) => gate.future;
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await tester.pump();
      _host(tester).removeTop(); // the user pressed Back mid-request
      await _settle(tester);
      expect(find.byType(ArtworkEditScreen), findsNothing);

      gate.complete(_artwork(title: 'New title'));
      await _settle(tester);

      expect(find.byType(_ShellHost), findsOneWidget);
      expect(find.text('PORTFOLIO'), findsOneWidget);
      expect(rig.artworks.getArtworkById(_artworkId)?.title, 'New title');
      expect(rig.refresh.portfolioTriggers, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('shell scope without an in-shell stack', () {
    testWidgets(
        'a workspace editor under a shell scope only ever calls popScreen: '
        'the Navigator route that hosts the shell is never popped',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'New title');
      rig.tolerateCollabDropdownOverflow();
      var popScreenCalls = 0;
      await _setSize(tester, const Size(1440, 900));
      await tester.pumpWidget(
        rig.app(
          _Base(
            child: DesktopShellScope(
              pushScreen: (_) {},
              popScreen: () => popScreenCalls += 1,
              navigateToRoute: (_) {},
              openNotifications: () {},
              openFunctionsPanel: (_, {content}) {},
              setFunctionsPanelContent: (_) {},
              closeFunctionsPanel: () {},
              canPop: false,
              child: Scaffold(body: _workspaceEditor),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN'));
      await _settle(tester);
      await _editTitle(tester, 'New title');

      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(popScreenCalls, 1);
      // The hosting route is still on screen: nothing called Navigator.pop.
      expect(find.byType(ArtworkEditScreen), findsOneWidget);
      expect(find.text('OPEN'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('upload failures before the write', () {
    testWidgets('turning AR off keeps hidden fields and omits them on save',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'Edited but unsaved');
      FilePicker.platform = _PickedFile();
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'Edited but unsaved');

      final l10n = AppLocalizationsEn();
      final continueButton = find.text(l10n.commonContinue);
      for (var i = 0; i < 2; i++) {
        await tester.ensureVisible(continueButton);
        await tester.pump();
        await tester.tap(continueButton);
        await tester.pump();
      }

      final arOn = find.text(l10n.commonOn);
      await tester.ensureVisible(arOn);
      await tester.pump();
      await tester.tap(arOn);
      await tester.pump();

      await _enterField(tester, l10n.arDetailScaleLabel, '2.5');
      final selectModel = find.text(l10n.arCreateSelectModelButton);
      await tester.ensureVisible(selectModel);
      await tester.pump();
      await tester.tap(selectModel);
      await tester.pump();
      expect(find.text('picked.glb'), findsOneWidget);

      final arOff = find.text(l10n.commonOff);
      await tester.ensureVisible(arOff);
      await tester.pump();
      await tester.tap(arOff);
      await tester.pump();
      expect(_field(l10n.arDetailScaleLabel), findsNothing);
      expect(find.text(l10n.arDetailModelLabel), findsNothing);

      await tester.ensureVisible(arOn);
      await tester.pump();
      await tester.tap(arOn);
      await tester.pump();
      expect(_fieldValue(tester, l10n.arDetailScaleLabel), '2.5');
      expect(find.text('picked.glb'), findsOneWidget);

      await tester.ensureVisible(arOff);
      await tester.pump();
      await tester.tap(arOff);
      await tester.pump();
      final save = _saveButton;
      await tester.scrollUntilVisible(save, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(save);
      await _settle(tester);

      expect(rig.api.putBodies, hasLength(1));
      expect(rig.api.putBodies.single, {'title': 'Edited but unsaved'});
      expect(rig.refresh.portfolioTriggers, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a cover upload that fails keeps the editor and the typed values and '
        'never issues the PUT', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      FilePicker.platform = _PickedFile();
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'Edited but unsaved');

      final uploadCover = find.text('Upload cover');
      await tester.ensureVisible(uploadCover);
      await tester.pump();
      await tester.tap(uploadCover);
      await _settle(tester);
      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(rig.api.putBodies, isEmpty);
      expect(find.byType(ArtworkEditScreen), findsOneWidget);
      expect(find.byType(_ShellHost), findsOneWidget);
      // It failed at the upload, with a visible error, not at a validation.
      expect(
        find.text(AppLocalizationsEn().artworkEditSaveFailed),
        findsOneWidget,
      );
      expect(find.text('Edited but unsaved'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      expect(rig.refresh.portfolioTriggers, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a cover that finished uploading after another account signed in is '
        'never written', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      FilePicker.platform = _PickedFile();
      final uploads = <Completer<Map<String, dynamic>>>[];
      await _openWorkspaceEditor(tester, rig, editor: _heldEditor(uploads));
      await _pickCoverAndSave(tester);
      expect(uploads, hasLength(1));

      AccountSessionFixture.start(accountId: 'user-2', wallet: '0xdef');
      uploads.single.complete({'uploadedUrl': 'https://files.test/cover.png'});
      await _settle(tester);

      expect(rig.api.putBodies, isEmpty);
      expect(find.text('Saved'), findsNothing);
      expect(rig.refresh.portfolioTriggers, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'another account gets neither the typed words nor the chosen cover',
        (tester) async {
      final rig = _Rig(api: _ReadingApi())..api.onGet = () => _artwork();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      final picker = _HeldPicker();
      FilePicker.platform = picker;
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'Words of the first person');

      // A sign-out keeps the words for the same person's return.
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      await _settle(tester);
      // A visitor may not edit, so the form is not shown to one.
      expect(find.text('Words of the first person'), findsNothing);
      AccountSessionFixture.start(accountId: 'user-1', wallet: _wallet);
      rig.ownerIsHere();
      await _settle(tester);
      expect(find.text('Words of the first person'), findsOneWidget);

      final uploadCover = find.text('Upload cover');
      await tester.ensureVisible(uploadCover);
      await tester.pump();
      await tester.tap(uploadCover);
      await tester.pump();
      AccountSessionFixture.start(accountId: 'user-2', wallet: '0xdef');
      AccountIdentity.notifyListenersChanged();
      picker.answer.complete(await _PickedFile().pickFiles());
      await _settle(tester);

      expect(find.text('Words of the first person'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);

      // Nor does the first person find them after somebody else was here.
      AccountSessionFixture.start(accountId: 'user-1', wallet: _wallet);
      AccountIdentity.notifyListenersChanged();
      rig.ownerIsHere();
      await _settle(tester);
      expect(find.text('Words of the first person'), findsNothing);
      expect(find.text('Original title'), findsWidgets);
      expect(_unsaved(tester), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'an owner without a wallet, named only by the fresh record, may edit',
        (tester) async {
      final rig = _Rig(api: _ReadingApi());
      AccountSessionFixture.start(accountId: 'user-1');
      rig.profile.setCurrentUser(
        UserProfile(
          id: 'user-1',
          walletAddress: '',
          username: 'user',
          displayName: 'User',
          bio: '',
          avatar: '',
          createdAt: DateTime(2020, 1, 1),
          updatedAt: DateTime(2020, 1, 1),
        ),
      );
      // Kept from a list that did not say whose work it is.
      rig.artworks.addOrUpdateArtwork(_artwork().copyWith(isPublic: false));
      rig.api.onGet =
          () => _artwork().copyWith(isPublic: false, viewerIsOwner: true);
      await _openWorkspaceEditor(tester, rig);
      await _settle(tester);

      expect(find.text('Original title'), findsWidgets);
      expect(find.text(AppLocalizationsEn().commonDidNotLoad), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'a private work is read again for its owner who signs out and back in',
        (tester) async {
      final rig = _Rig(api: _ReadingApi());
      Artwork private() => _artwork().copyWith(isPublic: false);
      rig.api.onGet = private;
      rig.artworks.addOrUpdateArtwork(private());
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'Words before the sign-out');

      // The read that the sign-out starts is still out when they are back.
      final held = Completer<Artwork>();
      rig.api.onGet = () => held.future;
      AccountSessionFixture.end();
      AccountIdentity.notifyListenersChanged();
      await tester.pump();
      await tester.pump();
      rig.api.onGet = private;
      AccountSessionFixture.start(accountId: 'user-1', wallet: _wallet);
      rig.ownerIsHere();
      await _settle(tester);
      held.completeError(_http(404));
      await _settle(tester);

      expect(find.text('Words before the sign-out'), findsOneWidget);
      expect(find.text(AppLocalizationsEn().commonDidNotLoad), findsNothing);
      expect(tester.takeException(), isNull);
    });

    for (final model in <bool>[false, true]) {
      testWidgets(
          'a ${model ? 'model' : 'cover'} chosen before a sign-out does not '
          'arrive after it', (tester) async {
        final rig = _Rig(api: _ReadingApi())..api.onGet = () => _artwork();
        final picker = _HeldPicker();
        FilePicker.platform = picker;
        await _openWorkspaceEditor(tester, rig);
        if (model) {
          final reviewStep = find.byKey(const Key('creator_step_2'));
          await tester.ensureVisible(reviewStep);
          await tester.pump();
          await tester.tap(reviewStep);
          await tester.pump();
          final arOn = find.text(AppLocalizationsEn().commonOn);
          await tester.ensureVisible(arOn);
          await tester.pump();
          await tester.tap(arOn);
          await _settle(tester);
        }
        final pick = find.text(model
            ? AppLocalizationsEn().arCreateSelectModelButton
            : 'Upload cover');
        await tester.ensureVisible(pick);
        await tester.pump();
        await tester.tap(pick);
        await tester.pump();

        AccountSessionFixture.end();
        AccountIdentity.notifyListenersChanged();
        picker.answer.complete(await _PickedFile()
            .pickFiles(type: model ? FileType.custom : FileType.image));
        await _settle(tester);

        expect(find.textContaining('picked.'), findsNothing);
        expect(
            find.byWidgetPredicate(
                (widget) => widget is Image && widget.image is MemoryImage),
            findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('an upload that fails after the page was left is said once',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      FilePicker.platform = _PickedFile();
      final uploads = <Completer<Map<String, dynamic>>>[];
      await _openWorkspaceEditor(tester, rig, editor: _heldEditor(uploads));
      await _pickCoverAndSave(tester);

      _host(tester).removeTop();
      await _settle(tester);
      expect(find.byType(ArtworkEditScreen), findsNothing);
      uploads.single.completeError(_http(503));
      await _settle(tester);

      expect(
        find.text(AppLocalizationsEn().artworkEditSaveFailed),
        findsOneWidget,
      );
      expect(rig.api.putBodies, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a typed place takes a comma, and NaN is no place',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) =>
          _artwork(position: LatLng(updates['latitude'], updates['longitude']));
      await _openWorkspaceEditor(tester, rig);
      final l10n = AppLocalizationsEn();
      await tester.tap(find.byKey(const Key('creator_step_1')));
      await _settle(tester);
      Future<void> save(String latitude) async {
        await _enterField(tester, l10n.mapMarkerDialogLatitudeLabel, latitude);
        await tester.ensureVisible(_saveButton);
        await tester.pump();
        await tester.tap(_saveButton);
        await _settle(tester);
      }

      await save('NaN');
      expect(rig.api.putBodies, isEmpty);
      expect(
          find.text(l10n.artistCreatorInvalidCoordinatesToast), findsOneWidget);
      await save('46,06');
      expect(rig.api.putBodies.single['latitude'], 46.06);
    });

    testWidgets('each role of a team opens what it may do with the work',
        (tester) async {
      const may = <String, Set<String>>{
        'viewer': {},
        'curator': {},
        'editor': {'save'},
        'publisher': {'save', 'unpublish'},
        'admin': {'save', 'unpublish', 'delete'},
        'owner': {'save', 'unpublish', 'delete'},
        'guard': {},
      };
      for (final MapEntry(key: role, value: rights) in may.entries) {
        final rig = _Rig(team: _Team(role));
        rig.artworks.addOrUpdateArtwork(_artwork(wallet: '0xother'));
        await _openWorkspaceEditor(tester, rig);
        expect({
          if (_saveButton.evaluate().isNotEmpty) 'save',
          for (final action in ['unpublish', 'delete'])
            if (find.byKey(Key('artwork_edit_$action')).evaluate().isNotEmpty)
              action,
        }, rights, reason: role);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('the Save row of the last step lines up with its fields',
        (tester) async {
      await _openWorkspaceEditor(tester, _Rig());
      final reviewStep = find.byKey(const Key('creator_step_2'));
      await tester.ensureVisible(reviewStep);
      await tester.pump();
      await tester.tap(reviewStep);
      await _settle(tester);
      final footer =
          find.ancestor(of: _saveButton, matching: find.byType(Wrap));
      final field = _field(AppLocalizationsEn().mapMarkerDialogCategoryLabel);
      expect(tester.getTopLeft(footer).dx, tester.getTopLeft(field).dx);
      expect(tester.getSize(footer).width, tester.getSize(field).width);
    });

    testWidgets(
        'words that are no coordinate are not lost without a question on a '
        'work that has no place', (tester) async {
      final rig = _Rig();
      rig.artworks.addOrUpdateArtwork(_artwork(position: const LatLng(0, 0)));
      await _openWorkspaceEditor(tester, rig);
      expect(_unsaved(tester), isFalse);
      final placeStep = find.byKey(const Key('creator_step_1'));
      await tester.ensureVisible(placeStep);
      await tester.pump();
      await tester.tap(placeStep);
      await tester.pump();
      await _enterField(
          tester, AppLocalizationsEn().mapMarkerDialogLatitudeLabel, 'abc');
      expect(_unsaved(tester), isTrue);
    });

    testWidgets(
        'an AR model upload that fails keeps the editor and never issues the '
        'PUT', (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw StateError('must not be called');
      FilePicker.platform = _PickedFile();
      await _openWorkspaceEditor(tester, rig);
      await _editTitle(tester, 'Edited but unsaved');

      final reviewStep = find.byKey(const Key('creator_step_2'));
      await tester.ensureVisible(reviewStep);
      await tester.pump();
      await tester.tap(reviewStep);
      await tester.pump();
      final arOn = find.text(AppLocalizationsEn().commonOn);
      await tester.ensureVisible(arOn);
      await tester.pump();
      await tester.tap(arOn);
      await _settle(tester);
      final modelUpload =
          find.text(AppLocalizationsEn().arCreateSelectModelButton);
      await tester.ensureVisible(modelUpload);
      await tester.pump();
      await tester.tap(modelUpload);
      await _settle(tester);
      await tester.ensureVisible(_saveButton);
      await tester.pump();
      await tester.tap(_saveButton);
      await _settle(tester);

      expect(rig.api.putBodies, isEmpty);
      expect(find.byType(ArtworkEditScreen), findsOneWidget);
      expect(find.byType(_ShellHost), findsOneWidget);
      // It failed at the upload, with a visible error, not at a validation.
      expect(
        find.text(AppLocalizationsEn().artworkEditSaveFailed),
        findsOneWidget,
      );
      expect(find.text('Saved'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('standalone mobile editor (Navigator route)', () {
    Future<void> openStandalone(WidgetTester tester, _Rig rig) async {
      await _setSize(tester, const Size(390, 844));
      await tester.pumpWidget(
        rig.app(const _Base(child: ArtworkEditScreen(artworkId: _artworkId))),
      );
      await tester.tap(find.text('OPEN'));
      await _settle(tester);
      expect(find.byType(ArtworkEditScreen), findsOneWidget);
    }

    testWidgets('a confirmed save pops the editor route and only that',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'New title');
      await openStandalone(tester, rig);
      await _editTitle(tester, 'New title');

      final save = _saveButton;
      await tester.scrollUntilVisible(save, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(save);
      await _settle(tester);

      expect(find.byType(ArtworkEditScreen), findsNothing);
      expect(find.text('OPEN'), findsOneWidget);
      expect(find.text('Saved'), findsOneWidget);
      expect(rig.artworks.getArtworkById(_artworkId)?.title, 'New title');
      expect(rig.refresh.portfolioTriggers, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed save keeps the route and the typed values',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => throw _http(500);
      rig.api.onGet = () => _artwork();
      await openStandalone(tester, rig);
      await _editTitle(tester, 'Edited but unsaved');

      final save = _saveButton;
      await tester.scrollUntilVisible(save, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(save);
      await _settle(tester);

      expect(find.byType(ArtworkEditScreen), findsOneWidget);
      expect(find.text('Edited but unsaved'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
      expect(rig.refresh.portfolioTriggers, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('as the only route it is never popped off the app root',
        (tester) async {
      final rig = _Rig();
      rig.api.onUpdate = (updates) => _artwork(title: 'New title');
      await _setSize(tester, const Size(390, 844));
      await tester.pumpWidget(
        rig.app(const ArtworkEditScreen(artworkId: _artworkId)),
      );
      await _settle(tester);
      await _editTitle(tester, 'New title');

      final save = _saveButton;
      await tester.scrollUntilVisible(save, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
      await tester.tap(save);
      await _settle(tester);

      expect(find.byType(ArtworkEditScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

BackendApiRequestException _http(int status) => BackendApiRequestException(
      statusCode: status,
      path: '/api/artworks/$_artworkId',
      body: 'status $status',
    );
