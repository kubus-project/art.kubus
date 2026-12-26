import '../config/api_keys.dart';
import '../models/qr_scan_result.dart';
import '../models/swap_quote.dart';
import '../models/wallet.dart';
import 'token_amounts.dart';

class MissingWalletToken implements Exception {
  const MissingWalletToken();
}

extension PaymentIntent on QRScanResult {
  // A plain address carries no choice. A payment with no mint requests SOL.
  String? get paymentMint {
    if (tokenMint != null) return tokenMint == 'native' ? '' : tokenMint;
    return rawValue.startsWith('solana:') ? 'native' : null;
  }
}

bool _spendable(TokenAccountHolding account) {
  final state = account.state.trim().toLowerCase();
  return state.isEmpty || state == 'initialized';
}

BigInt spendableUnits(List<TokenAccountHolding> accounts) =>
    accounts.where(_spendable).fold(BigInt.zero,
        (sum, account) => sum + TokenAmounts.parseRawUnits(account.rawAmount));

class SplitTokenBalance implements Exception {
  const SplitTokenBalance();
}

// Keep the associated account first, then the largest balances. Each leg
// must fit a single source. Backtrack if the first choice strands a fee.
Map<String, String>? transferSources(
    List<TokenAccountHolding> accounts, Map<String, BigInt> legs) {
  final remaining = {
    for (final account in accounts.where(_spendable))
      account.address: TokenAmounts.parseRawUnits(account.rawAmount),
  };
  final ordered = accounts.where(_spendable).toList()
    ..sort((a, b) {
      if (a.isAssociatedTokenAccount != b.isAssociatedTokenAccount) {
        return a.isAssociatedTokenAccount ? -1 : 1;
      }
      final bySize = remaining[b.address]!.compareTo(remaining[a.address]!);
      return bySize != 0
          ? bySize
          : a.address.toLowerCase().compareTo(b.address.toLowerCase());
    });
  // At most one distinct source per leg, plus the preferred account.
  final candidates = ordered.take(legs.length + 1);
  final plan = <String, String>{};
  final transfers = legs.entries.toList();
  bool assign(int index) {
    if (index == transfers.length) return true;
    final leg = transfers[index];
    for (final account in candidates) {
      final id = account.address;
      final before = remaining[id]!;
      if (before < leg.value) continue;
      remaining[id] = before - leg.value;
      plan[leg.key] = id;
      if (assign(index + 1)) return true;
      remaining[id] = before;
    }
    return false;
  }

  return assign(0) ? plan : null;
}

extension TransferToken on Token {
  bool get isSol => type == TokenType.native && contractAddress == 'native';
  String get routeMint =>
      isSol ? ApiKeys.wrappedSolMintAddress : contractAddress;

  String transferLabel(Iterable<Token> tokens) {
    if (isSol) return 'SOL';
    if (symbol.toUpperCase() != 'SOL' &&
        !(symbol.toUpperCase() == 'KUB8' &&
            contractAddress != ApiKeys.kub8MintAddress) &&
        !tokens.any((t) =>
            t.symbol == symbol && t.contractAddress != contractAddress)) {
      return symbol;
    }
    String shorten(String mint) => mint.length <= 12
        ? mint
        : '${mint.substring(0, 5)}…${mint.substring(mint.length - 5)}';
    final short = shorten(contractAddress);
    final collision = tokens.any((t) =>
        t.contractAddress != contractAddress &&
        shorten(t.contractAddress) == short);
    return '$symbol (${collision ? contractAddress : short})';
  }

  String displayUnits(BigInt raw) => TokenAmounts.fromRawUnits(raw, decimals);
  BigInt get balanceUnits {
    if (ownedTokenAccounts.isEmpty) {
      return TokenAmounts.fromDouble(balance, decimals);
    }
    return spendableUnits(ownedTokenAccounts);
  }

  String get balanceText =>
      decimals < 0 || decimals > 18 ? '–' : displayUnits(balanceUnits);

