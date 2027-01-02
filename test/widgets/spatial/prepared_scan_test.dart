import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/widgets/common/kubus_pressable.dart';
import 'package:art_kubus/widgets/public_entity_not_found_body.dart';
import 'package:art_kubus/features/prepared_scan/prepared_scan_controller.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/prepared_scan.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/spatial/prepared_scan_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/spatial_device_class.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/navigation/kubus_family_header.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:art_kubus/widgets/spatial/prepared_scan_line.dart';
import 'package:art_kubus/widgets/spatial/walk/walk_around_mount.dart';
import 'package:art_kubus/widgets/spatial/walk/walk_viewport.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../support/qa_font_loader.dart';

const _mb = 1024 * 1024;
const _thanks = 'Thank you. We check it now, then it goes live.';
const _refusedLine = 'It cannot be published at the moment.';
const _notSent = 'We could not send it. Try again.';
const _tooMany = 'Too many tries. Wait a moment.';
const _noView = 'The 3D view could not be opened.';
const _base = '/api/publications/spatial/prepared/art-1/files';

Map<String, dynamic> _view({
  String state = 'offered',
  String digest = 'a',
  bool byArtist = true,
  bool finest = true,
  int finestBytes = 128 * _mb,
  String finestFormat = 'ply',
  String lightFormat = 'spz',
  bool canConfirm = true,
  bool downloads = true,
  bool ipfs = true,
  String? capturedBy = 'Ana Novak',
}) =>
    <String, dynamic>{
      'artworkId': 'art-1',
      'artworkTitle': 'Head of Flowers',
      'state': state,
      'candidateDigest': digest * 64,
      'canConfirm': canConfirm,
      'capturedAt': '2026-08-17T12:00:00Z',
      'capturedBy': capturedBy,
      'capturedByArtist': byArtist,
      'files': <String, dynamic>{
        'light': <String, dynamic>{
          'id': '11111111-1111-1111-1111-111111111111',
          'slot': 'light',
          'format': lightFormat,
          'sizeBytes': 12 * _mb,
          'contentUrl': '$_base/11111111-1111-1111-1111-111111111111/content',
        },
        'finest': finest
            ? <String, dynamic>{
                'id': '22222222-2222-2222-2222-222222222222',
                'slot': 'finest',
                'format': finestFormat,
                'sizeBytes': finestBytes,
                'contentUrl':
                    '$_base/22222222-2222-2222-2222-222222222222/content',
              }
            : null,
      },
      'permission': <String, dynamic>{
        'display': true,
        'downloads': downloads,
        'ipfs': ipfs,
      },
      'publishing': <String, dynamic>{
        'publicView': true,
        'download': true,
        'ipfsCopiesMayRemain': true,
      },
    };

BackendApiRequestException _refused(int status, String code) =>
    BackendApiRequestException(
      statusCode: status,
      path: '/api/publications/spatial/prepared/art-1',
      body: jsonEncode({'success': false, 'code': code}),
    );

/// The server, in memory: what it holds now and what it was sent.
class _Api implements PreparedScanApi {
  Map<String, dynamic> view = _view();
  Object? readError;

  /// Thrown by the next answer instead of accepting it.
  Object? answerError;

  /// Holds the next answer until completed.
  Completer<void>? gate;
  int reads = 0;
  int restores = 0;
  final confirms = <Map<String, Object?>>[];
  final notes = <String>[];

  /// The session the file bytes are asked with; an ordinary read passes the
  /// security gate, which renews it unless [renewable] is false.
  String token = 't';
  bool expired = false;
  bool renewable = true;

  /// Holds the next read, which answers with what the server holds now.
  Completer<void>? readGate;

  /// Holds the session check that runs before a file is asked for again.
  Completer<void>? restoreGate;

  @override
  Future<PreparedScan> read(String artworkId) async {
    reads++;
    if (readError != null) throw readError!;
    if (expired && renewable) {
      expired = false;
      token = 'renewed';
    }
    final held = readGate;
    readGate = null;
    final now = PreparedScan.fromJson(view);
    await held?.future;
    return now;
  }

  Future<PreparedScan> _answer(String state) async {
    await gate?.future;
    final error = answerError;
    if (error != null) {
      answerError = null;
      throw error;
    }
    view = {...view, 'state': state};
    return PreparedScan.fromJson(view);
  }

  @override
  Future<PreparedScan> confirm(
    String artworkId, {
    required String candidateDigest,
    required List<String> filesViewed,
    required bool ownCapture,
  }) {
    confirms.add({
      'digest': candidateDigest,
      'files': filesViewed,
      'own': ownCapture,
    });
    return _answer('confirmed');
  }

  @override
  Future<PreparedScan> decline(String artworkId, {required String note}) {
    notes.add(note);
    return _answer('declined');
  }

  @override
  String fileUrl(PreparedScanFile file) =>
      'https://api.example${file.contentPath}';

  @override
  Map<String, String> fileHeaders() => {'Authorization': 'Bearer $token'};

  @override
  Future<void> restoreSession() async {
    restores++;
    await restoreGate?.future;
  }
}

Artwork _work({String? owner, bool? viewerIsOwner}) => Artwork(
      id: 'art-1',
      title: 'Head of Flowers',
      artist: 'Ana Novak',
      description: '',
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: DateTime(2026),
      walletAddress: owner,
      viewerIsOwner: viewerIsOwner,
    );

class _Profile extends ProfileProvider {
  String? account = 'artist-1';
  String wallet = 'wallet-artist';

  @override
  bool get isSignedIn => account != null;

  @override
  UserProfile? get currentUser => null;

