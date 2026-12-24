import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:art_kubus/widgets/common/kubus_account_watch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

UserProfile _walletOnly(String wallet) => UserProfile(
      id: wallet,
      walletAddress: wallet,
      username: 'maja',
      displayName: 'Maja',
      bio: '',
      avatar: '',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

/// Names who is signed in without a stored session.
class _Profile extends ProfileProvider {
  UserProfile? user = _walletOnly('wallet-a');

  @override
  UserProfile? get currentUser => user;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(_Profile, bool Function())> started(WidgetTester tester) async {
    final profile = _Profile();
    addTearDown(profile.dispose);
    late BuildContext context;
    await tester.pumpWidget(ChangeNotifierProvider<ProfileProvider>.value(
      value: profile,
      child: Builder(builder: (c) {
        context = c;
        return const SizedBox.shrink();
      }),
    ));
    return (profile, kubusSameAccount(context));
  }

  testWidgets('another wallet-only profile is another account', (tester) async {
    final (profile, same) = await started(tester);
    expect(profile.currentUser?.accountId, isNull);
    expect(same(), isTrue);
    profile.user = _walletOnly('wallet-b');
    expect(same(), isFalse);
  });

  testWidgets('a wallet-only profile that signs out is gone', (tester) async {
    final (profile, same) = await started(tester);
    profile.user = null;
    expect(same(), isFalse);
  });
}