  // Each fee is a separate instruction. SOL fees floor to lamports.
  BigInt feeLegUnits(double amount) => isSol
      ? BigInt.from((amount * 1000000000).floorToDouble())
      : TokenAmounts.fromDouble(amount, decimals);

  Map<String, BigInt> transferLegs(BigInt units) {
    final amount = double.parse(displayUnits(units));
    final team = feeLegUnits(amount * ApiKeys.kubusTeamFeePct);
    final treasury = feeLegUnits(amount * ApiKeys.kubusTreasuryFeePct);
    return {
      'primary': units,
      if (team > BigInt.zero) 'team_fee': team,
      if (treasury > BigInt.zero) 'treasury_fee': treasury,
    };
  }

  BigInt feeUnits(BigInt units) =>
      transferLegs(units).values.reduce((a, b) => a + b) - units;

  bool canFund(BigInt units, {int networkFee = 0}) {
    final legs = transferLegs(units);
    final reserve = isSol ? BigInt.from(networkFee * legs.length) : BigInt.zero;
    if (legs.values.reduce((a, b) => a + b) + reserve > balanceUnits) {
      return false;
    }
    return isSol ||
        ownedTokenAccounts.isEmpty ||
        transferSources(ownedTokenAccounts, legs) != null;
  }

  BigInt? enteredUnits(String value) {
    final text = value.trim();
    final amount = double.tryParse(text);
    if (amount == null || !amount.isFinite || amount <= 0) return null;
    try {
      final raw = TokenAmounts.toRawUnits(
          text.startsWith('.') ? '0$text' : text, decimals);
      final built = TokenAmounts.fromDouble(amount, decimals);
      if (!TokenAmounts.fitsInt(raw)) return null;
      return raw == built && raw > BigInt.zero ? raw : null;
    } on TokenAmountException {
      return null;
    }
  }

  String maxSendText({required int networkFee}) {
    if (decimals < 0 || decimals > 18) return '';
    final available = balanceUnits;
    final limit = (BigInt.one << 63) - BigInt.one;
    var low = BigInt.zero;
    var high = available < limit ? available : limit;
    while (low < high) {
      final units = (high + low + BigInt.one) >> 1;
      if (canFund(units, networkFee: networkFee)) {
        low = units;
      } else {
        high = units - BigInt.one;
      }
    }
    // The provider accepts a double. Pick a value that survives that round trip.
    var step = BigInt.one;
    while (low > BigInt.zero) {
      final raw =
          TokenAmounts.fromDouble(double.parse(displayUnits(low)), decimals);
      if (raw <= low && enteredUnits(displayUnits(raw)) == raw) {
        return displayUnits(raw);
      }
      low -= step;
      step *= BigInt.from(2);
    }
    return '0';
  }
}

extension TradeQuote on SwapQuote {
  String get outputText =>
      TokenAmounts.fromRawUnits(BigInt.from(outputAmountRaw), outputDecimals);
  String get minimumText => TokenAmounts.fromRawUnits(
      BigInt.from(minOutputAmountRaw), outputDecimals);

  bool matchesTrade(Token from, Token to, int units, int bps) =>
      inputMint == from.routeMint &&
      outputMint == to.routeMint &&
      inputMint != outputMint &&
      inputDecimals == from.decimals &&
      outputDecimals == to.decimals &&
      inputAmountRaw == units &&
      slippageBps == bps &&
      outputAmountRaw > 0;
}

extension SubmissionFees on WalletTransactionSubmissionResult {
  bool get feeUnknown => metadata['feeUnknown'] == true;

  bool get feeFailed {
    final errors = metadata['partialErrors'] ??
        primaryTransaction.metadata['partialErrors'];
    final status = metadata['feeSettlementStatus'] ??
        primaryTransaction.metadata['feeSettlementStatus'];
    return (errors is Iterable &&
            errors.any(
                (e) => !e.toString().startsWith('History refresh failed'))) ||
        status == 'failed' ||
        status == 'partial' ||
        status == 'partially_settled';
  }
}
