import '../utils/token_amounts.dart';

enum TokenType { native, erc20, nft, governance }

enum TransactionType { send, receive, swap, stake, unstake, governanceVote }

enum TransactionStatus { submitted, pending, confirmed, finalized, failed }

enum WalletTransactionDirection { incoming, outgoing, swap, self, neutral }

enum WalletTransactionAssetKind { native, spl, unknown }

enum WalletTransactionFinality { unknown, processed, confirmed, finalized }

class TokenAccountHolding {
  final String address;
  final String rawAmount;
  final double balance;
  final int decimals;
  final String state;
  final bool isAssociatedTokenAccount;

  const TokenAccountHolding({
    required this.address,
    required this.rawAmount,
    required this.balance,
    required this.decimals,
    this.state = 'unknown',
    this.isAssociatedTokenAccount = false,
  });

  /// A frozen account holds its units but cannot send them.
  bool get isSpendable {
    final known = state.trim().toLowerCase();
    return known.isEmpty || known == 'initialized';
  }
}

class Token {
  final String id;
  final String name;
  final String symbol;
  final TokenType type;
  final double balance;
  final double value;
  final String contractAddress;
  final int decimals;
  final String network;
  final List<TokenAccountHolding> ownedTokenAccounts;

  Token({
    required this.id,
    required this.name,
    required this.symbol,
    required this.type,
    required this.balance,
    required this.value,
    required this.contractAddress,
    this.decimals = 18,
    required this.network,
    this.ownedTokenAccounts = const [],
  });
}

class WalletTransactionAssetChange {
  const WalletTransactionAssetChange({
    required this.symbol,
    this.mint,
    this.decimals,
    this.assetKind = WalletTransactionAssetKind.unknown,
    required this.amount,
    this.direction = WalletTransactionDirection.neutral,
    this.isFee = false,
    this.isPrimary = false,
    this.label,
    this.counterparty,
  });

  final String symbol;
  final String? mint;
  final int? decimals;
  final WalletTransactionAssetKind assetKind;
  final double amount;
  final WalletTransactionDirection direction;
  final bool isFee;
  final bool isPrimary;
  final String? label;
  final String? counterparty;

  double get absoluteAmount => amount.abs();
  bool get isIncoming => amount > 0;
  bool get isNative =>
      assetKind == WalletTransactionAssetKind.native ||
      symbol.toUpperCase() == 'SOL';
}

class WalletRelatedTransaction {
  const WalletRelatedTransaction({
    required this.signature,
    required this.label,
    this.token,
    this.tokenMint,
    this.amount,
    this.status = TransactionStatus.pending,
    this.explorerUrl,
    this.metadata = const {},
  });

  final String signature;
  final String label;
  final String? token;
  final String? tokenMint;
  final double? amount;
  final TransactionStatus status;
  final String? explorerUrl;
  final Map<String, dynamic> metadata;

  WalletRelatedTransaction copyWith({
    String? signature,
    String? label,
    String? token,
    String? tokenMint,
    double? amount,
    TransactionStatus? status,
    String? explorerUrl,
    Map<String, dynamic>? metadata,
  }) {
    return WalletRelatedTransaction(
      signature: signature ?? this.signature,
      label: label ?? this.label,
      token: token ?? this.token,
      tokenMint: tokenMint ?? this.tokenMint,
      amount: amount ?? this.amount,
      status: status ?? this.status,
      explorerUrl: explorerUrl ?? this.explorerUrl,
      metadata: metadata ?? this.metadata,
    );
  }
}

class WalletTransactionSubmissionResult {
  const WalletTransactionSubmissionResult({
    required this.primaryTransaction,
    this.metadata = const {},
  });

  final WalletTransaction primaryTransaction;
  final Map<String, dynamic> metadata;

  String get primarySignature => primaryTransaction.signature;
}

