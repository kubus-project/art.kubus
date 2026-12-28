import 'package:art_kubus/main_app.dart';
import 'package:art_kubus/models/user_profile.dart';
import 'package:art_kubus/screens/community/profile_edit_screen.dart' as mobile;
import 'package:art_kubus/screens/desktop/community/desktop_profile_edit_screen.dart'
    as desktop;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/product_surface_harness.dart';
import '../../support/qa_font_loader.dart';

/// The columns of the guest account and Edit across widths (safe insets zero,
/// text at 1.0).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> pump(WidgetTester tester, Widget child, Size size,
      {UserProfile? user}) async {
    await tester.runAsync(QaFontLoader.ensureLoaded);
    final handler = FlutterError.onError;
    final errors = await pumpProductSurface(tester,
        child: child, size: size, signedInProfile: user);
    FlutterError.onError = handler;
    expect(errors, isEmpty);
  }

  Rect key(WidgetTester tester, String name) =>
      tester.getRect(find.byKey(Key(name)));

  // Width, left edge of the form column, width of one of the two actions.
  for (final (width, left, half) in const <(double, double, double)>[
    (430, 21, 187.5),
    (760, 21, 270.5),
    // Tablet text starts one third across the page (ruling R53).
    (844, 301.67, 244.67),
    (1024, 361.67, 270.5),
    (2400, 980.33, 270.5),
  ]) {
    testWidgets('guest actions at $width', (tester) async {
      await pump(tester, const GuestAccountScreen(), Size(width, 900));
      final signIn = key(tester, 'guest_account_sign_in');
      expect(signIn.left, closeTo(left, 1));
      expect(signIn.width, closeTo(half, 1));
      expect(key(tester, 'guest_account_create_account').left,
          closeTo(left + half + 13, 1));
    });
  }

  // On a narrow phone each action has the whole column, one under the other.
  for (final width in const <double>[320, 360]) {
    testWidgets('guest actions at $width', (tester) async {
      await pump(tester, const GuestAccountScreen(), Size(width, 900));
      final signIn = key(tester, 'guest_account_sign_in');
      final create = key(tester, 'guest_account_create_account');
      for (final action in [signIn, create]) {
        expect(action.left, closeTo(21, 1));
        expect(action.width, closeTo(width - 42, 1));
        expect(action.height, closeTo(55, 1));
      }
      expect(create.overlaps(signIn), isFalse);
      expect(create.top - signIn.bottom, closeTo(13, 1));
    });
  }

  final profile = UserProfile(
    id: 'profile-1',
    userId: 'profile-1',
    walletAddress: 'GeometryWallet11111111111111111111111',
    username: 'studio08',
    displayName: 'A name of one hundred and twenty characters ' * 3,
    bio: '',
    avatar: '',
    createdAt: DateTime.utc(2026, 3, 31),
    updatedAt: DateTime.utc(2026, 3, 31),
  );

  for (final (size, left, width) in const <(Size, double, double)>[
    (Size(390, 844), 21, 348),
    (Size(900, 1200), 320, 540),
    (Size(2400, 1350), 980.33, 554),
  ]) {
    testWidgets('edit fields at ${size.width}', (tester) async {
      await pump(
          tester,
          size.width < 1024
              ? const mobile.ProfileEditScreen()
              : const desktop.ProfileEditScreen(),
          size,
          user: profile);
      final field = key(tester, 'profile_edit_field_username');
      expect(field.left, closeTo(left, 1));
      expect(field.width, closeTo(width, 1));
    });
  }
}
