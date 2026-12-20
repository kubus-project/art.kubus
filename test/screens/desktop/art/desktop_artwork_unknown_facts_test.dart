import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/screens/desktop/desktop_home_screen.dart';
import 'package:art_kubus/screens/desktop/desktop_map_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Artwork _artwork({
  required String id,
  DateTime? createdAt,
  DateTime? updatedAt,
  int? likes,
  int? views,
}) =>
    Artwork(
      id: id,
      title: id,
      artist: 'Maker',
      description: '',
      position: const LatLng(0, 0),
      rewards: 0,
      createdAt: createdAt ?? DateTime.utc(2026, 12, 20),
      hasCreatedAt: createdAt != null,
      updatedAt: updatedAt,
      likesCount: likes,
      viewsCount: views,
    );

void main() {
  test('unknown artwork dates do not become map dates or cache versions', () {
    final unknown = _artwork(id: 'unknown');
    expect(desktopMapArtworkCreatedAt(unknown), isNull);
    expect(unknown.mediaVersionDate, isNull);

    final updated = _artwork(
      id: 'updated',
      updatedAt: DateTime.utc(2026, 11, 1),
    );
    expect(updated.mediaVersionDate, DateTime.utc(2026, 11, 1));
  });

  test('newest order puts unknown dates after known dates', () {
    final olderKnown = _artwork(
      id: 'older-known',
      createdAt: DateTime.utc(2020, 1, 1),
    );
    final newerKnown = _artwork(
      id: 'newer-known',
      createdAt: DateTime.utc(2025, 1, 1),
    );
    final unknown = _artwork(id: 'unknown');
    final rows = [unknown, olderKnown, newerKnown]
      ..sort(Artwork.compareNewestFirst);
    expect(rows.map((artwork) => artwork.id),
        ['newer-known', 'older-known', 'unknown']);
  });

  test('newest order is the same every time for works added together', () {
    final together = DateTime.utc(2025, 1, 1);
    final works = [
      for (final id in ['c', 'a', 'd', 'b'])
        _artwork(id: id, createdAt: together),
    ];
    for (final rows in [works, works.reversed.toList()]) {
      expect(
        ([...rows]..sort(Artwork.compareNewestFirst)).map((a) => a.id),
        ['a', 'b', 'c', 'd'],
      );
    }
  });

  test('desktop home score does not apply today recency to an unknown date',
      () {
    final unknownDate = _artwork(id: 'unknown', likes: 10, views: 2);
    expect(
      desktopArtworkTrendingScore(
        unknownDate,
        now: DateTime.utc(2026, 12, 20),
      ),
      22,
    );
  });
}
