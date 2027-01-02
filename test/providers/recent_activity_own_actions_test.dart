import 'package:art_kubus/providers/recent_activity_provider.dart';
import 'package:art_kubus/services/account_identity.dart';
import 'package:art_kubus/services/user_action_logger.dart';
import 'package:art_kubus/services/user_action_service.dart';
import 'package:art_kubus/utils/app_language.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const said = <String, Map<String, (String, String)>>{
    'en': {
      'post_like': ('Post liked', 'A wall in the rain'),
      'post_create': ('Post created', 'My first post'),
      'post_save': ('Saved item', 'A wall in the rain'),
      'artwork_like': ('You liked Blue tile', 'Ana Kos'),
      'artwork_save': ('Saved Blue tile', 'Ana Kos'),
      'institution_save': ('Saved City Museum', 'Ljubljana'),
      'follow_named': ('You follow City Museum', ''),
      'follow_nameless': ('Following', ''),
    },
    'sl': {
      'post_like': ('Objava je všečkana', 'A wall in the rain'),
      'post_create': ('Objava ustvarjena', 'My first post'),
      'post_save': ('Shranjen vnos', 'A wall in the rain'),
      'artwork_like': ('Všeč ti je: Blue tile', 'Ana Kos'),
      'artwork_save': ('Shranjeno: Blue tile', 'Ana Kos'),
      'institution_save': ('Shranjeno: City Museum', 'Ljubljana'),
      'follow_named': ('Slediš: City Museum', ''),
      'follow_nameless': ('Slediš', ''),
    },
  };

  for (final language in said.keys) {
    test('what a person did reads as their own doing, in $language', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      AccountIdentity.setAccountKey('own-actions-$language');
      addTearDown(() => AccountIdentity.setAccountKey(''));
      AppLanguage.code = language;
      addTearDown(() => AppLanguage.code = 'en');

      await UserActionLogger.logPostLike(
        postId: 'post_like',
        authorName: 'Ana Kos',
        postContent: 'A wall in the rain',
      );
      await UserActionLogger.logPostCreated(
        postId: 'post_create',
        content: 'My first post',
      );
      await UserActionLogger.logPostSave(
        postId: 'post_save',
        postContent: 'A wall in the rain',
        authorName: 'Ana Kos',
      );
      await UserActionLogger.logArtworkLike(
        artworkId: 'artwork_like',
        artworkTitle: 'Blue tile',
        artistName: 'Ana Kos',
      );
      await UserActionLogger.logArtworkSave(
        artworkId: 'artwork_save',
        artworkTitle: 'Blue tile',
        artistName: 'Ana Kos',
      );
      await UserActionLogger.logInstitutionSave(
        institutionId: 'institution_save',
        institutionName: 'City Museum',
        place: 'Ljubljana',
      );
      await UserActionLogger.logFollow(
        walletAddress: 'follow_named',
        displayName: 'City Museum',
      );
      await UserActionLogger.logFollow(walletAddress: '');

      final provider = RecentActivityProvider();
      addTearDown(provider.dispose);
      final rows = await UserActionService().getRecentActions();
      expect(rows, hasLength(8));
      expect(
        {
          for (final row in rows)
            () {
              final target = row['metadata'] as Map<String, dynamic>;
              final id = target['targetId'] ?? target['institutionId'];
              return '${id ?? (target['userId'] == '' ? 'follow_nameless' : target['userId'])}';
            }(): () {
              final shown = provider.mapRowForTesting(row)!;
              return (shown.title, shown.description);
            }(),
        },
        said[language],
      );
    });
  }
}
