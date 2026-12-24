import 'package:art_kubus/screens/art/ar_interactions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('placed rows prefer the artwork id over their placement id', () {
    expect(
      ArArtworkIdentity.idFor({
        'id': 'placed_123',
        'artworkId': 'artwork-7',
      }),
      'artwork-7',
    );
  });

  test('a record id is never assumed to be a canonical artwork id', () {
    expect(ArArtworkIdentity.idFor({'id': 'placed_123'}), isNull);
    expect(ArArtworkIdentity.idFor({'id': 'marker-123'}), isNull);
  });

  test('a scanned code that names its artwork keeps that id', () {
    final placed = <String, dynamic>{
      ...ArArtworkIdentity.scanned({'id': 'marker-9', 'artworkId': ' work-9 '}),
      'id': 'marker-9',
    };
    expect(ArArtworkIdentity.idFor(placed), 'work-9');
    expect(ArArtworkIdentity.scanned({'id': 'marker-9'}), isEmpty,
        reason: 'a marker id never stands in for the work');
  });
}
