import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

part 'kubus_margin_scroll_state.dart';

/// Lets unused ground hand scrolling to the nearest visible vertical viewport.
class KubusMarginScroll extends StatefulWidget {
  const KubusMarginScroll({
    super.key,
    required this.child,
    this.excludedRect,
  });

  final Widget child;
  final Rect? excludedRect;

  static bool hasAncestor(BuildContext context) =>
      context.findAncestorStateOfType<_KubusMarginScrollState>() != null;

  @override
  State<KubusMarginScroll> createState() => _KubusMarginScrollState();
}
