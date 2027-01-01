import 'package:kubus_web3_runtime/solana.dart' show Ed25519HDPublicKey;

import '../utils/token_amounts.dart';

/// Represents the structured data embedded inside a scanned QR payload.
class QRScanResult {
  final String address;
  final double? amount;
  final String? amountText;
  final String? tokenMint;
  final String? label;
  final String? message;
  final String rawValue;

  const QRScanResult({
    required this.address,
    this.amount,
    this.amountText,
    this.tokenMint,
    this.label,
    this.message,
    required this.rawValue,
  });

  bool get hasAmount => displayAmountText != null;

  /// The exact plain decimal from the QR, or Send's shared fallback format for
  /// a result constructed with a numeric amount.
  String? get displayAmountText {
    final sourceText = amountText;
    if (sourceText != null) {
      return _isPositiveDecimal(sourceText) ? sourceText : null;
    }
    final fallback = amount;
    if (fallback == null || !fallback.isFinite || fallback <= 0) return null;
    return TokenAmounts.formatActivity(fallback);
  }

  static QRScanResult? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('solana:')) {
      return _parseSolanaUri(trimmed);
    }

    if (_isValidSolanaAddress(trimmed)) {
      return QRScanResult(address: trimmed, rawValue: trimmed);
    }

    return null;
  }

  static QRScanResult? _parseSolanaUri(String value) {
    try {
      final uri = Uri.parse(value);
      var address = uri.path;

      if ((address.isEmpty || address == '/') && uri.host.isNotEmpty) {
        address = uri.host;
      }

      if (address.isEmpty || !_isValidSolanaAddress(address)) {
        return null;
      }

      final amountParam =
          uri.queryParameters['amount'] ?? uri.queryParameters['amt'];
      final amountText = amountParam;
      final parsedAmount =
          _isPositiveDecimal(amountText) ? double.tryParse(amountText!) : null;

      return QRScanResult(
        address: address,
        amount: parsedAmount,
        amountText: amountText,
        tokenMint: uri.queryParameters['spl-token'],
        label: uri.queryParameters['label'],
        message: uri.queryParameters['message'] ?? uri.queryParameters['memo'],
        rawValue: value,
      );
    } catch (_) {
      return null;
    }
  }

  static final RegExp _plainDecimalPattern = RegExp(r'^\d+(?:\.\d+)?$');

  static bool _isPositiveDecimal(String? value) =>
      value != null &&
      _plainDecimalPattern.hasMatch(value) &&
      RegExp(r'[1-9]').hasMatch(value);

  static bool _isValidSolanaAddress(String value) {
    try {
      Ed25519HDPublicKey.fromBase58(value);
      return true;
    } catch (_) {
      return false;
    }
  }
}
