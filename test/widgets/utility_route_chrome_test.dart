import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/screens/activity/view_history_screen.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/services/collab_api.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/collab_member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/product_surface_harness.dart';

class _FakeCollabApi implements CollabApi {
  @override
  Future<void> acceptInvite(String inviteId) async {}

  @override
  Future<void> declineInvite(String inviteId) async {}

  @override
  String? getAuthToken() => 'test-token';

  @override
  Future<CollabInvite?> inviteCollaborator(
    String entityType,
    String entityId,
    String invitedIdentifier,
    String role,
  ) async =>
      null;

  @override
  Future<List<CollabMember>> listCollaborators(
    String entityType,
    String entityId,
  ) async =>
      const <CollabMember>[];

  @override
  Future<List<CollabInvite>> listMyCollabInvites() async =>
      const <CollabInvite>[];

  @override
  Future<void> removeCollaborator(
    String entityType,
    String entityId,
    String memberUserId,
  ) async {}

  @override
  Future<void> updateCollaboratorRole(
    String entityType,
    String entityId,
    String memberUserId,
    String role,
  ) async {}
}

/// A page inside the app's own providers: its island reads them.
Future<void> _show(WidgetTester tester, Widget child) async {
  final previous = FlutterError.onError;
  final errors = await pumpProductSurface(
    tester,
    child: child,
    extraProviders: [
      ChangeNotifierProvider<CollabProvider>(
          create: (_) => CollabProvider(api: _FakeCollabApi())),
    ],
  );
  FlutterError.onError = previous;
  expect(errors, isEmpty);
}

String _word(WidgetTester tester) =>
    tester.widget<KubusSquareTitle>(find.byType(KubusSquareTitle)).title;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // D: these pages open with the family's word instead of an app bar, and
  // leave word and Back to the shell when embedded.
  for (final (name, word, standalone, embedded) in [
    (
      'ViewHistoryScreen',
      'History',
      const ViewHistoryScreen(),
      const ViewHistoryScreen(embedded: true)
    ),
    (
      'InvitesInboxScreen',
      'Invites',
      const InvitesInboxScreen(),
      const InvitesInboxScreen(embedded: true)
    ),
  ]) {
    testWidgets('$name opens with its word and no app bar', (tester) async {
      await _show(tester, standalone);
      expect(_word(tester), word);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('$name leaves its word to the shell when embedded',
        (tester) async {
      await _show(tester, Scaffold(body: embedded));
      expect(find.byType(KubusSquareTitle), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Collaboration invites'), findsNothing);
    });
  }
}
