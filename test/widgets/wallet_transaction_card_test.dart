import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

WalletTransaction _buildTransaction({
  required String signature,
  required TransactionType type,
  required TransactionStatus status,
  required WalletTransactionDirection direction,
  WalletTransactionFinality finality = WalletTransactionFinality.unknown,
  int? confirmationCount,
  String token = 'SOL',
  double amount = 1.0,
  String? swapToToken,
  double? swapToAmount,
  List<WalletTransactionAssetChange> assetChanges =
      const <WalletTransactionAssetChange>[],
  List<WalletRelatedTransaction> relatedTransactions =
      const <WalletRelatedTransaction>[],
}) {
  return WalletTransaction(
    id: signature,
    signature: signature,
    type: type,
    status: status,
    direction: direction,
    finality: finality,
    token: token,
    amount: amount,
    timestamp: DateTime(2026, 4, 22, 12, 0, 0),
    fromAddress: 'from-address-123',
    toAddress: 'to-address-456',
    confirmationCount: confirmationCount,
    swapToToken: swapToToken,
    swapToAmount: swapToAmount,
    assetChanges: assetChanges,
    relatedTransactions: relatedTransactions,
  );
}

void main() {
  testWidgets('does not show unknown finality when finality is unknown', (
    tester,
  ) async {
    final tx = _buildTransaction(
      signature: 'sig-unknown-finality',
      type: TransactionType.send,
      status: TransactionStatus.submitted,
      direction: WalletTransactionDirection.outgoing,
      finality: WalletTransactionFinality.unknown,
      confirmationCount: null,
      assetChanges: const <WalletTransactionAssetChange>[
        WalletTransactionAssetChange(
          symbol: 'SOL',
          mint: 'native',
          amount: -1.0,
          isPrimary: true,
          direction: WalletTransactionDirection.outgoing,
          assetKind: WalletTransactionAssetKind.native,
        ),
      ],
    );

    await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));

    expect(find.text('Submitted'), findsOneWidget);
    expect(find.text('Unknown'), findsNothing);
  });

  testWidgets(
    'swap card uses swapTo fallback when incoming asset change is missing',
    (tester) async {
      final tx = _buildTransaction(
        signature: 'sig-swap-fallback',
        type: TransactionType.swap,
        status: TransactionStatus.pending,
        direction: WalletTransactionDirection.swap,
        token: 'SOL',
        amount: 1.25,
        swapToToken: 'USDC',
        swapToAmount: 12.5,
        assetChanges: const <WalletTransactionAssetChange>[
          WalletTransactionAssetChange(
            symbol: 'SOL',
            mint: 'native',
            amount: -1.25,
            isPrimary: true,
            direction: WalletTransactionDirection.outgoing,
            assetKind: WalletTransactionAssetKind.native,
          ),
        ],
      );

      await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));

      expect(find.text('1.25 SOL → 12.5 USDC'), findsOneWidget);
    },
  );

  testWidgets('related transaction row shows its status as a word', (
    tester,
  ) async {
    final tx = _buildTransaction(
      signature: 'sig-related-status',
      type: TransactionType.send,
      status: TransactionStatus.pending,
      direction: WalletTransactionDirection.outgoing,
      relatedTransactions: const <WalletRelatedTransaction>[
        WalletRelatedTransaction(
          signature: 'related-fee-sig',
          label: 'Team fee',
          token: 'KUB8',
          amount: 0.1,
          status: TransactionStatus.failed,
        ),
      ],
      assetChanges: const <WalletTransactionAssetChange>[
        WalletTransactionAssetChange(
          symbol: 'KUB8',
          mint: 'mint-kub8',
          amount: -1.0,
          isPrimary: true,
          direction: WalletTransactionDirection.outgoing,
          assetKind: WalletTransactionAssetKind.spl,
        ),
      ],
    );

    await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));
    await tester.tap(find.byKey(const Key('wallet_transaction_title')));
    await tester.pumpAndSettle();

    expect(find.text('Team fee'), findsOneWidget);
    final failedStatus = tester.widget<Text>(find.text('Failed'));
    expect(failedStatus.style?.color, KubusColorRoles.light.negativeAction);
    expect(find.byType(Chip), findsNothing);
  });

  testWidgets('compact card lays out on a narrow phone without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final tx = _buildTransaction(
      signature: 'sig-narrow-layout',
      type: TransactionType.receive,
      status: TransactionStatus.finalized,
      direction: WalletTransactionDirection.incoming,
      finality: WalletTransactionFinality.finalized,
      confirmationCount: 32,
      token: 'KUB8',
      amount: 1234.5678,
    );

    await tester.pumpWidget(
      _wrap(WalletTransactionCard(transaction: tx, compact: true)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // The title can wrap at enlarged text; it is not truncated.
    final title = tester.widget<Text>(find.text('Received'));
    expect(title.maxLines, isNull);
    expect(title.softWrap, isNot(false));

    // What is over needs no word about its state, and no number of
    // confirmations either; the details have the first.
    expect(find.text('Finalised').hitTestable(), findsNothing);
    expect(find.text('32 confirmations'), findsNothing);
    expect(find.byType(Chip), findsNothing);

    // Amount stays complete when it moves below the title on a phone.
    expect(find.text('+1234.5678 KUB8'), findsOneWidget);
  });

  testWidgets('transaction row uses the send glyph', (tester) async {
    final tx = _buildTransaction(
      signature: 'sig-token-mark',
      type: TransactionType.send,
      status: TransactionStatus.confirmed,
      direction: WalletTransactionDirection.outgoing,
      token: 'SOL',
    );

    await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));

    expect(
      tester.widget<KubusIcon>(find.byType(KubusIcon).first).glyph,
      KubusGlyph.send,
    );
  });

  testWidgets('what happened stays in ink, whatever its kind', (tester) async {
    for (final (type, glyph, title) in <(TransactionType, KubusGlyph, String)>[
      (TransactionType.send, KubusGlyph.send, 'Sent'),
      (TransactionType.receive, KubusGlyph.download, 'Received'),
      (TransactionType.stake, KubusGlyph.lock, 'Staked'),
    ]) {
      final tx = _buildTransaction(
        signature: 'sig-${type.name}',
        type: type,
        status: TransactionStatus.confirmed,
        direction: WalletTransactionDirection.outgoing,
      );

      await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));

      final icon = tester.widget<KubusIcon>(find.byType(KubusIcon).first);
      expect(icon.glyph, glyph);
      expect(icon.color, isNull);
      expect(find.text(title), findsOneWidget);
      final amount = tester
          .widget<Text>(find.byKey(const Key('wallet_transaction_amount')));
      expect(
        amount.style?.color,
        KubusFamilyType.of(tester.element(find.text(title))).body.color,
      );
    }
  });

  testWidgets('amounts end on one line at the right, short or long', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Column(
      children: <Widget>[
        for (final amount in <double>[1, 128.5, 1234567.123456])
          WalletTransactionCard(
            transaction: _buildTransaction(
              signature: 'sig-$amount',
              type: TransactionType.receive,
              status: TransactionStatus.finalized,
              direction: WalletTransactionDirection.incoming,
              token: 'K',
              amount: amount,
            ),
          ),
      ],
    )));

    expect(tester.takeException(), isNull);
    final amounts = find.byKey(const Key('wallet_transaction_amount'));
    expect(amounts, findsNWidgets(3));
    final edges = <double>{
      for (var i = 0; i < 3; i++) tester.getTopRight(amounts.at(i)).dx,
    };
    expect(edges, hasLength(1));
    // Beside the name while there is room, below it when there is not. The
    // name keeps the left edge either way.
    final titles = find.byKey(const Key('wallet_transaction_title'));
    expect(<double>{
      for (var i = 0; i < 3; i++) tester.getTopLeft(titles.at(i)).dx,
    }, hasLength(1));
    expect(tester.getCenter(amounts.at(1)).dy,
        closeTo(tester.getCenter(titles.at(1)).dy, 1));
    expect(find.text('+1234567.123456 K'), findsOneWidget);
    expect(tester.getTopLeft(amounts.at(2)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(titles.at(2)).dy));
  });

  testWidgets('expanded signature row shows the full wrapping value', (
    tester,
  ) async {
    const longSignature =
        '5x7Qk2mNqL9vTbYcWd3RfHgJ4pZaSeD6uVnB8oXiC1tMgKrEyPwQ2';
    final tx = _buildTransaction(
      signature: longSignature,
      type: TransactionType.send,
      status: TransactionStatus.confirmed,
      direction: WalletTransactionDirection.outgoing,
    );

    await tester.pumpWidget(_wrap(WalletTransactionCard(transaction: tx)));
    await tester.tap(find.byKey(const Key('wallet_transaction_title')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final signature = tester.widget<Text>(find.text(longSignature));
    expect(signature.maxLines, isNull);
    expect(signature.softWrap, isNot(false));
  });
}
