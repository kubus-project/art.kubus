import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/search/kubus_search_result.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('previewImageUrl falls back to the first non-empty image list entry',
      () {
    const result = KubusSearchResult(
      label: 'Gallery',
      kind: KubusSearchResultKind.institution,
      data: <String, dynamic>{
        'imageUrls': <String>['', 'https://example.com/cover.png'],
      },
    );

    expect(result.previewImageUrl, 'https://example.com/cover.png');
  });

  test('a post row reads the roles of its nested author object', () {
    const result = KubusSearchResult(
      label: 'A post',
      kind: KubusSearchResultKind.post,
      id: 'post-1',
      data: <String, dynamic>{
        'author': <String, dynamic>{
          'displayName': 'Ana Artist',
          'roles': <String, dynamic>{'artist': true},
        },
      },
    );

    expect(result.authorRoles.isArtist, isTrue);
    expect(result.authorRoles.isInstitution, isFalse);
    expect(result.authorRoles.isVerified, isFalse);
  });

  test('a post row keeps author-prefixed envelope flags beside a nested author',
      () {
    const result = KubusSearchResult(
      label: 'A post',
      kind: KubusSearchResultKind.post,
      id: 'post-2',
      data: <String, dynamic>{
        'author': <String, dynamic>{'displayName': 'Ben'},
        'authorIsVerified': true,
        'isArtist': true,
      },
    );

    expect(result.authorRoles.isVerified, isTrue);
    // A bare envelope isArtist does not describe the author.
    expect(result.authorRoles.isArtist, isFalse);
  });

  test('a posterless post film has no preview image candidate', () {
    const result = KubusSearchResult(
      label: 'A film post',
      kind: KubusSearchResultKind.post,
      id: 'post-film',
      data: <String, dynamic>{
        'mediaUrls': <String>['https://example.test/clip.mp4'],
        'imageUrls': <String>['https://example.test/clip.mp4'],
      },
    );

    expect(result.previewImageUrl, isNull);
    expect(result.hasPostVideo, isTrue);
  });

  test('an empty post title uses the current locale', () {
    const result = KubusSearchResult(
      label: 'Post',
      kind: KubusSearchResultKind.post,
      data: <String, dynamic>{'emptyPostTitle': true},
    );

    expect(
      result.displayLabel(lookupAppLocalizations(const Locale('en'))),
      'Post',
    );
    expect(
      result.displayLabel(lookupAppLocalizations(const Locale('sl'))),
      'Objava',
    );
  });

  test('nested author identity stays separate from post text', () {
    const result = KubusSearchResult(
      label: 'Words from the post',
      kind: KubusSearchResultKind.post,
      id: 'post-author',
      data: <String, dynamic>{
        'author': <String, dynamic>{
          'id': 'user-42',
          'displayName': 'Ana Artist',
          'avatarUrl': 'https://example.test/ana.jpg',
        },
      },
    );

    expect(result.authorName, 'Ana Artist');
    expect(result.authorUserId, 'user-42');
    expect(result.avatarUrl, 'https://example.test/ana.jpg');
    expect(result.dataString(const <String>['author']), isNull);
  });

  test('walletSeed falls back to profile id when wallet fields are absent', () {
    const result = KubusSearchResult(
      label: 'Ada',
      kind: KubusSearchResultKind.profile,
      id: 'wallet-123',
    );

    expect(result.walletSeed, 'wallet-123');
  });

  test('marker and subject getters resolve shared map-selection metadata', () {
    const result = KubusSearchResult(
      label: 'Museum Plaza',
      kind: KubusSearchResultKind.institution,
      id: 'institution-42',
      data: <String, dynamic>{
        'markerId': 'marker-7',
        'subjectId': 'institution-42',
        'subjectType': 'institution',
      },
    );

    expect(result.markerId, 'marker-7');
    expect(result.subjectId, 'institution-42');
    expect(result.subjectType, 'institution');
  });
}
