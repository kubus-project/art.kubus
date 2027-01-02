import 'package:flutter/material.dart';

/// Lets a sideways row run on [bleed] past its own edges, into the page's margin.
class SideBleedClipper extends CustomClipper<Rect> {
  const SideBleedClipper(this.bleed);

  final double bleed;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(-bleed, 0, size.width + bleed, size.height);

  @override
  bool shouldReclip(SideBleedClipper oldClipper) => oldClipper.bleed != bleed;
}
