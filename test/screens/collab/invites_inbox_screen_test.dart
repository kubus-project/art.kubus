import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/collab_invite.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/themeprovider.dart';
import 'package:art_kubus/screens/collab/invites_inbox_screen.dart';
import 'package:art_kubus/widgets/common/kubus_flat_link.dart';
import 'package:art_kubus/widgets/identity/default_portrait.dart';
import 'package:art_kubus/widgets/kubus_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CollabInvite _invite({String entity = 'exhibition', String role = 'editor'}) {
  return CollabInvite(
    id: 'inv-1',
    entityType: entity,
    entityId: 'ex-1',
    invitedUserId: 'u-me',
    invitedByUserId: 'u-ana',
    invitedBy: UserSummaryDto.fromJson(const {
      'id': 'u-ana',
      'displayName': 'Ana Kovač',
      'username': 'ana_kovac',
    }),
    role: role,
    status: 'pending',
    createdAt: DateTime.utc(2026, 9, 20),
    expiresAt: DateTime.utc(2026, 10, 20),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('en'),
  Size size = const Size(390, 700),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: ThemeProvider().lightTheme,
    home: MediaQuery(
      data:
          MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('invitation states kind, entity, sender, role and dates',
      (tester) async {
    await _pump(
      tester,
      InviteRow(
        invite: _invite(),
        onAccept: () {},
        onDecline: () {},
        onOpen: () {},
      ),
    );
    expect(find.text('Invitation · Exhibition'), findsOneWidget);
    expect(find.text('From Ana Kovač'), findsOneWidget);
    expect(find.text('Your role: Editor'), findsOneWidget);
    expect(find.textContaining('Received'), findsOneWidget);
    expect(find.textContaining('Expires'), findsOneWidget);
    // The sender's drawn portrait is the account's, as on their profile.
    expect(
      tester.widget<DefaultPortrait>(find.byType(DefaultPortrait)).subjectId,
      'u-ana',
    );
  });

  // V3 point 13: the third action is a text link (R64) and, where it starts a
  // line, stands on the edge.
  testWidgets('View is underlined and starts its own line on the edge',
      (tester) async {
    await _pump(
      tester,
      InviteRow(
        invite: _invite(),
        onAccept: () {},
        onDecline: () {},
        onOpen: () {},
      ),
      locale: const Locale('sl'),
      size: const Size(240, 640),
    );
    final link = find.widgetWithText(KubusFlatLink, 'Poglej');
    expect(link, findsOneWidget);
    final style = tester.widget<TextButton>(
        find.descendant(of: link, matching: find.byType(TextButton)));
    expect(style.style!.textStyle!.resolve({})!.decoration,
        TextDecoration.underline);
    final view = tester.getRect(find.text('Poglej'));
    final accept = tester.getRect(find.byType(KubusButton).first);
    expect(view.top,
        greaterThan(tester.getRect(find.byType(KubusButton).last).bottom));
    expect(view.left, moreOrLessEquals(accept.left, epsilon: 0.5));
  });

  testWidgets('Accept, Decline and View are distinct actions', (tester) async {
    final calls = <String>[];
    await _pump(
      tester,
      InviteRow(
        invite: _invite(),
        onAccept: () => calls.add('accept'),
        onDecline: () => calls.add('decline'),
        onOpen: () => calls.add('view'),
      ),
    );
    await tester.tap(find.text('Accept'));
    await tester.tap(find.text('Decline'));
    await tester.tap(find.text('View'));
    expect(calls, ['accept', 'decline', 'view']);
    for (final label in const ['Accept', 'Decline', 'View']) {
      final box = tester.getSize(find
          .ancestor(
            of: find.text(label),
            matching: find.byWidgetPredicate((w) => w is ConstrainedBox),
          )
          .first);
      expect(box.height, greaterThanOrEqualTo(44), reason: label);
    }
  });

  testWidgets('while busy, accept/decline are disabled; view stays available',
      (tester) async {
    var viewed = false;
    var accepted = false;
    await _pump(
      tester,
      InviteRow(
        invite: _invite(),
        isBusy: true,
        onAccept: () => accepted = true,
        onDecline: () {},
        onOpen: () => viewed = true,
      ),
    );
    await tester.tap(find.text('Decline'));
    await tester.tap(find.text('View'));
    expect(accepted, isFalse);
    expect(viewed, isTrue);
  });

  testWidgets('SL copy at 320 px with 2x text fits', (tester) async {
    await _pump(
      tester,
      InviteRow(
        invite: _invite(entity: 'collection', role: 'curator'),
        onAccept: () {},
        onDecline: () {},
        onOpen: () {},
      ),
      locale: const Locale('sl'),
      size: const Size(320, 900),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Sprejmi'), findsOneWidget);
    expect(find.text('Tvoja vloga: Kustos'), findsOneWidget);
  });
}
