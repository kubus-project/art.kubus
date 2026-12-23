import 'dart:io';
import 'dart:ui' as ui;

import 'package:art_kubus/models/achievement_progress.dart';
import 'package:art_kubus/models/achievements.dart' as backend;
import 'package:art_kubus/providers/task_provider.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

backend.AchievementDefinition badgeDefinition(
  String code,
  String category,
  String rarity,
  int needed, {
  String? title,
  double kub8 = 0,
}) =>
    backend.AchievementDefinition(
      code: code,
      title: title ?? code.replaceAll('_', ' '),
      description: 'Server words for $code',
      category: category,
      rarity: rarity,
      requiredCount: needed,
      kub8Reward: kub8,
    );

/// The badges the server sends today: the four series that count something.
final List<backend.AchievementDefinition> badgeDefinitions = [
  badgeDefinition('first_discovery', 'discovery', 'common', 1),
  badgeDefinition('art_explorer', 'discovery', 'uncommon', 10),
  badgeDefinition('art_master', 'discovery', 'rare', 50),
  badgeDefinition('art_legend', 'discovery', 'epic', 100),
  badgeDefinition('street_art_spotter', 'street_art', 'common', 1),
  badgeDefinition('street_art_scout', 'street_art', 'uncommon', 5),
  badgeDefinition('street_art_curator', 'street_art', 'rare', 25),
  badgeDefinition('street_art_patron', 'street_art', 'legendary', 100),
  badgeDefinition('first_ar_view', 'ar', 'common', 1),
  badgeDefinition('ar_enthusiast', 'ar', 'rare', 25),
  badgeDefinition('ar_pro', 'ar', 'epic', 100),
  badgeDefinition('first_post', 'community', 'common', 1),
  badgeDefinition('first_comment', 'community', 'common', 1),
  badgeDefinition('first_like', 'community', 'common', 1),
  badgeDefinition('commentator', 'community', 'uncommon', 50),
  badgeDefinition('popular_creator', 'community', 'rare', 50),
  badgeDefinition('influencer', 'community', 'epic', 100),
  badgeDefinition('community_builder', 'community', 'epic', 50),
];

/// What another lane adds to the server.
final List<backend.AchievementDefinition> comingDefinitions = [
  badgeDefinition('good_eye', 'discovery', 'common', 5),
  badgeDefinition('art_museum', 'discovery', 'legendary', 1000),
];

/// The event badges, which the server keeps inactive for now.
final List<backend.AchievementDefinition> eventDefinitions = [
  badgeDefinition('event_attendee', 'events', 'rare', 1),
  badgeDefinition('gallery_visitor', 'events', 'epic', 1),
  badgeDefinition('workshop_participant', 'events', 'epic', 1),
];

const Map<String, int> _done = {
  'first_discovery': 3,
  'good_eye': 3,
  'art_explorer': 4,
  'art_master': 5,
  'first_ar_view': 5,
  'first_like': 6,
  'first_comment': 6,
  'first_post': 9,
  'street_art_spotter': 9,
  'street_art_scout': 18,
};

/// The account of the approved drawing: the day each badge was earned, and how
/// far the way to the others is walked. [also] are earned on later days.
List<AchievementProgress> drawnProgress({
  List<String> also = const [],
}) =>
    [
      for (final definition in [...badgeDefinitions, ...comingDefinitions])
        AchievementProgress(
          achievementId: definition.code,
          currentProgress: _done.containsKey(definition.code) ||
                  also.contains(definition.code)
              ? definition.requiredCount
              : const {
                    'art_legend': 62,
                    'art_museum': 62,
                    'street_art_curator': 7,
                    'street_art_patron': 7,
                    'ar_enthusiast': 4,
                    'ar_pro': 4,
                    'commentator': 12,
                    'influencer': 9,
                    'popular_creator': 6,
                    'community_builder': 3,
                  }[definition.code] ??
                  0,
          isCompleted: _done.containsKey(definition.code) ||
              also.contains(definition.code),
          completedDate: also.contains(definition.code)
              ? DateTime.utc(2026, 12, 20, 12)
              : definition.code == 'street_art_scout'
                  ? DateTime.utc(2026, 12, 18, 12)
                  : _done.containsKey(definition.code)
                      ? DateTime.utc(2026, 11, _done[definition.code]!, 12)
                      : null,
        ),
    ];

/// Every badge of [definitions] earned.
List<AchievementProgress> allEarned(
  List<backend.AchievementDefinition> definitions,
) =>
    [
      for (final (index, definition) in definitions.indexed)
        AchievementProgress(
          achievementId: definition.code,
          currentProgress: definition.requiredCount,
          isCompleted: true,
          completedDate: DateTime.utc(2026, 11, 1 + index % 28, 12),
        ),
    ];

/// A provider whose numbers the test sets.
class BadgeTasks extends TaskProvider {
  BadgeTasks({
    this.status = AchievementHydrationStatus.ready,
    this.definitions = const [],
    this.progress = const [],
  });

  AchievementHydrationStatus status;
  List<backend.AchievementDefinition> definitions;
  List<AchievementProgress> progress;
  int refreshes = 0;
  double kub8 = 0;

  @override
  double get totalKub8Earned => kub8;

  @override
  bool get hasBackendAchievementDefinitions => definitions.isNotEmpty;

  @override
  AchievementHydrationStatus get achievementHydrationStatus => status;

  @override
  List<backend.AchievementDefinition> get achievementDefinitions => definitions;

  @override
  List<AchievementProgress> get achievementProgress => progress;

  @override
  bool get isLoading => status == AchievementHydrationStatus.loading;

  @override
  Future<void> refreshAchievementsForCurrentUser() async {
    refreshes++;
  }

  void change() => notifyListeners();
}

/// Writes what is on screen to `KUBUS_VISUAL_OUT`, when it names a folder.
Future<void> writeFrame(WidgetTester tester, String name) async {
  final out = Platform.environment['KUBUS_VISUAL_OUT'];
  if (out == null || out.isEmpty) return;
  final view = RendererBinding.instance.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(
      Offset.zero & tester.view.physicalSize,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    Directory(out).createSync(recursive: true);
    File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
