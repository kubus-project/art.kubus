import 'package:art_kubus/widgets/wallet_custody_status_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a value of the wallet ends on the edge of its row',
      (tester) async {
    for (final width in <double>[348, 760]) {
      await tester.pumpWidget(MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: const Material(
              child: WalletStatusRow(
                  label: 'Network', value: 'devnet', ruled: true),
            ),
          ),
        ),
      ));
      expect(tester.getTopRight(find.text('devnet')).dx, width);
      expect(tester.getTopLeft(find.text('Network')).dx, 0);
    }
  });
}
