import '../config/config.dart';
import '../models/recent_activity.dart';

bool isNotificationActivity(RecentActivity activity) =>
    !activity.isUserAction &&
    AppConfig.allowsDestination(AppDestination.resolve(activity));