class WalletTransaction {
  final String id;
  final String signature;
  final String? explorerUrl;
  final TransactionType type;
  final TransactionStatus status;
  final WalletTransactionDirection direction;
  final WalletTransactionFinality finality;
  final String token;
  final String? tokenMint;
  final WalletTransactionAssetKind assetKind;
  final double amount;
  final double? amountIn;
  final double? amountOut;
  final double? netAmount;
  final String? primaryCounterparty;
  final String? fromAddress;
  final String? toAddress;
  final DateTime timestamp;
  final int? slot;
  final int? confirmationCount;
  final int? lastValidBlockHeight;
  final bool isOptimistic;
  final double? feeAmount;
  final String feeToken;
  final String? feeTokenMint;
  final double? gasUsed;
  final double? gasFee;
  final String? swapToToken;
  final double? swapToAmount;
  final List<WalletTransactionAssetChange> assetChanges;
  final List<WalletRelatedTransaction> relatedTransactions;
  final Map<String, dynamic> metadata;

  WalletTransaction({
    required this.id,
    required this.signature,
    this.explorerUrl,
    required this.type,
    required this.status,
    this.direction = WalletTransactionDirection.neutral,
    this.finality = WalletTransactionFinality.unknown,
    required this.token,
    this.tokenMint,
    this.assetKind = WalletTransactionAssetKind.unknown,
    required this.amount,
    this.amountIn,
    this.amountOut,
    this.netAmount,
    this.primaryCounterparty,
    this.fromAddress,
    this.toAddress,
    required this.timestamp,
    this.slot,
    this.confirmationCount,
    this.lastValidBlockHeight,
    this.isOptimistic = false,
    this.feeAmount,
    this.feeToken = 'SOL',
    this.feeTokenMint,
    this.gasUsed,
    this.gasFee,
    this.swapToToken,
    this.swapToAmount,
    this.assetChanges = const [],
    this.relatedTransactions = const [],
    this.metadata = const {},
  });

  WalletTransactionAssetChange? get primaryAssetChange {
    for (final change in assetChanges) {
      if (change.isPrimary && !change.isFee) {
        return change;
      }
    }
    WalletTransactionAssetChange? candidate;
    for (final change in assetChanges) {
      if (change.isFee) continue;
      if (candidate == null ||
          change.absoluteAmount > candidate.absoluteAmount) {
        candidate = change;
      }
    }
    return candidate;
  }

  bool get isLinkedSecondaryAction =>
      metadata['isLinkedSecondaryAction'] == true;
  String get shortSignature {
    if (signature.length <= 16) return signature;
    return '${signature.substring(0, 8)}...${signature.substring(signature.length - 6)}';
  }

  int? get activityDecimals {
    for (final change in assetChanges) {
      if (!change.isFee && tokenMint != null && tokenMint == change.mint) {
        return change.decimals;
      }
    }
    return primaryAssetChange?.decimals ?? (tokenMint == 'native' ? 9 : null);
  }

  String get activityAmount =>
      TokenAmounts.formatActivity(amount, activityDecimals);

  String get formattedAmount {
    if (type == TransactionType.swap &&
        swapToToken != null &&
        swapToAmount != null) {
      final incoming = assetChanges.where((c) => c.isIncoming && !c.isFee);
      final output = TokenAmounts.formatActivity(
          swapToAmount!, incoming.isEmpty ? null : incoming.first.decimals);
      return '$activityAmount $token → $output $swapToToken';
    }

    final signedAmount = switch (direction) {
      WalletTransactionDirection.incoming => amount,
      WalletTransactionDirection.outgoing => -amount,
      WalletTransactionDirection.self => amount,
      WalletTransactionDirection.swap => amount,
      WalletTransactionDirection.neutral => netAmount ?? amount,
    };
    final sign = direction == WalletTransactionDirection.self
        ? ''
        : signedAmount > 0
            ? '+'
            : signedAmount < 0
                ? '-'
                : '';
    return '$sign${TokenAmounts.formatActivity(signedAmount.abs(), activityDecimals)}';
  }

