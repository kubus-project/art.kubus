import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/providers/auth_deep_link_provider.dart';
import 'package:art_kubus/providers/platform_deep_link_listener_provider.dart';
import 'package:art_kubus/services/auth/auth_deep_link_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = AuthDeepLinkParser();
  test('explicit auth entry remains auth, independent of public read policy',
      () {
    expect(parser.parse(Uri.parse('https://app.kubus.site/sign-in'))?.type,
        AuthDeepLinkType.signIn);
    expect(parser.parse(Uri.parse('https://app.kubus.site/register'))?.type,
        AuthDeepLinkType.register);
    final verification = parser.parse(Uri.parse(
        'https://app.kubus.site/verify-email?token=test-only&email=test@example.invalid'));
    expect(verification?.type, AuthDeepLinkType.verifyEmail);
    expect(verification?.token, 'test-only');
    expect(verification?.routeArguments, {'token': 'test-only'},
        reason: 'the query address is never forwarded to the screen');
    final reset = parser.parse(
        Uri.parse('https://app.kubus.site/reset-password?token=test-only'));
    expect(reset?.type, AuthDeepLinkType.resetPassword);
    expect(reset?.token, 'test-only');
    expect(parser.parse(Uri.parse('https://app.kubus.site/en/artworks/a1')),
        isNull);
    expect(
        parser.parse(Uri.parse('https://app.kubus.site/verify-email')), isNull);
  });

  test('cold mailed-link dispatch keeps only the verification token', () {
    final pending = AuthDeepLinkProvider();
    final listener = PlatformDeepLinkListenerProvider()
      ..setAuthDeepLinkProviderForTesting(pending);
    listener.processUriForTesting(Uri.parse(
        'https://app.kubus.site/verify-email?token=cold-token&email=untrusted@example.invalid'));

    expect(pending.pending?.type, AuthDeepLinkType.verifyEmail);
    expect(pending.pending?.routeArguments, {'token': 'cold-token'});
    listener.dispose();
    pending.dispose();
  });

  testWidgets('warm mailed-link dispatch passes only the verification token',
      (tester) async {
    RouteSettings? pushed;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: appNavigatorKey,
      home: const SizedBox.shrink(),
      onGenerateRoute: (settings) {
        pushed = settings;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SizedBox.shrink(),
        );
      },
    ));
    final listener = PlatformDeepLinkListenerProvider();
    listener.processUriForTesting(
      Uri.parse(
          'https://app.kubus.site/verify-email?token=warm-token&email=untrusted@example.invalid'),
      allowImmediateNavigation: true,
    );
    await tester.pump();

    expect(pushed?.name, '/verify-email');
    expect(pushed?.arguments, {'token': 'warm-token'});
    listener.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
