import 'package:art_kubus/community/community_post_text_limits.dart';
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/community/community_upload_feedback.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/l10n/app_localizations_en.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('post text policy', () {
    test('the maximum follows the deployed backend contract', () {
      expect(kCommunityPostMaxCharacters,
          AppConfig.enableCommunityMultiMedia ? 2200 : 1000);
      expect(communityPostExceedsLimit('a' * 1001),
          !AppConfig.enableCommunityMultiMedia);
      expect(communityPostExceedsLimit('a' * 2201), isTrue);
    });

    test('keeps the 1000/1001 and 2200/2201 boundaries explicit', () {
      expect(communityPostExceedsLimit('a' * 1000), isFalse);
      expect(communityPostExceedsLimit('a' * 1001),
          !AppConfig.enableCommunityMultiMedia);
      expect(communityPostExceedsLimit('a' * 2200),
          !AppConfig.enableCommunityMultiMedia);
      expect(communityPostExceedsLimit('a' * 2201), isTrue);
    });

    test('counts code points so accented Slovenian letters count once', () {
      expect(communityPostCharacterCount('čšž ČŠŽ'), 7);
      expect(communityPostCharacterCount('Dobrodošli'), 10);
    });

    test('counts an emoji as one character, not two UTF-16 units', () {
      expect('🎨'.length, 2);
      expect(communityPostCharacterCount('🎨'), 1);
      expect(communityPostCharacterCount('🎨🎨🎨'), 3);
    });

    test('accepts the active limit and rejects the next character', () {
      expect(
        communityPostExceedsLimit('a' * kCommunityPostMaxCharacters),
        isFalse,
      );
      expect(
        communityPostExceedsLimit('a' * (kCommunityPostMaxCharacters + 1)),
        isTrue,
      );
    });

    test('applies the emoji boundary in code points', () {
      final atLimit = '🎨' * kCommunityPostMaxCharacters;
      expect(communityPostExceedsLimit(atLimit), isFalse);
      expect(communityPostExceedsLimit('$atLimit🎨'), isTrue);
    });

    test('trims surrounding whitespace before counting, as the backend does',
        () {
      final padded = '   ${'a' * kCommunityPostMaxCharacters}   ';
      expect(communityPostExceedsLimit(padded), isFalse);
    });
  });

  group('composer failure copy', () {
    final l10n = AppLocalizationsEn();

    test('names a short upload wait in seconds', () {
      expect(
        communityUploadRateLimitMessage(l10n, const Duration(seconds: 45)),
        'Upload limit reached. Try again in 45 seconds.',
      );
    });

    test('rounds a long upload wait up to minutes', () {
      expect(
        communityUploadRateLimitMessage(l10n, const Duration(seconds: 3000)),
        'Upload limit reached. Try again in about 50 minutes.',
      );
    });

    test('gives a neutral hint when the server gave no wait', () {
      expect(
        communityUploadRateLimitMessage(l10n, null),
        'Too many uploads right now. Wait a moment and try again.',
      );
    });

    test('a rate-limited publish uses the wait copy', () {
      final message = communityComposerFailureMessage(
        l10n,
        const UploadRateLimitedException(
          path: '/api/upload',
          retryAfter: Duration(seconds: 30),
        ),
      );
      expect(message, 'Upload limit reached. Try again in 30 seconds.');
    });

    test('a failed media publish says how many files remain', () {
      expect(
        communityComposerFailureMessage(
          l10n,
          StateError('boom'),
          unuploadedMediaCount: 2,
        ),
        '2 files could not be uploaded. Your draft is kept, so you can retry.',
      );
    });

    test(
        'committed post conflict asks for feed inspection, other conflicts do not',
        () {
      const gap = BackendApiRequestException(
          statusCode: 409,
          path: '/api/community/posts',
          body: '{"errorCode":"COMMUNITY_POST_ALREADY_COMMITTED"}');
      expect(communityPostAlreadyCommitted(gap), isTrue);
      expect(communityComposerFailureMessage(l10n, gap),
          l10n.communityComposerAlreadyCommitted);
      expect(
          communityPostAlreadyCommitted(const BackendApiRequestException(
              statusCode: 409,
              path: '/api/groups/g/posts',
              body: '{"error":"changed content"}')),
          isFalse);
    });

    test('an earlier published version names the next new post in both locales',
        () {
      const byCode = BackendApiRequestException(
        statusCode: 409,
        path: '/api/community/posts',
        body: '{"errorCode":"COMMUNITY_POST_EARLIER_VERSION_COMMITTED"}',
      );
      const byCurrentMessage = BackendApiRequestException(
        statusCode: 409,
        path: '/api/community/posts',
        body:
            '{"error":"Submission key was already used for a different post"}',
      );
      for (final error in [byCode, byCurrentMessage]) {
        expect(communityPostEarlierVersionCommitted(error), isTrue);
        expect(
          communityComposerFailureMessage(l10n, error),
          l10n.communityComposerEarlierVersionPublished,
        );
      }

      const unknownOutcomeWithLegacySentence = BackendApiRequestException(
        statusCode: 409,
        path: '/api/community/posts',
        body: '{"errorCode":"COMMUNITY_POST_SUBMISSION_UNKNOWN",'
            '"error":"Submission key was already used for a different post"}',
      );
      expect(
        communityPostEarlierVersionCommitted(unknownOutcomeWithLegacySentence),
        isFalse,
        reason: 'an explicit new code takes precedence over the old sentence',
      );
      expect(communityPostAlreadyCommitted(unknownOutcomeWithLegacySentence),
          isFalse);
      expect(
        communityComposerFailureMessage(l10n, unknownOutcomeWithLegacySentence),
        l10n.communityComposerSendFailedInline,
      );

      final english = lookupAppLocalizations(const Locale('en'));
      final slovenian = lookupAppLocalizations(const Locale('sl'));
      expect(
        english.communityComposerEarlierVersionPublished,
        'An earlier version of this post is already published. Check your feed. If you press "Post" again, this version becomes a new post.',
      );
      expect(
        slovenian.communityComposerEarlierVersionPublished,
        'Prejšnja različica te objave je že v viru. Preveri vir objav. Če še enkrat pritisneš »Objavi«, bo ta različica nova objava.',
      );
    });

    test('new Slovenian feedback preserves its diacritics', () {
      final sl = lookupAppLocalizations(const Locale('sl'));
      expect(sl.communityComposerRateLimitedSeconds(45),
          'Objavljanje je za\u010dasno omejeno. Poskusi znova \u010dez 45 s. Osnutek je ohranjen.');
      expect(sl.communityComposerDiscardDraft,
          '\u017deli\u0161 zavre\u010di ta osnutek?');
      expect(sl.communityComposerAlreadyCommitted,
          'Objava je morda \u017ee v viru. Osnutek je ohranjen. Preden ga izbri\u0161e\u0161 ali za\u010dne\u0161 novo objavo, preveri vir objav.');
    });

    test('a create rate limit preserves the wait in both locales', () {
      const error = BackendApiRequestException(
        statusCode: 429,
        path: '/api/community/posts',
        retryAfter: Duration(seconds: 45),
      );
      for (final locale in ['en', 'sl']) {
        final localized = lookupAppLocalizations(Locale(locale));
        expect(communityComposerFailureMessage(localized, error),
            localized.communityComposerRateLimitedSeconds(45));
      }
    });

    test('a long wait after a create rate limit is said in minutes', () {
      const error = BackendApiRequestException(
        statusCode: 429,
        path: '/api/community/posts',
        retryAfter: Duration(minutes: 14, seconds: 10),
      );
      expect(
          communityComposerFailureMessage(
              lookupAppLocalizations(const Locale('en')), error),
          'Posting is temporarily limited. Try again in about 15 minutes. '
          'Your draft is kept.');
      expect(
          communityComposerFailureMessage(
              lookupAppLocalizations(const Locale('sl')), error),
          'Objavljanje je za\u010dasno omejeno. Poskusi znova \u010dez '
          'pribli\u017eno 15 min. Osnutek je ohranjen.');
    });

    test('other failures keep the supplied fallback', () {
      expect(
        communityComposerFailureMessage(
          l10n,
          StateError('boom'),
          fallback: 'Fallback copy',
        ),
        'Fallback copy',
      );
      expect(
        communityComposerFailureMessage(l10n, StateError('boom')),
        l10n.communityComposerSendFailedInline,
      );
    });
  });

  test('the test harness resolves the generated English localizations', () {
    expect(
      lookupAppLocalizations(const Locale('en')).communityComposerMediaAddVideo,
      // R74: the add links read "Photos" and "Video".
      'Video',
    );
  });
}
