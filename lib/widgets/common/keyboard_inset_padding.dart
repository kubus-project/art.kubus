import 'package:art_kubus/utils/keyboard_inset_resolver.dart';
import 'package:flutter/material.dart';

class KeyboardInsetPadding extends StatelessWidget {
  const KeyboardInsetPadding({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final keyboardInset = KeyboardInsetResolver.effectiveBottomInset(context);
    return AnimatedPadding(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: child,
    );
  }
}
