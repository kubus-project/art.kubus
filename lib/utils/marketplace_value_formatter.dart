class MarketplaceValueFormatter {
  static String formatAmount(double amount) {
    final rounded = amount.roundToDouble();
    if (rounded == amount) {
      return rounded.toInt().toString();
    }
    return amount.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }
}