  String get shortAddress {
    final candidate = switch (direction) {
      WalletTransactionDirection.incoming => fromAddress ?? primaryCounterparty,
      WalletTransactionDirection.outgoing => toAddress ?? primaryCounterparty,
      WalletTransactionDirection.swap => primaryCounterparty,
      WalletTransactionDirection.self => toAddress ?? fromAddress,
      WalletTransactionDirection.neutral =>
        primaryCounterparty ?? toAddress ?? fromAddress,
    };
    if (candidate == null || candidate.isEmpty) {
      return '';
    }
    if (candidate.length <= 12) {
      return candidate;
    }
    return '${candidate.substring(0, 6)}...${candidate.substring(candidate.length - 4)}';
  }

  WalletTransaction copyWith({
    String? id,
    String? signature,
    String? explorerUrl,
    TransactionType? type,
    TransactionStatus? status,
    WalletTransactionDirection? direction,
    WalletTransactionFinality? finality,
    String? token,
    String? tokenMint,
    WalletTransactionAssetKind? assetKind,
    double? amount,
    double? amountIn,
    double? amountOut,
    double? netAmount,
    String? primaryCounterparty,
    String? fromAddress,
    String? toAddress,
    DateTime? timestamp,
    int? slot,
    int? confirmationCount,
    int? lastValidBlockHeight,
    bool? isOptimistic,
    double? feeAmount,
    String? feeToken,
    String? feeTokenMint,
    double? gasUsed,
    double? gasFee,
    String? swapToToken,
    double? swapToAmount,
    List<WalletTransactionAssetChange>? assetChanges,
    List<WalletRelatedTransaction>? relatedTransactions,
    Map<String, dynamic>? metadata,
  }) {
    return WalletTransaction(
      id: id ?? this.id,
      signature: signature ?? this.signature,
      explorerUrl: explorerUrl ?? this.explorerUrl,
      type: type ?? this.type,
      status: status ?? this.status,
      direction: direction ?? this.direction,
      finality: finality ?? this.finality,
      token: token ?? this.token,
      tokenMint: tokenMint ?? this.tokenMint,
      assetKind: assetKind ?? this.assetKind,
      amount: amount ?? this.amount,
      amountIn: amountIn ?? this.amountIn,
      amountOut: amountOut ?? this.amountOut,
      netAmount: netAmount ?? this.netAmount,
      primaryCounterparty: primaryCounterparty ?? this.primaryCounterparty,
      fromAddress: fromAddress ?? this.fromAddress,
      toAddress: toAddress ?? this.toAddress,
      timestamp: timestamp ?? this.timestamp,
      slot: slot ?? this.slot,
      confirmationCount: confirmationCount ?? this.confirmationCount,
      lastValidBlockHeight: lastValidBlockHeight ?? this.lastValidBlockHeight,
      isOptimistic: isOptimistic ?? this.isOptimistic,
      feeAmount: feeAmount ?? this.feeAmount,
      feeToken: feeToken ?? this.feeToken,
      feeTokenMint: feeTokenMint ?? this.feeTokenMint,
      gasUsed: gasUsed ?? this.gasUsed,
      gasFee: gasFee ?? this.gasFee,
      swapToToken: swapToToken ?? this.swapToToken,
      swapToAmount: swapToAmount ?? this.swapToAmount,
      assetChanges: assetChanges ?? this.assetChanges,
      relatedTransactions: relatedTransactions ?? this.relatedTransactions,
      metadata: metadata ?? this.metadata,
    );
  }
}

class Wallet {
  final String id;
  final String address;
  final String name;
  final String network;
  final List<Token> tokens;
  final List<WalletTransaction> transactions;
  final double totalValue;

  Wallet({
    required this.id,
    required this.address,
    required this.name,
    required this.network,
    this.tokens = const [],
    this.transactions = const [],
    required this.totalValue,
  });
}
