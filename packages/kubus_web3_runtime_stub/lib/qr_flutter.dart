import 'package:flutter/material.dart';
import 'web3_unavailable_error.dart';

class QrVersions {
  static const int auto = -1;
}

class QrEyeStyle {
  const QrEyeStyle({required this.color});
  final Color color;
}

class QrDataModuleStyle {
  const QrDataModuleStyle({required this.color});
  final Color color;
}

class QrImageView extends StatelessWidget {
  const QrImageView({
    super.key,
    required this.data,
    this.version = QrVersions.auto,
    this.size = 200,
    this.backgroundColor,
    this.eyeStyle,
    this.dataModuleStyle,
    this.errorStateBuilder,
  });
  final String data;
  final int version;
  final double size;
  final Color? backgroundColor;
  final QrEyeStyle? eyeStyle;
  final QrDataModuleStyle? dataModuleStyle;
  final Widget Function(BuildContext, Object?)? errorStateBuilder;

  @override
  Widget build(BuildContext context) => web3Unavailable('QrImageView.build');
}
