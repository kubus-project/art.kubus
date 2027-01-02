import 'package:flutter/widgets.dart';

/// One resolved image state shared by a profile portrait and its status line.
class ProfilePortraitPhotoVisibility extends InheritedWidget {
  const ProfilePortraitPhotoVisibility({
    super.key,
    required this.photoOnShow,
    required this.onChanged,
    required super.child,
  });

  final bool photoOnShow;
  final ValueChanged<bool> onChanged;

  static bool? photoOnShowOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ProfilePortraitPhotoVisibility>()
      ?.photoOnShow;

  static void report(BuildContext context, bool photoOnShow) {
    context
        .getInheritedWidgetOfExactType<ProfilePortraitPhotoVisibility>()
        ?.onChanged(photoOnShow);
  }

  @override
  bool updateShouldNotify(ProfilePortraitPhotoVisibility oldWidget) =>
      photoOnShow != oldWidget.photoOnShow;
}
