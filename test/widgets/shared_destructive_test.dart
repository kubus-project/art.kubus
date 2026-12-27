import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_source_screen.dart';
import 'package:art_kubus/screens/spatial/artwork_spatial_upload_screen.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/widgets/collaboration_panel.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/account_session_fixture.dart';
import '../support/spatial_page_test_harness.dart';

/// What deletes, removes or revokes stands in the destructive colour (R55.4),
/// in light and in dark.
const _en = Locale('en');

Widget _app(Widget home, Brightness brightness) => MaterialApp(
      theme: ThemeData(brightness: brightness),
      locale: _en,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

KubusColorRoles _roles(Brightness brightness) => brightness == Brightness.dark
    ? KubusColorRoles.dark
    : KubusColorRoles.light;

Color? _labelColor(WidgetTester tester, Finder button, String label) => tester
    .renderObject<RenderParagraph>(find.descendant(
        of: button, matching: find.text(label, findRichText: false)))
    .text
    .style
    ?.color;

/// The button that carries [label] last on screen: the dialog's, over the page.
Finder _button(String label) => find
    .ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))
    .last;

void _expectFilled(WidgetTester tester, String label, Brightness brightness) {
  final button = _button(label);
  final material = tester.widget<Material>(
      find.descendant(of: button, matching: find.byType(Material)).first);
  expect(material.color, _roles(brightness).destructive);
  expect(_labelColor(tester, button, label), _roles(brightness).onDestructive);
}

void _expectText(WidgetTester tester, String label, Brightness brightness) {
  expect(_labelColor(tester, _button(label), label),
      _roles(brightness).destructive);
}

class _Profile extends ProfileProvider {
  @override
  bool get isSignedIn => true;
  @override
  UserProfile? get currentUser => UserProfile(
        id: 'me',
        userId: 'me',
        walletAddress: 'my-wallet',
        username: 'me',
        displayName: 'Me',
        bio: '',
        avatar: '',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
}

class _Collab extends CollabProvider {
  @override
  List<CollabMember> collaboratorsFor(String entityType, String entityId) =>
      const [CollabMember(userId: 'other', role: 'editor')];
  @override
  Future<List<CollabMember>> loadCollaborators(
          String entityType, String entityId,
          {bool refresh = true, bool showLoadingIndicator = true}) async =>
      collaboratorsFor(entityType, entityId);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
  }
}

