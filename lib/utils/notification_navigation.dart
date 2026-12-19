import 'package:flutter/material.dart';

import '../config/app_destination.dart';
import '../screens/home_updates_screen.dart';

abstract final class NotificationNavigation {
  static bool dispatch(BuildContext context, ResolvedDestination destination) {
    if (destination.uri.path != notificationUpdatesRoutePath) return false;
    openHomeUpdates(context);
    return true;
  }
}
