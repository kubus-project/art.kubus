import 'package:art_kubus/utils/design_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/qa_font_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);

  testWidgets('phone Studio title reserves its rising ramp below 300 px',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(21),
            child: KubusSquareTitle(
              title: 'Studio',
              stopColor: KubusProductPalette.appMemberLight,
              maxWidth: 300,
            ),
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Studio.'), findsOneWidget);
    final reservation = tester.getSize(
      find.byKey(const ValueKey<String>('kubus_square_title_reservation')),
    );
    expect(reservation.width, lessThanOrEqualTo(300));
    expect(reservation.height, greaterThan(96));
  });
}
