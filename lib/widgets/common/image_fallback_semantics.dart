import 'package:flutter/widgets.dart';

Widget fallbackImageSemantics(
  Widget child,
  String? label, {
  required bool exclude,
}) {
  if (exclude) return ExcludeSemantics(child: child);
  if (label == null) return child;
  return Semantics(
    image: true,
    label: label,
    child: ExcludeSemantics(child: child),
  );
}
