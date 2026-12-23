import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/secure_storage_absent.dart';
import '../support/institution_hub_harness.dart';
import '../support/qa_font_loader.dart';
import '../support/verification_fixtures.dart';

/// Draws the Institution Hub in its states. With `KUBUS_VISUAL_OUT` set to a
/// folder it also writes the pictures.
void main() {
  installEmptySecureStorage();
  final folder = Platform.environment['KUBUS_VISUAL_OUT'];

  setUpAll(() async {
    await QaFontLoader.ensureLoaded();
    if (folder != null) Directory(folder).createSync(recursive: true);
  });

  HubServer full({bool failEvents = false, Completer<void>? hold}) => HubServer(
        events: [openEvent('e1', 'Artist talk')],
        exhibitions: [openExhibition('x1', 'Rooms for listening')],
        failEvents: failEvents,
        failExhibitions: false,
        hold: hold,
      );

  const views = <(String, Size, Brightness, String, double)>[
    ('390-light', Size(390, 1500), Brightness.light, 'en', 1),
    ('390-dark', Size(390, 1500), Brightness.dark, 'en', 1),
    ('1440-light', Size(1440, 1000), Brightness.light, 'en', 1),
    ('320-sl-2x', Size(320, 2600), Brightness.light, 'sl', 2),
  ];

  const states = <String>[
    'none',
    'one',
    'several',
    'new',
    'full',
    'loading',
    'failed',
    'part-failed',
    'guest',
    'waiting',
    'waiting-several',
    'own',
    'revoked',
    'closed',
  ];

  for (final state in states) {
    for (final (view, size, brightness, locale, scale) in views) {
      testWidgets('$state $view', (tester) async {
        final key = GlobalKey();
        final hold = state == 'loading' ? Completer<void>() : null;
        await pumpHub(
          tester,
          boundary: key,
          size: size,
          brightness: brightness,
          locale: Locale(locale),
          textScale: scale,
          signedIn: state != 'guest',
          markers: state == 'new' || state == 'none' ? 0 : 6,
          statsFail: state == 'failed',
          user: state == 'guest'
              ? null
              : hubOwner(
                  wallet: state == 'full'
                      ? 'WalletHub1111111111111111111111111111111111'
                      : '',
                ),
          verification: switch (state) {
            'none' => await readyVerificationProvider(verificationState()),
            'guest' => await readyVerificationProvider(null),
            'revoked' => await readyVerificationProvider(
                verificationState(presenceRequests: const [
                  {
                    'id': 'req-1',
                    'name': 'Galerija K',
                    'kind': 'gallery',
                    'status': 'revoked',
                  },
                ]),
              ),
            'closed' => await readyVerificationProvider(
                verificationState(institutionsAvailable: false),
              ),
            'waiting' => await readyVerificationProvider(
                verificationState(presenceRequests: const [
                  {
                    'id': 'req-1',
                    'name': 'Cukrarna',
                    'kind': 'gallery',
                    'status': 'submitted',
                  },
                ]),
              ),
            'waiting-several' => await readyVerificationProvider(
                verificationState(presenceRequests: const [
                  {
                    'id': 'req-1',
                    'name': 'Cukrarna',
                    'kind': 'gallery',
                    'status': 'submitted',
                  },
                  {
                    'id': 'req-2',
                    'name': 'Galerija K',
                    'kind': 'gallery',
                    'status': 'under_review',
                  },
                  {
                    'id': 'req-3',
                    'name': 'Galerija M',
                    'kind': 'gallery',
                    'status': 'rejected',
                    'decisionReason': 'The address is missing.',
                  },
                ]),
              ),
            'several' => await memberOf([cukrarna, museum]),
            _ => await memberOf([cukrarna]),
          },
          server: switch (state) {
            'new' => HubServer(),
            'own' => HubServer(
                hosted: [hostedEvent('o1', 'Open evening')],
                exhibitions: [
                  openExhibition('x1', 'My room', institution: null),
                ],
              ),
            'failed' => HubServer(failEvents: true, failExhibitions: true),
            'part-failed' => full(failEvents: true),
            _ => full(hold: hold),
          },
        );
        expect(tester.takeException(), isNull);
        if (folder != null) {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            File('$folder/$state-$view.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
        }
        hold?.complete();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }
}
