import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'kubus_offset_block.dart';

/// The plate of a dialog that lays out its own content: square, on the ground
/// colour, standing on the offset block as every dialog does.
class KubusDialogPlate extends StatelessWidget {
  const KubusDialogPlate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(),
        clipBehavior: Clip.none,
        insetPadding: const EdgeInsets.all(KubusSpace.s21),
        child: KubusOffsetBlock(
          child: Material(type: MaterialType.transparency, child: child),
        ),
      );
}
