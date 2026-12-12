import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';

/// A floating object on a phone stands on one solid block of the offset
/// colour, [extent] px right and down, the object's own size, with no blur or
/// shadow (contract 3.6). The block is painted outside the object's box, so
/// the layout box is the object alone and it centres and aligns as the object.
class KubusOffsetBlock extends StatelessWidget {
  const KubusOffsetBlock({
    super.key,
    required this.child,
    this.extent = phoneExtent,
    this.blockKey,
  });

  /// The offset of a floating object on a phone.
  static const double phoneExtent = 6;

  final Widget child;
  final double extent;

  /// The key of the block itself, for tests and QA.
  final Key? blockKey;

  /// The offset colour for the current brightness.
  static Color colorOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? KubusProductPalette.offsetBlockDark
          : KubusProductPalette.offsetBlockLight;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      // The object gets the constraints the block's parent gives, unchanged:
      // a tight width stays tight, so a short child (a one-line hint in the
      // search panel) still fills it and the block keeps the object's size.
      fit: StackFit.passthrough,
      children: [
        Positioned(
          left: extent,
          top: extent,
          right: -extent,
          bottom: -extent,
          child: IgnorePointer(
            child: ColoredBox(key: blockKey, color: colorOf(context)),
          ),
        ),
        child,
      ],
    );
  }
}