void main() {
  final api = BackendApiService();
  final l10n = lookupAppLocalizations(_en);

  http.Response ok(Object? data) =>
      http.Response(jsonEncode({'success': true, 'data': data}), 200,
          headers: const {'content-type': 'application/json'});

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    installEmptySecureStorage();
    api.resetCredentialStoreForTesting();
    api.setAuthTokenForTesting(AccountSessionFixture.jwt(accountId: 'me'));
  });
  tearDown(() {
    api.setAuthTokenForTesting(null);
    api.setHttpClient(http.Client());
  });

  for (final brightness in Brightness.values) {
    testWidgets('remove collaborator, ${brightness.name}', (tester) async {
      api.setHttpClient(MockClient((_) async => http.Response('{}', 404)));
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<CollabProvider>(create: (_) => _Collab()),
          ChangeNotifierProvider<ProfileProvider>(create: (_) => _Profile()),
        ],
        child: _app(
            const Scaffold(
              body: SingleChildScrollView(
                child: CollaborationPanel(
                    entityType: 'events', entityId: 'e1', myRole: 'owner'),
              ),
            ),
            brightness),
      ));
      await _settle(tester);
      await tester.tap(find.byTooltip(l10n.commonRemove));
      await _settle(tester);
      _expectFilled(tester, l10n.commonRemove, brightness);
      await tester.tap(find.text(l10n.commonCancel));
      await _settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('delete a spatial source file, ${brightness.name}',
        (tester) async {
      var deletions = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.method == 'DELETE') deletions++;
        if (request.url.path.endsWith('/sources')) {
          return ok({
            'maxSourceBytes': 1000,
            'chunkSizeBytes': 100,
            'maxFiles': 5,
            'workspace': {
              'id': 'w1',
              'revision': 1,
              'files': [
                {
                  'id': 'f1',
                  'fileName': 'front.jpg',
                  'format': 'jpeg',
                  'sizeBytes': 10,
                  'receivedBytes': 10,
                  'sha256': 'a' * 64,
                  'state': 'ready',
                }
              ],
            },
          });
        }
        // The page asks what may process the pictures before it offers to.
        if (request.url.path.endsWith('/processing-offer')) {
          return ok({
            'version': 'processing/2',
            'operatorName': 'Mira Processing',
            'restricted': true,
            'sourceRevision': 1,
            'sourceDigest': 'a' * 64,
            'binding': 'binding-1',
          });
        }
        return ok({'remoteProcessingEnabled': true, 'reconstruction': null});
      }));
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'me',
        child: _app(
          ArtworkSpatialSourceScreen(
            artworkId: 'artwork-1',
            accountKey: api.authAccountKey,
          ),
          brightness,
        ),
      ));
      await _settle(tester);
      final remove = find.text(l10n.spatialSourceDeleteFile);
      await tapSpatialControl(tester, remove);
      await _settle(tester);
      // One file is asked about, so the button names the one file.
      _expectFilled(tester, l10n.spatialSourceDeleteFile, brightness);
      await tester.tap(find.text(l10n.commonCancel));
      await _settle(tester);
      expect(deletions, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('remove an upload draft, ${brightness.name}', (tester) async {
      var deletions = 0;
      api.setHttpClient(MockClient((request) async {
        if (request.method == 'DELETE') deletions++;
        if (request.url.path == '/api/publications/spatial/drafts/artwork-1') {
          return ok({
            'id': 'draft-1',
            'artworkId': 'artwork-1',
            'fileName': 'model.ply',
            'format': 'ply',
            'sizeBytes': 8,
            'receivedBytes': 4,
            'sha256': 'b' * 64,
            'chunkSizeBytes': 4,
            'state': 'uploading',
          });
        }
        return http.Response('{}', 404);
      }));
      await tester.pumpWidget(spatialPageTestHarness(
        accountId: 'me',
        child: _app(
          ArtworkSpatialUploadScreen(
            artworkId: 'artwork-1',
            accountKey: api.authAccountKey,
            pickFile: () async => null,
          ),
          brightness,
        ),
      ));
      await _settle(tester);
      await tester.ensureVisible(find.text(l10n.spatialDraftUploadRemoveTitle));
      await tester.tap(find.text(l10n.spatialDraftUploadRemoveTitle));
      await _settle(tester);
      _expectText(tester, l10n.commonRemove, brightness);
      await tester.tap(find.text(l10n.commonCancel));
      await _settle(tester);
      expect(deletions, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('remove a picture from a form, ${brightness.name}',
        (tester) async {
      var removed = 0;
      await tester.pumpWidget(_app(
          Scaffold(
            body: KubusFormMediaField(
              label: 'Cover',
              preview: const SizedBox(height: 40),
              hasValue: true,
              onPick: () {},
              onRemove: () => removed++,
            ),
          ),
          brightness));
      _expectText(tester, l10n.commonRemove, brightness);
      await tester.tap(find.text(l10n.commonRemove));
      expect(removed, 1);
    });
  }

  // The other places are behind sessions, wallets and cameras that no widget
  // test here builds; each such button still has to name the destructive colour.
  test('every delete, remove and revoke button names the destructive colour',
      () {
    const places = <String, List<String>>{
      'screens/web3/artist/artist_portfolio_screen.dart': ['.commonDelete)'],
      'screens/settings/availability_node_operator_screen.dart': [
        '.commonDelete)',
        'provider.unpair'
      ],
      'screens/node/kubus_node_screen.dart': [
        'label: l10n.kubusNodeUnpairAction',
        'child: Text(l10n.kubusNodeUnpairAction)'
      ],
      'screens/map_markers/marker_editor_view.dart': [
        '.manageMarkersDeleteButton'
      ],
      'screens/art/ar_screen.dart': [
        '.spatialRecoveryDiscard',
        '.spatialResultReject'
      ],
      'screens/settings_screen_parts/settings_screen_p1.dart': [
        '.desktopSettingsDisconnectButton'
      ],
      'screens/desktop/web3/desktop_marketplace_screen.dart': [
        '.marketplaceRemoveFromSaleTitle'
      ],
      'screens/web3/marketplace/marketplace.dart': [
        '.marketplaceRemoveFromSaleTitle'
      ],
      'widgets/promotion/promotion_builder_sheet.dart': [
        '.promotionBuilderCancelConfirmAction'
      ],
      'widgets/detail/gallery_presentation.dart': ['.galleryDiscard)'],
      'widgets/detail/artwork_engagement_sections.dart': ['.commonDelete)'],
      'widgets/community/community_subject_picker.dart': ['.commonRemove)'],
    };
    final opening = RegExp(
        r'\b(?:TextButton|FilledButton|ElevatedButton|OutlinedButton|KubusButton|NodeButton|PopupMenuItem)(?:\.icon)?\(');
    final missing = <String>[];
    for (final entry in places.entries) {
      final source =
          File('lib/${entry.key}').readAsStringSync().replaceAll('\r\n', '\n');
      for (final marker in entry.value) {
        var found = 0;
        for (final match in opening.allMatches(source)) {
          var depth = 0;
          var end = match.end - 1;
          do {
            if (source[end] == '(') depth++;
            if (source[end] == ')') depth--;
            end++;
          } while (depth > 0 && end < source.length);
          final button = source.substring(match.start, end);
          if (!button.contains(marker)) continue;
          found++;
          if (!button.contains(RegExp('[Dd]estructive'))) {
            missing.add('${entry.key}: $marker');
          }
        }
        if (found == 0) missing.add('${entry.key}: $marker not found');
      }
    }
    expect(missing, isEmpty);
  });
}
