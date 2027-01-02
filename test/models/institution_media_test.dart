import 'package:art_kubus/models/institution.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _institutionJson({
  Object? coverImageUrl,
  Object? logoUrl,
  Object? imageUrls,
}) {
  return <String, dynamic>{
    'id': 'inst-1',
    'name': 'kubus Contemporary',
    'description': '',
    'type': 'gallery',
    'address': 'Central District',
    'latitude': 46.05,
    'longitude': 14.5,
    'contactEmail': '',
    'website': '',
    'stats': <String, dynamic>{
      'totalVisitors': 0,
      'activeEvents': 0,
      'artworkViews': 0,
      'revenue': 0,
      'visitorGrowth': 0,
      'revenueGrowth': 0,
    },
    'createdAt': '2026-07-01T10:00:00.000Z',
    if (coverImageUrl != null) 'coverImageUrl': coverImageUrl,
    if (logoUrl != null) 'logoUrl': logoUrl,
    if (imageUrls != null) 'imageUrls': imageUrls,
  };
}

void main() {
  test('disciplines preserve localised labels and ignore malformed data', () {
    final value = Institution.fromJson(_institutionJson()
      ..['disciplines'] = [
        {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
        {'code': 'bad'},
      ]);
    expect(value.disciplines, hasLength(1));
    expect(value.disciplines.first.labelFor('en'), 'Painting');
    expect(value.disciplines.first.labelFor('sl'), 'Slikarstvo');
    expect(value.toJson()['disciplines'], [
      {'code': 'painting', 'labelEn': 'Painting', 'labelSl': 'Slikarstvo'},
    ]);
  });
  group('Institution imagery comes from the schema-backed fields', () {
    test('a typed null cover never promotes a compacted logo to cover', () {
      final record = _institutionJson(
        logoUrl: '/uploads/logo.png',
        imageUrls: ['/uploads/logo.png'],
      )..['coverImageUrl'] = null;
      final venue = Institution.fromJson(record);
      expect(venue.coverImageUrl, isNull);
      expect(venue.logoUrl, '/uploads/logo.png');
    });

    test('cover and logo are read from their schema names', () {
      final institution = Institution.fromJson(_institutionJson(
        coverImageUrl: '/uploads/cover.jpg',
        logoUrl: '/uploads/logo.png',
      ));
      expect(institution.coverImageUrl, '/uploads/cover.jpg');
      expect(institution.logoUrl, '/uploads/logo.png');
      expect(institution.heroImageRef, '/uploads/cover.jpg');
    });

    test('snake_case schema names are accepted at the boundary', () {
      final institution = Institution.fromJson(_institutionJson()
        ..addAll(<String, dynamic>{
          'cover_image_url': '/uploads/cover.jpg',
          'logo_url': '/uploads/logo.png',
        }));
      expect(institution.coverImageUrl, '/uploads/cover.jpg');
      expect(institution.logoUrl, '/uploads/logo.png');
    });

    test(
        'a logo-only institution has no hero; the logo serves compact surfaces',
        () {
      final institution = Institution.fromJson(_institutionJson(
        logoUrl: '/uploads/logo.png',
      ));
      expect(institution.coverImageUrl, isNull);
      expect(institution.heroImageRef, isNull);
      expect(institution.thumbnailRef, '/uploads/logo.png');
    });

    test('the legacy imageUrls array maps cover first, logo second', () {
      final institution = Institution.fromJson(_institutionJson(
        imageUrls: <String>['/uploads/cover.jpg', '/uploads/logo.png'],
      ));
      expect(institution.coverImageUrl, '/uploads/cover.jpg');
      expect(institution.logoUrl, '/uploads/logo.png');
    });

    test('schema fields win over the legacy array', () {
      final institution = Institution.fromJson(_institutionJson(
        coverImageUrl: '/uploads/schema-cover.jpg',
        imageUrls: <String>['/uploads/legacy-cover.jpg'],
      ));
      expect(institution.coverImageUrl, '/uploads/schema-cover.jpg');
    });

    test('an institution with no imagery has no hero', () {
      final institution = Institution.fromJson(_institutionJson());
      expect(institution.heroImageRef, isNull);
    });

    test('toJson writes the schema names back', () {
      final json = Institution.fromJson(_institutionJson(
        coverImageUrl: '/uploads/cover.jpg',
        logoUrl: '/uploads/logo.png',
      )).toJson();
      expect(json['coverImageUrl'], '/uploads/cover.jpg');
      expect(json['logoUrl'], '/uploads/logo.png');
      expect(json.containsKey('imageUrls'), isFalse);
    });
  });

  group('Institution hero image: the cover only, never the logo', () {
    test('an unsafe cover does NOT fall through to the logo', () {
      final institution = Institution.fromJson(_institutionJson(
        coverImageUrl: 'javascript:alert(1)',
        logoUrl: '/uploads/logo.png',
      ));
      expect(institution.heroImageRef, isNull);
      expect(institution.thumbnailRef, '/uploads/logo.png');
    });

    test('a valid cover still wins over the logo', () {
      final institution = Institution.fromJson(_institutionJson(
        coverImageUrl: '/uploads/cover.jpg',
        logoUrl: '/uploads/logo.png',
      ));
      expect(institution.heroImageRef, '/uploads/cover.jpg');
    });
  });
}
