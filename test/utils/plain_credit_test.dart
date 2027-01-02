import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/institution.dart';
import 'package:art_kubus/utils/plain_credit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('a credit reads as people write it, and is decoded once only', () {
    expect(
        plainCredit('Darij &amp; Ana / CC BY 2.0'), 'Darij & Ana / CC BY 2.0');
    expect(plainCredit('&QUOT;A&quot; &#39;b&apos; &lt;c&gt;&nbsp;d'),
        '"A" \'b\' <c> d');
    expect(plainCredit('&amp;quot;'), '&quot;');
    expect(plainCredit('R&B; AT&T'), 'R&B; AT&T');
    expect(plainCredit(null), isNull);
  });

  test('a place credits its photograph the same way', () {
    final credit = InstitutionImageAttribution.fromJson(const {
      'credit': 'Photo: Darij &amp; Ana / CC BY 2.0',
      'author': 'Darij &amp; Ana',
    });
    expect(credit.credit, 'Photo: Darij & Ana / CC BY 2.0');
    expect(credit.displayCredit, 'Darij & Ana');
  });

  test('a work and its marker hand out the plain credit', () {
    const metadata = <String, dynamic>{
      'imageAuthor': 'Darij &amp; Ana',
      'imageAttribution': 'Photo: Darij &amp; Ana / CC BY 2.0',
    };
    final work = Artwork(
      id: 'a',
      title: 'Atlantes',
      artist: '',
      description: '',
      position: const LatLng(46, 14),
      rewards: 0,
      createdAt: DateTime(2026),
      metadata: metadata,
    );
    final marker = ArtMarker(
      id: 'm',
      name: 'Atlantes',
      description: '',
      position: const LatLng(46, 14),
      type: ArtMarkerType.artwork,
      createdAt: DateTime(2026),
      createdBy: 'tester',
      metadata: metadata,
    );
    for (final credit in [work.imageAttribution, marker.imageAttribution]) {
      expect(credit, 'Photo: Darij & Ana / CC BY 2.0');
    }
    for (final author in [work.imageAuthor, marker.imageAuthor]) {
      expect(author, 'Darij & Ana');
    }
  });
}
