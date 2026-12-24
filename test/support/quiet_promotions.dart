import 'package:art_kubus/providers/promotion_provider.dart';

/// Paid promotion is not part of these visits: its switch is never read.
class QuietPromotions extends PromotionProvider {
  @override
  Future<void> loadConfig({bool force = false}) async {}
}

/// Paid promotion with a fixed answer to its switch, without a request.
class SwitchedPromotions extends QuietPromotions {
  SwitchedPromotions({required bool open}) : _open = open;

  final bool _open;

  @override
  bool get isOpen => _open;
}
