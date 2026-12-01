import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/widgets/spatial/spatial_account_rebuild.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A screen that uses the mixin and counts the announcements it hears.
class _Probe extends StatefulWidget {
  const _Probe({required this.onAnnounced});

  final VoidCallback onAnnounced;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SpatialAccountRebuild<_Probe> {
  @override
  void onAccountIdentityChanged() => widget.onAnnounced();

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AccountIdentity.setAccountKey('');
  });

  tearDown(() => AccountIdentity.setAccountKey(''));

  Future<void> mountProbe(WidgetTester tester, VoidCallback onAnnounced) {
    return tester.pumpWidget(MaterialApp(
      home: _Probe(onAnnounced: onAnnounced),
    ));
  }

  testWidgets('an identity change reaches the screen', (tester) async {
    var announced = 0;
    await mountProbe(tester, () => announced++);

    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(announced, 1);
  });

  // A sign-in from no session is a session start. AccountIdentity reports it to
  // its session-start listeners only, so a screen that listened to identity
  // changes alone would never hear the account come back after a sign-out.
  testWidgets('a session that starts from no session reaches the screen',
      (tester) async {
    var announced = 0;
    await mountProbe(tester, () => announced++);
    expect(AccountIdentity.accountKey, isEmpty,
        reason: 'the precondition: no session before the sign-in');

    AccountIdentity.setAccountKey('account-a');
    await tester.pump();

    expect(announced, 1,
        reason: 'the screen hears the sign-in that starts the session');
  });

  testWidgets('a disposed screen hears nothing more', (tester) async {
    var announced = 0;
    await mountProbe(tester, () => announced++);
    await tester.pumpWidget(const SizedBox.shrink());

    AccountIdentity.setAccountKey('account-a');
    AccountIdentity.notifyListenersChanged();
    await tester.pump();

    expect(announced, 0);
  });
}
