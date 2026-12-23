import 'package:flutter/material.dart';

import 'kubus_mark.dart';

/// The start of the app: the a.k mark on the family ground, and nothing else.
/// It holds still; the start guard in `AppInitializer` decides how long it shows.
class AppLoading extends StatelessWidget {
  const AppLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: const Center(child: KubusBootMark()),
    );
  }
}
