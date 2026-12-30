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

  testWidgets('with large text the value stands whole under its name',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 318,
            child: Material(
              child: WalletStatusRow(
                  label: 'Signing', value: 'Not available', ruled: true),
            ),
          ),
        ),
      ),
    ));
    final name = tester.getRect(find.text('Signing'));
    final value = tester.getRect(find.text('Not available'));
    expect(value.left, name.left);
    expect(value.top, greaterThanOrEqualTo(name.bottom));
  });
}
