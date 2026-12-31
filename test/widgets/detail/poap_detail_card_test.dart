import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:art_kubus/widgets/common/kubus_stock_icon.dart';
import 'package:art_kubus/widgets/detail/detail_shell_primitives.dart';
import 'package:art_kubus/widgets/detail/poap_detail_card.dart';

void main() {
  Future<void> show(WidgetTester tester, PoapDetailCard card) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));

  PoapDetailCard card({
    bool claimed = false,
    String? hint,
    String? eligibility = 'Visit required',
    String? rarity,
  }) =>
      PoapDetailCard(
        title: 'Night of light',
        stateLabel: claimed ? 'Claimed' : 'Ready to record',
        eligibilityLabel: eligibility,
        eligibilityHint: hint,
        rarityLabel: rarity,
        isClaimed: claimed,
        claimActionLabel: 'Save',
        claimingActionLabel: 'Saving',
      );

  testWidgets('a sentence about what is missing is said once', (tester) async {
    await show(tester, card(hint: 'Confirm your visit at the venue.'));

    expect(find.textContaining('Confirm your visit'), findsOneWidget);
    expect(find.textContaining('Visit required'), findsNothing);
    expect(find.textContaining('Ready to record'), findsNothing);
  });

  testWidgets('without a sentence the short word stands alone', (tester) async {
    await show(tester, card());

    expect(find.textContaining('Visit required'), findsOneWidget);
    expect(find.textContaining('Ready to record'), findsNothing);
  });

  testWidgets('a claimed record says so, whatever else is known',
      (tester) async {
    await show(
      tester,
      card(claimed: true, eligibility: 'Already recorded', rarity: 'Rare'),
    );

    expect(find.textContaining('Claimed'), findsOneWidget);
    expect(find.textContaining('Already recorded'), findsNothing);
    expect(find.textContaining('Rare'), findsOneWidget);
  });

  testWidgets('badge facts are plain lines eight pixels apart', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 240,
            child: DetailContextCluster(
              items: [
                DetailContextItem(
                  icon: Icons.star,
                  value: 'Rare',
                  label: 'badge',
                ),
                DetailContextItem(
                  icon: Icons.check,
                  value: '3',
                  label: 'visits',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final cluster = find.byType(DetailContextCluster);
    final first = find.text('Rare badge');
    final second = find.text('3 visits');
    expect(
      find.descendant(of: cluster, matching: find.byType(Container)),
      findsNothing,
    );
    expect(
      find.descendant(of: cluster, matching: find.byType(KubusStockIcon)),
      findsNothing,
    );
    expect(
      tester.getTopLeft(second).dy - tester.getBottomLeft(first).dy,
      8,
    );
  });
}
