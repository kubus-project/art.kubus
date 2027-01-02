import '../utils/record_values.dart';

class AchievementProgress {
  final String achievementId;
  final int currentProgress;
  final bool isCompleted;
  final DateTime? completedDate;

  const AchievementProgress({
    required this.achievementId,
    required this.currentProgress,
    required this.isCompleted,
    this.completedDate,
  });

  /// One record of the server's answer.
  factory AchievementProgress.fromResponse(Map<String, dynamic> json) {
    final completed = json['isCompleted'] ?? json['is_completed'];
    return AchievementProgress(
      achievementId:
          (json['achievementCode'] ?? json['achievement_code'] ?? json['code'])
              .toString(),
      currentProgress: countOf(
        json['currentProgress'] ?? json['current_progress'] ?? json['progress'],
      ),
      isCompleted: completed is num
          ? completed != 0
          : const {'true', '1', 'yes'}
              .contains(completed?.toString().trim().toLowerCase()),
      completedDate: RecordValues.date(
        json['completedAt'] ?? json['completed_at'],
        trim: false,
      ),
    );
  }

  /// One record as [toSaved] wrote it.
  factory AchievementProgress.fromSaved(Map<String, dynamic> json) {
    return AchievementProgress(
      achievementId: json['achievementId']?.toString() ?? '',
      currentProgress: countOf(json['currentProgress']),
      isCompleted: json['isCompleted'] == true,
      completedDate: RecordValues.date(json['completedDate'], trim: false),
    );
  }

  Map<String, dynamic> toSaved() => <String, dynamic>{
        'achievementId': achievementId,
        'currentProgress': currentProgress,
        'isCompleted': isCompleted,
        'completedDate': completedDate?.toIso8601String(),
      };

  /// A fraction is cut off, never rounded up to a count not reached.
  static int countOf(Object? raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }
}