  @override
  String? get accountKey => account;

  @override
  bool isCurrentAccount(String? walletAddress) =>
      account != null && walletAddress == wallet;

  void signIn(String? next) {
    account = next;
    notifyListeners();
  }
}

/// Signed in, with a profile that is still on its way or could not be read.
class _Unknown extends _Profile {
  _Unknown() {
    account = null;
  }

  bool unread = false;
  int readsAgain = 0;

  @override
  bool get isAccountArriving => account == null && !unread;

  @override
  bool get isAccountUnread => account == null && unread;

  @override
  void readAccountAgain() => readsAgain++;
}

class _Fake {
  WalkViewportRequest? request;
  Widget build(WalkViewportRequest next) {
    request = next;
    next.commands.send = (_) {};
    return const SizedBox.expand(key: Key('fake-viewport'));
  }
}

final _yes = find.byKey(const Key('scan-answer-yes'));
final _tick = find.byKey(const Key('scan-answer-tick'));
final _notYet = find.byKey(const Key('scan-answer-not-yet'));
final _note = find.byKey(const Key('scan-answer-note'));
final _send = find.byKey(const Key('scan-answer-send'));
final _finestLine = find.byKey(const Key('walk-finest'));

Future<(_Fake, _Profile)> _pump(
  WidgetTester tester,
  _Api api, {
  Widget? home,
  _Profile? profile,
  Size size = const Size(390, 844),
  Locale locale = const Locale('en'),
  double textScale = 1,
  bool reducedMotion = false,
}) async {
  final fake = _Fake();
  WalkAroundHost.debugViewport = fake.build;
  addTearDown(() => WalkAroundHost.debugViewport = null);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final account = profile ?? _Profile();
  await tester.pumpWidget(
    ChangeNotifierProvider<ProfileProvider>.value(
      value: account,
      child: MaterialApp(
        // The app's own theme: its fonts are in the repository, so words wrap
        // the same on every machine.
        theme: ThemeProvider().lightTheme,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: home ?? PreparedScanScreen(artworkId: 'art-1', api: api),
      ),
    ),
  );
  await _settle(tester);
  return (fake, account);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await _settle(tester);
}

bool _live(WidgetTester tester, Finder target) => tester
    .widgetList<Semantics>(
        find.ancestor(of: target, matching: find.byType(Semantics)))
    .any((s) => s.properties.liveRegion == true);

/// Every word on screen that is split over two lines, or cut off.
Iterable<String> _brokenWords(WidgetTester tester) sync* {
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
      find.byType(RichText, skipOffstage: false))) {
    final text = paragraph.text.toPlainText();
    if (paragraph.didExceedMaxLines) yield 'cut: $text';
    for (final word in RegExp(r'[^\s\uFFFC-]{2,}').allMatches(text)) {
      final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end));
      if (boxes.isEmpty) continue;
      if (boxes.map((b) => b.top.round()).toSet().length > 1) {
        yield 'broken: ${word[0]} in "$text"';
      }
      if (boxes.any((b) => b.right > paragraph.size.width + 1)) {
        yield 'clipped: ${word[0]} in "$text"';
      }
    }
  }
}

Future<void> _ready(WidgetTester tester, _Fake fake) async {
  fake.request!.onReady(fake.request!.load);
  await _settle(tester);
}

/// Both files on screen and the tick set.
Future<void> _lookAndTick(WidgetTester tester, _Fake fake) async {
  await _ready(tester, fake);
  await _tap(tester, _finestLine);
  await _tap(tester, find.text('Load'));
  await _ready(tester, fake);
  await _tap(tester, _tick);
}

