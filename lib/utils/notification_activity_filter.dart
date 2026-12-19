import '../config/config.dart';
import '../models/recent_activity.dart';

bool isNotificationActivity(RecentActivity activity) =>
    !activity.isUserAction &&
    AppConfig.allowsDestination(AppDestination.resolve(activity));

bool shouldShowHomeUpdatesUnavailableInFallback({
  required bool isIpfsFallbackMode,
  required int activityCount,
}) =>
    isIpfsFallbackMode && activityCount == 0;
