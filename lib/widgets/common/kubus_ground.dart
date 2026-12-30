import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';

/// A ground with controls on it. The marks of the keyboard, the pointer and a
/// press are painted on the nearest [Material]; a plain [ColoredBox] between
/// that and the controls covers them, so this ground brings its own.
class KubusGround extends StatelessWidget {
  const KubusGround({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: KubusFamilyColors.of(context).ground,
        child: Material(
          type: MaterialType.transparency,
          textStyle: DefaultTextStyle.of(context).style,
          child: child,
        ),
      );
}