void main() {
  setUpAll(() => initializeDateFormatting());
  // The real faces: the words are measured.
  setUpAll(QaFontLoader.ensureLoaded);
  setUp(() {
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(viewportWidth: 1440);
    WalkAroundHost.debugForgetMovement();
  });
  tearDown(() => SpatialDeviceClass.debugSignals = null);

  testWidgets('the page says what the server returned, and no more',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    expect(find.text('Head of Flowers'), findsOneWidget);
    expect(find.textContaining('from your photographs'), findsOneWidget);
    expect(find.textContaining('17 August 2026'), findsOneWidget);
    expect(find.textContaining('Ana Novak'), findsOneWidget);
    expect(find.textContaining('12 MB'), findsOneWidget);
    expect(find.textContaining('128 MB'), findsOneWidget);
    expect(find.textContaining('download the file'), findsOneWidget);
    expect(find.textContaining('public file network'), findsOneWidget);
    expect(find.textContaining('Licence'), findsNothing);
    // The private bytes go to the viewer with the account's credential.
    final source = fake.request!.source!;
    expect(
        source.url(fake.request!.variant), startsWith('https://api.example'));
    expect(source.headers(), {'Authorization': 'Bearer t'});
  });

  testWidgets('a permission that is not true and an absent value have no line',
      (tester) async {
    final api = _Api()
      ..view = _view(
          byArtist: false, downloads: false, ipfs: false, capturedBy: null);
    await _pump(tester, api);
    expect(find.textContaining('of this work'), findsOneWidget);
    expect(find.textContaining('download the file'), findsNothing);
    expect(find.textContaining('public file network'), findsNothing);
    expect(find.text('By'), findsNothing);
    expect(_tick, findsNothing);
  });

  testWidgets('yes needs every file on screen and the tick, and says which',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    expect(find.text('Open the 3D view first.'), findsOneWidget);
    await _tap(tester, _yes);
    expect(api.confirms, isEmpty);

    await _ready(tester, fake);
    expect(find.text('Open the finest version first.'), findsOneWidget);
    expect(find.text('Open the finest version too, 128 MB'), findsOneWidget);
    await _tap(tester, _tick);
    await _tap(tester, _yes);
    expect(api.confirms, isEmpty);

    await _tap(tester, _finestLine);
    await _tap(tester, find.text('Load'));
    await _ready(tester, fake);
    await _tap(tester, _tick);
    expect(find.text('Tick the line about the photographs first.'),
        findsOneWidget);
    await _tap(tester, _tick);
    await _tap(tester, _yes);
    expect(api.confirms, [
      {
        'digest': 'a' * 64,
        'files': ['light', 'finest'],
        'own': true,
      }
    ]);
    expect(find.text(_thanks), findsOneWidget);
    expect(_yes, findsNothing);
  });

  testWidgets('a finest file this device cannot show sends you to a computer',
      (tester) async {
    final api = _Api()..view = _view(finestFormat: 'sog');
    final (fake, _) = await _pump(tester, api);
    await _ready(tester, fake);
    expect(find.text('Open this page on a computer to see the finest version.'),
        findsOneWidget);
    await _tap(tester, _tick);
    await _tap(tester, _yes);
    expect(api.confirms, isEmpty);
  });

  testWidgets('a finest file that fails to load sends you to a computer',
      (tester) async {
    // Ruling L2 of review 3: only where the device is the reason.
    SpatialDeviceClass.debugSignals =
        const SpatialDeviceSignals(coarsePointer: true);
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _ready(tester, fake);
    await _tap(tester, _finestLine);
    await _tap(tester, find.text('Load'));
    final size = fake.request!.variant.sizeBytes;
    fake.request!.onProgress(fake.request!.load, size, size);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    expect(find.text('Open this page on a computer to see the finest version.'),
        findsOneWidget);
  });

  testWidgets('a second tap while the answer is on its way sends nothing',
      (tester) async {
    final api = _Api()..gate = Completer<void>();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    await _tap(tester, _yes);
    await _tap(tester, _yes);
    expect(api.confirms, hasLength(1));
    api.gate!.complete();
    await _settle(tester);
    expect(find.text(_thanks), findsOneWidget);
  });

  testWidgets('a changed offer is shown again, with nothing ticked',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    api
      ..answerError = _refused(409, 'SPATIAL_PREPARED_CHANGED')
      ..view = _view(digest: 'b');
    await _tap(tester, _yes);
    expect(find.text('It has changed since you opened it. Look again.'),
        findsOneWidget);
    expect(find.text('Open the 3D view first.'), findsOneWidget);
    await _ready(tester, fake);
    expect(find.text('Open the finest version first.'), findsOneWidget);
    expect(tester.widget<Semantics>(_tick).properties.checked, isFalse);
  });

  testWidgets('after a lost connection the state is asked before a second try',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    api
      ..answerError = Exception('socket')
      ..readError = Exception('socket');
    await _tap(tester, _yes);
    expect(find.text('The connection was lost.'), findsOneWidget);
    expect(_yes, findsNothing);
    final reads = api.reads;
    api.readError = null;
    await _tap(tester, find.byKey(const Key('scan-answer-retry')));
    expect(api.reads, reads + 1);
    expect(api.confirms, hasLength(1));
    await _tap(tester, _yes);
    expect(api.confirms, hasLength(2));
  });

  testWidgets('a lost reply to an answer that arrived is not sent again',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    api
      ..answerError = Exception('timeout')
      ..view = _view(state: 'confirmed');
    await _tap(tester, _yes);
    expect(find.text(_thanks), findsOneWidget);
    expect(api.confirms, hasLength(1));
  });

  testWidgets('answered on another device meanwhile', (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    api
      ..answerError = _refused(409, 'SPATIAL_PREPARED_NOT_OFFERED')
      ..view = _view(state: 'declined');
    await _tap(tester, _yes);
    expect(find.text('Thank you. We will change it and ask again.'),
        findsOneWidget);
  });

  testWidgets('not yet sends the note, at most 500 characters', (tester) async {
    final api = _Api();
    await _pump(tester, api);
    expect(_note, findsNothing);
    await _tap(tester, _notYet);
    expect(find.text('What should change?'), findsOneWidget);
    await tester.enterText(_note, 'x' * 600);
    await _settle(tester);
    expect(find.text('500/500'), findsOneWidget);
    await _tap(tester, _send);
    expect(api.notes.single, hasLength(500));
    expect(find.text('Thank you. We will change it and ask again.'),
        findsOneWidget);
  });

  testWidgets('leaving a typed note asks, and Keep editing preserves it',
      (tester) async {
    final api = _Api();
    await _pump(tester, api);
    await _tap(tester, _notYet);
    await tester.enterText(_note, 'Please change the light.');
    await _settle(tester);

    await tester.binding.handlePopRoute();
    await _settle(tester);

    expect(find.text('Leave without saving?'), findsOneWidget);
    expect(find.text('What you typed here will be lost.'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    expect(tester.widget<TextField>(_note).controller!.text,
        'Please change the light.');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the note field takes the keyboard from Not yet', (tester) async {
    await _pump(tester, _Api());
    await tester.ensureVisible(_notYet);
    Focus.of(tester.element(find.text('Not yet'))).requestFocus();
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    final field = tester.widget<EditableText>(
        find.descendant(of: _note, matching: find.byType(EditableText)));
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('live says so and offers the work', (tester) async {
    final api = _Api()..view = _view(state: 'public');
    await _pump(tester, api);
    expect(find.text('It is live.'), findsOneWidget);
    expect(find.text('See the work'), findsOneWidget);
    expect(_yes, findsNothing);
  });

  testWidgets('an offer that cannot be published has no yes', (tester) async {
    final api = _Api()..view = _view(canConfirm: false);
    await _pump(tester, api);
    expect(find.text('It cannot be published at the moment.'), findsOneWidget);
    expect(_yes, findsNothing);
  });

  for (final (name, error) in <(String, Object)>[
    ('switched off', _refused(404, 'SPATIAL_DRAFTS_DISABLED')),
    ('not the owner', _refused(404, 'SPATIAL_PREPARED_NOT_FOUND')),
  ]) {
    // R60: gone, private or unknown is the "Oops." page, with no second title.
    testWidgets('$name: the gone page, the map offered', (tester) async {
      final api = _Api()..readError = error;
      await _pump(tester, api);
      expect(find.bySemanticsLabel(RegExp('^Oops')), findsWidgets);
      expect(find.textContaining('no longer on'), findsOneWidget);
      expect(find.text('Open the map'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Your yes')), findsNothing);
      expect(find.byType(KubusSquareTitle), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(_yes, findsNothing);
    });
  }

  testWidgets('a light file no browser shows is said to fail, not to be opened',
      (tester) async {
    final api = _Api()..view = _view(lightFormat: 'sog');
    await _pump(tester, api);
    expect(find.text('Open the 3D view first.'), findsNothing);
    expect(find.text(_noView), findsOneWidget);
    await _tap(tester, _yes);
    expect(api.confirms, isEmpty);
  });

  testWidgets('a light file that fails to load is never "open it first"',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    expect(find.text('Open the 3D view first.'), findsNothing);
    expect(find.text(_noView), findsOneWidget);
    await _tap(tester, find.text('Retry'));
    await _ready(tester, fake);
    expect(find.text(_noView), findsNothing);
    expect(find.text('Open the finest version first.'), findsOneWidget);
  });

  testWidgets('the session is restored before a finer load and before Retry',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    expect(api.restores, 0);
    await _tap(tester, find.text('Retry'));
    expect(api.restores, 1);
    await _ready(tester, fake);
    await _tap(tester, _finestLine);
    await _tap(tester, find.text('Load'));
    expect(api.restores, 2);
    expect(fake.request!.variant.role, 'spatial_archive');
  });

  for (final (status, code) in const [
    (409, 'SPATIAL_PREPARED_MARKER_REQUIRED'),
    (422, 'SPATIAL_PREPARED_PEOPLE_CHECK_REQUIRED'),
    (429, 'RATE_LIMITED'),
  ]) {
    testWidgets('a $status refusal is said, as a live region', (tester) async {
      final api = _Api();
      final (fake, _) = await _pump(tester, api);
      await _lookAndTick(tester, fake);
      api.answerError = _refused(status, code);
      await _tap(tester, _yes);
      final line = status == 429 ? _tooMany : _refusedLine;
      expect(find.text(line), findsOneWidget);
      expect(_live(tester, find.text(line)), isTrue);
      // A second try that is accepted takes the line away.
      await _tap(tester, _yes);
      expect(find.text(line), findsNothing);
      expect(find.text(_thanks), findsOneWidget);
    });
  }

  Future<void> notYet(WidgetTester tester, [String words = 'darker']) async {
    await _tap(tester, _notYet);
    await tester.enterText(_note, words);
    await _settle(tester);
    await _tap(tester, _send);
  }

  /// Said under Send, announced, and what was typed is still there.
  void saidUnderSend(WidgetTester tester, String line) {
    expect(find.text(line), findsOneWidget);
    expect(_live(tester, find.text(line)), isTrue);
    expect(tester.getTopLeft(find.text(line)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(_send).dy));
    expect(find.text('darker'), findsOneWidget);
    expect(find.text(_refusedLine), findsNothing);
    expect(find.text('The connection was lost.'), findsNothing);
  }

  for (final (status, code, line) in const [
    (401, 'UNAUTHORIZED', _notSent),
    (403, 'FORBIDDEN', _notSent),
    (409, 'SPATIAL_PREPARED_NOT_OFFERED', _notSent),
    (422, 'SPATIAL_PREPARED_FIELDS_INVALID', _notSent),
    (500, 'ERROR', _notSent),
    (429, 'RATE_LIMITED', _tooMany),
  ]) {
    testWidgets('a $status "not yet" is said under Send', (tester) async {
      final api = _Api()..answerError = _refused(status, code);
      await _pump(tester, api);
      await notYet(tester);
      saidUnderSend(tester, line);
      // Send is the second try.
      await _tap(tester, _send);
      expect(api.notes, ['darker', 'darker']);
      expect(find.text('Thank you. We will change it and ask again.'),
          findsOneWidget);
    });
  }

  testWidgets(
      'a "not yet" with no connection: the same words, Send tries again',
      (tester) async {
    final api = _Api();
    await _pump(tester, api);
    api
      ..answerError = Exception('socket')
      ..readError = Exception('socket');
    await notYet(tester);
    saidUnderSend(tester, _notSent);
    expect(_yes, findsNothing);
    // Still no connection: nothing is sent before the state is known.
    await _tap(tester, _send);
    saidUnderSend(tester, _notSent);
    expect(api.notes, hasLength(1));
    api.readError = null;
    final reads = api.reads;
    await _tap(tester, _send);
    expect(api.reads, reads + 1);
    expect(api.notes, ['darker', 'darker']);
    expect(find.text('Thank you. We will change it and ask again.'),
        findsOneWidget);
  });

  testWidgets(
      'after no connection, a changed offer is shown before the note goes',
      (tester) async {
    final api = _Api();
    await _pump(tester, api);
    api
      ..answerError = Exception('socket')
      ..readError = Exception('socket');
    await notYet(tester);
    api
      ..readError = null
      ..view = _view(digest: 'b');
    await _tap(tester, _send);
    expect(api.notes, hasLength(1));
    expect(find.text('It has changed since you opened it. Look again.'),
        findsOneWidget);
    expect(find.text('darker'), findsOneWidget);
    await _tap(tester, _send);
    expect(api.notes, hasLength(2));
  });

  testWidgets('a "not yet" for a changed offer keeps the note for the new one',
      (tester) async {
    final api = _Api();
    await _pump(tester, api);
    api
      ..answerError = _refused(409, 'SPATIAL_PREPARED_CHANGED')
      ..view = _view(digest: 'b');
    await notYet(tester);
    expect(find.text('It has changed since you opened it. Look again.'),
        findsOneWidget);
    expect(find.text('darker'), findsOneWidget);
    expect(find.text(_notSent), findsNothing);
  });

  testWidgets('the Slovene words for an answer that did not go',
      (tester) async {
    final api = _Api()..answerError = _refused(403, 'FORBIDDEN');
    await _pump(tester, api, locale: const Locale('sl'));
    await notYet(tester);
    expect(find.text('Ni bilo mogoče poslati. Poskusi znova.'), findsOneWidget);
    api.answerError = _refused(429, 'RATE_LIMITED');
    await _tap(tester, _send);
    expect(find.text('Preveč poskusov. Počakaj trenutek.'), findsOneWidget);
  });

  testWidgets(
      'an expired session is renewed and the file loads at the next try',
      (tester) async {
    final api = _Api()..expired = true;
    final (fake, _) = await _pump(tester, api, profile: _Profile());
    // The page's own read renewed it; it runs out again before the bytes.
    api.expired = true;
    api.token = 'old';
    int status() => api.expired ? 401 : 200;
    expect(status(), 401);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    final reads = api.reads;
    await _tap(tester, find.text('Retry'));
    expect(api.reads, reads + 1);
    expect(status(), 200);
    expect(
        fake.request!.source!.headers(), {'Authorization': 'Bearer renewed'});
    await _ready(tester, fake);
    expect(find.text(_noView), findsNothing);
  });

  testWidgets('a session that cannot be renewed is asked once, never in a loop',
      (tester) async {
    final api = _Api()..renewable = false;
    final (fake, _) = await _pump(tester, api);
    api.expired = true;
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    final reads = api.reads;
    await _tap(tester, find.text('Retry'));
    final load = fake.request!.load;
    fake.request!.onError(load);
    await _settle(tester);
    await tester.pump(const Duration(minutes: 5));
    expect(api.reads, reads + 1);
    expect(api.restores, 1);
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  /// Opens the finest file, lets [bytes] of 100 arrive, then fails it.
  Future<(_Fake, _Api)> finestFails(
    WidgetTester tester, {
    required int bytes,
    required bool phone,
    Locale locale = const Locale('en'),
  }) async {
    if (phone) {
      SpatialDeviceClass.debugSignals =
          const SpatialDeviceSignals(coarsePointer: true);
    }
    final api = _Api();
    final (fake, _) = await _pump(tester, api, locale: locale);
    await _ready(tester, fake);
    await _tap(tester, _finestLine);
    await _tap(
        tester, find.text(locale.languageCode == 'en' ? 'Load' : 'Naloži'));
    final size = fake.request!.variant.sizeBytes;
    fake.request!.onProgress(fake.request!.load, size * bytes ~/ 100, size);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    return (fake, api);
  }

  const computer = 'Open this page on a computer to see the finest version.';
  const notLoaded = 'The finest version could not be loaded.';

  for (final (name, bytes, phone) in const [
    ('a computer, cut off', 40, false),
    ('a computer that has the bytes', 100, false),
    ('a phone, cut off', 40, true),
  ]) {
    testWidgets('$name: the finest is said not loaded, with Retry',
        (tester) async {
      final (fake, _) = await finestFails(tester, bytes: bytes, phone: phone);
      expect(find.text(computer), findsNothing);
      expect(find.text(notLoaded), findsOneWidget);
      expect(_live(tester, find.text(notLoaded)), isTrue);
      expect(find.text(_noView), findsNothing);
      await _tap(tester, find.text('Retry'));
      await _tap(tester, find.text('Load'));
      expect(fake.request!.variant.role, 'spatial_archive');
    });
  }

  testWidgets('a phone that has the bytes and cannot show them: a computer',
      (tester) async {
    await finestFails(tester, bytes: 100, phone: true);
    expect(find.text(computer), findsOneWidget);
    expect(find.text(notLoaded), findsOneWidget);
  });

  testWidgets('the Slovene words for a finest file that did not load',
      (tester) async {
    await finestFails(tester,
        bytes: 4, phone: false, locale: const Locale('sl'));
    expect(find.text('Najboljše različice ni bilo mogoče naložiti.'),
        findsOneWidget);
  });

  for (final (size, locale, scale) in const [
    (Size(390, 844), Locale('en'), 1.0),
    (Size(390, 844), Locale('sl'), 1.0),
    (Size(320, 700), Locale('en'), 2.0),
    (Size(320, 700), Locale('sl'), 2.0),
  ]) {
    testWidgets(
        'the yes is centred, ${size.width.round()} ${locale.languageCode} x$scale',
        (tester) async {
      final api = _Api()..gate = Completer<void>();
      final (fake, _) = await _pump(tester, api,
          size: size, locale: locale, textScale: scale);
      void centred() {
        final box = tester.getRect(_yes);
        final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: _yes, matching: find.byType(RichText)));
        final text = paragraph.text.toPlainText();
        // Each line by itself: a wrapped answer is centred too.
        for (final line in paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length))) {
          final left = paragraph.localToGlobal(Offset(line.left, 0)).dx;
          final right = paragraph.localToGlobal(Offset(line.right, 0)).dx;
          expect((left - box.left) - (box.right - right), closeTo(0, 6),
              reason: '$box $left $right');
        }
      }

      await tester.ensureVisible(_yes);
      centred();
      // And while the answer is on its way.
      await _ready(tester, fake);
      await _tap(tester, _finestLine);
      await _tap(
          tester, find.text(locale.languageCode == 'en' ? 'Load' : 'Naloži'));
      await _ready(tester, fake);
      await _tap(tester, _tick);
      await _tap(tester, _yes);
      expect(api.confirms, hasLength(1));
      centred();
      api.gate!.complete();
      await _settle(tester);
    });
  }

  testWidgets('while the session is checked, Retry shows that it waits',
      (tester) async {
    final api = _Api()..restoreGate = Completer<void>();
    final (fake, _) = await _pump(tester, api);
    fake.request!.onError(fake.request!.load);
    await _settle(tester);
    KubusPressable retry() => tester.widget<KubusPressable>(find.ancestor(
        of: find.text('Retry'), matching: find.byType(KubusPressable)));
    expect(retry().onPressed, isNotNull);
    await _tap(tester, find.text('Retry'));
    expect(retry().onPressed, isNull);
    api.restoreGate!.complete();
    await _settle(tester);
    await _ready(tester, fake);
    expect(_finestLine, findsOneWidget);
    expect(
        tester
            .widget<KubusPressable>(find.descendant(
                of: _finestLine, matching: find.byType(KubusPressable)))
            .onPressed,
        isNotNull);
  });

  testWidgets('a sign added inside a full note leaves the cursor there',
      (tester) async {
    await _pump(tester, _Api());
    await _tap(tester, _notYet);
    await tester.enterText(_note, 'a' * 499);
    await _settle(tester);
    tester.testTextInput.updateEditingValue(TextEditingValue(
      text: '${'a' * 10}\u{1F337}${'a' * 489}',
      selection: const TextSelection.collapsed(offset: 12),
    ));
    await _settle(tester);
    final value = tester.widget<TextField>(_note).controller!.value;
    expect(value.text, hasLength(500));
    expect(value.selection, const TextSelection.collapsed(offset: 12));
  });

  testWidgets('a note is counted as the server counts it', (tester) async {
    final api = _Api();
    await _pump(tester, api);
    await _tap(tester, _notYet);
    await tester.enterText(_note, '🌷' * 300);
    await _settle(tester);
    expect(find.text('500/500'), findsOneWidget);
    await _tap(tester, _send);
    expect(api.notes.single, '🌷' * 250);
  });

  for (final locale in const [Locale('en'), Locale('sl')]) {
    for (final state in const [
      'offered',
      'refused',
      'finest lost',
      'confirmed',
      'public',
    ]) {
      testWidgets(
          '320 x2 ${locale.languageCode} $state: no clipped or broken word',
          (tester) async {
        final sl = locale.languageCode == 'sl';
        final api = _Api();
        if (state == 'confirmed' || state == 'public') {
          api.view = _view(state: state);
        }
        final (fake, _) = await _pump(tester, api,
            size: const Size(320, 700), locale: locale, textScale: 2);
        final broken = <String>{};
        void look() => broken.addAll(_brokenWords(tester));
        look();
        if (state == 'finest lost') {
          await _ready(tester, fake);
          await _tap(tester, _finestLine);
          look();
          await _tap(tester, find.text(sl ? 'Naloži' : 'Load'));
          look();
          fake.request!.onError(fake.request!.load);
          await _settle(tester);
          look();
        } else if (state == 'offered' || state == 'refused') {
          await _ready(tester, fake);
          look();
          if (state == 'refused') {
            api.answerError = _refused(403, 'FORBIDDEN');
          }
          await notYet(tester);
          look();
        }
        expect(tester.takeException(), isNull);
        expect(broken, isEmpty);
      });
    }
  }

  testWidgets('changed, and the new offer cannot be read: Retry, no dead end',
      (tester) async {
    final api = _Api();
    final (fake, _) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    api
      ..answerError = _refused(409, 'SPATIAL_PREPARED_CHANGED')
      ..readError = Exception('socket');
    await _tap(tester, _yes);
    expect(find.byKey(const Key('scan-answer-retry')), findsOneWidget);
    expect(_yes, findsNothing);
    api
      ..readError = null
      ..view = _view(digest: 'b');
    await _tap(tester, find.byKey(const Key('scan-answer-retry')));
    expect(find.text('It has changed since you opened it. Look again.'),
        findsOneWidget);
    expect(_yes, findsOneWidget);
  });

  testWidgets('Back is the plain arrow on a phone, the square on a desktop',
      (tester) async {
    await _pump(tester, _Api());
    expect(find.byType(KubusBackSquare), findsNothing);
    expect(find.byKey(const Key('page_back')), findsOneWidget);
    await _pump(tester, _Api(), size: const Size(1440, 900));
    expect(find.byType(KubusBackSquare), findsOneWidget);
  });

  testWidgets('the gone page can be left again when something is under it',
      (tester) async {
    final api = _Api()..readError = _refused(404, 'SPATIAL_PREPARED_NOT_FOUND');
    await _pump(tester, api,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => PreparedScanScreen(artworkId: 'art-1', api: api),
            )),
            child: const Text('under'),
          ),
        ));
    await _tap(tester, find.text('under'));
    expect(find.byType(PublicEntityNotFoundBody), findsOneWidget);
    await _tap(tester, find.text('Back'));
    expect(find.text('under'), findsOneWidget);
    expect(find.textContaining('no longer on'), findsNothing);
  });

  for (final width in const <double>[320, 390]) {
    testWidgets('${width.round()}: the work is fitted clear of the controls',
        (tester) async {
      final (fake, _) = await _pump(tester, _Api(), size: Size(width, 844));
      // The walk page's margin: the controls' column at the right edge.
      expect(fake.request!.look.sideInset, 72);
    });
  }

  testWidgets('signed out asks to sign in and reads nothing', (tester) async {
    final api = _Api();
    await _pump(tester, api, profile: _Profile()..account = null);
    expect(api.reads, 0);
    expect(
        find.text('Sign in to see the 3D view of your work.'), findsOneWidget);
  });

  testWidgets('somebody signed in is not asked to sign in again',
      (tester) async {
    final api = _Api();
    final profile = _Unknown();
    await _pump(tester, api, profile: profile);
    expect(find.text('Sign in'), findsNothing);
    expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    profile
      ..unread = true
      ..signIn(null);
    await _settle(tester);
    expect(find.text('Sign in'), findsNothing);
    expect(find.text('This did not load.'), findsOneWidget);
    await _tap(tester, find.text('Retry'));
    expect(profile.readsAgain, 1);
    expect(api.reads, 0);
    profile.signIn('artist-1');
    await _settle(tester);
    expect(api.reads, 1);
    expect(find.text('This did not load.'), findsNothing);
    expect(find.byKey(const Key('scan-answer-stage')), findsOneWidget);
  });

  testWidgets('a change of account takes everything private off the screen',
      (tester) async {
    final api = _Api();
    final (fake, profile) = await _pump(tester, api);
    await _lookAndTick(tester, fake);
    await _tap(tester, _notYet);
    await tester.enterText(_note, 'private words');
    api.readError = _refused(404, 'SPATIAL_PREPARED_NOT_FOUND');
    profile.signIn('someone-else');
    await _settle(tester);
    expect(find.text('Head of Flowers'), findsNothing);
    expect(find.textContaining('Ana Novak'), findsNothing);
    expect(find.text('private words'), findsNothing);
    expect(find.byKey(const Key('fake-viewport')), findsNothing);
  });

  testWidgets('one Back and one head', (tester) async {
    await _pump(tester, _Api());
    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const Key('scan-answer-back')), findsOneWidget);
    expect(find.byKey(const Key('walk-close')), findsNothing);
  });

  testWidgets('a trackpad pan in the loaded scan margin moves its page',
      (tester) async {
    final api = _Api();
    await _pump(tester, api, size: const Size(2560, 500));
    final viewport = find.byType(SingleChildScrollView);
    expect(tester.getRect(viewport).left, 0);
    expect(tester.getRect(viewport).width, 2560);
    final scroll = tester
        .state<ScrollableState>(
          find
              .descendant(
                of: viewport,
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position;
    expect(scroll.maxScrollExtent, greaterThan(0));
    final before = scroll.pixels;

    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(const Offset(4, 250));
    await tester.pump();
    await trackpad.panZoomUpdate(
      const Offset(4, 250),
      pan: const Offset(0, -20),
    );
    await tester.pump();
    await trackpad.panZoomUpdate(
      const Offset(4, 250),
      pan: const Offset(0, -40),
    );
    await tester.pump();
    expect(scroll.pixels, greaterThan(before));
    await trackpad.panZoomEnd();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final (size, locale, scale) in const [
    (Size(320, 700), Locale('sl'), 2.0),
    (Size(1440, 900), Locale('en'), 1.0),
  ]) {
    testWidgets('fits ${size.width.round()} ${locale.languageCode} x$scale',
        (tester) async {
      final api = _Api();
      final (fake, _) = await _pump(tester, api,
          size: size, locale: locale, textScale: scale);
      await _ready(tester, fake);
      await _tap(tester, _notYet);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byKey(const Key('scan-answer-stage'))).width,
          lessThanOrEqualTo(560));
    });
  }

  testWidgets('Slovene words', (tester) async {
    await _pump(tester, _Api(), locale: const Locale('sl'));
    expect(find.text('Da, pokaži'), findsOneWidget);
    expect(find.text('Še ne'), findsOneWidget);
    expect(find.text('Fotografije so moj posnetek.'), findsOneWidget);
  });

  group('the line on the artist\'s own artwork page', () {
    Future<_Api> line(
      WidgetTester tester, {
      String state = 'offered',
      String? owner = 'wallet-artist',
      bool? viewerIsOwner,
    }) async {
      final api = _Api()..view = _view(state: state);
      await _pump(tester, api,
          home: Scaffold(
            body: PreparedScanLine(
              artwork: _work(owner: owner, viewerIsOwner: viewerIsOwner),
              api: api,
            ),
          ));
      return api;
    }

    final text = find.text('A 3D view of this work is waiting for your yes');

    testWidgets('is there for the owner of an offered scan', (tester) async {
      final api = await line(tester);
      expect(text, findsOneWidget);
      expect(api.reads, 1);
    });

    testWidgets('asks nothing for a visitor', (tester) async {
      final api = await line(tester, owner: 'wallet-other');
      expect(text, findsNothing);
      expect(api.reads, 0);
    });

    testWidgets('walletless owner sees the line from current artwork detail',
        (tester) async {
      final api = await line(tester, owner: null, viewerIsOwner: true);
      expect(text, findsOneWidget);
      expect(api.reads, 1);
    });

    testWidgets('walletless visitor asks nothing without owner evidence',
        (tester) async {
      final api = await line(tester, owner: null);
      expect(text, findsNothing);
      expect(api.reads, 0);
    });

    testWidgets('is absent once answered', (tester) async {
      await line(tester, state: 'confirmed');
      expect(text, findsNothing);
    });

    testWidgets('leaves once the answer is given on the page', (tester) async {
      final api = await line(tester);
      // The desktop shell shows the page without a route to come back from.
      final page = PreparedScanController(artworkId: 'art-1', api: api)
        ..setAccount('artist-1');
      await _settle(tester);
      page
        ..shown('light', 'a' * 64)
        ..shown('finest', 'a' * 64)
        ..setOwnCapture(true);
      await page.confirm();
      await _settle(tester);
      expect(api.confirms, hasLength(1));
      expect(text, findsNothing);
      page.dispose();
    });

    for (final lost in const [false, true]) {
      testWidgets(
          'leaves when the page is left before the '
          '${lost ? 'reply is lost' : 'reply arrives'}', (tester) async {
        final api = await line(tester);
        final page = PreparedScanController(artworkId: 'art-1', api: api)
          ..setAccount('artist-1');
        await _settle(tester);
        page
          ..shown('light', 'a' * 64)
          ..shown('finest', 'a' * 64)
          ..setOwnCapture(true);
        api.gate = Completer<void>();
        unawaited(page.confirm());
        await _settle(tester);
        page.dispose();
        // The server commits after the artist is back on the artwork page.
        api.view = _view(state: 'confirmed');
        if (lost) api.answerError = Exception('timeout');
        expect(text, findsOneWidget);
        api.gate!.complete();
        await _settle(tester);
        expect(text, findsNothing);
      });
    }

    testWidgets('leaves when a lost reply turns out to have arrived',
        (tester) async {
      final api = await line(tester);
      final page = PreparedScanController(artworkId: 'art-1', api: api)
        ..setAccount('artist-1');
      await _settle(tester);
      api
        ..answerError = Exception('timeout')
        ..view = _view(state: 'declined');
      await page.decline('darker');
      await _settle(tester);
      expect(text, findsNothing);
      page.dispose();
    });

    testWidgets('a slow earlier read does not bring the line back',
        (tester) async {
      final api = await line(tester);
      final slow = Completer<void>();
      api.readGate = slow;
      PreparedScanController.answers.value++;
      await _settle(tester);
      api.view = _view(state: 'confirmed');
      PreparedScanController.answers.value++;
      await _settle(tester);
      slow.complete();
      await _settle(tester);
      expect(text, findsNothing);
    });

    testWidgets('leaves with the account', (tester) async {
      final api = _Api();
      final (_, profile) = await _pump(tester, api,
          home: Scaffold(
            body: PreparedScanLine(
              artwork: _work(owner: 'wallet-artist'),
              api: api,
            ),
          ));
      profile.signIn(null);
      await _settle(tester);
      expect(text, findsNothing);
    });
  });

  test('a content route outside the private one is never read', () {
    final scan = PreparedScan.fromJson({
      ..._view(),
      'files': {
        'light': {
          'id': 'x',
          'slot': 'light',
          'format': 'spz',
          'contentUrl': 'https://elsewhere.example/file',
        },
        'finest': null,
      },
    });
    expect(scan.files, isEmpty);
    expect(PreparedScanController, isNotNull);
  });

  testWidgets('the prepared scan scrolls from the full window edges',
      (tester) async {
    final api = _Api();
    await _pump(tester, api, size: const Size(2560, 500));

    final viewport = find.byType(SingleChildScrollView);
    final rect = tester.getRect(viewport);
    expect(rect.left, 0);
    expect(rect.width, 2560);
    final scroll = tester.state<ScrollableState>(
        find.descendant(of: viewport, matching: find.byType(Scrollable)).first);
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    await tester.dragFrom(const Offset(4, 450), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, greaterThan(0));
  });

  for (final width in <double>[1024, 1280, 1440]) {
    testWidgets(
        'the prepared scan title starts on the first grid column at $width',
        (tester) async {
      final api = _Api();
      await _pump(
        tester,
        api,
        size: Size(width, 900),
        home: KubusIslandScope(
          uprightInset: KubusIslandMetrics.uprightInset(width),
          openPlaces: () {},
          child: PreparedScanScreen(artworkId: 'art-1', api: api),
        ),
      );
      final title = tester.getRect(find.byType(KubusSquareTitle));
      expect(title.left, closeTo(KubusGrid.forWidth(width).titleX, .6));
      expect(title.left, greaterThanOrEqualTo(104));
    });
  }

  testWidgets('the prepared scan clears the upright menu below desktop',
      (tester) async {
    const width = 900.0;
    final api = _Api();
    await _pump(
      tester,
      api,
      size: const Size(width, 900),
      home: KubusIslandScope(
        uprightInset: KubusIslandMetrics.uprightInset(width),
        openPlaces: () {},
        child: PreparedScanScreen(artworkId: 'art-1', api: api),
      ),
    );
    final title = tester.getRect(find.byType(KubusSquareTitle));
    expect(title.left, greaterThan(83));
  });
}
