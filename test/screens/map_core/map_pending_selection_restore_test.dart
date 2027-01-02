import 'package:art_kubus/models/art_marker.dart';
import 'package:art_kubus/screens/map_core/map_pending_selection_restore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

ArtMarker _marker(String id) => ArtMarker(
      id: id,
      name: id,
      description: '',
      position: const LatLng(46.05, 14.5),
      type: ArtMarkerType.artwork,
      createdAt: DateTime.utc(2026, 1, 1),
      createdBy: 'test',
    );

void main() {
  test('a different selection cancels a restore waiting on a marker read', () {
    final pending = MapPendingSelectionRestore()..remember(_marker('a'));

    pending.selectionChanged('b');

    expect(pending.resolve(const <ArtMarker>[]), isNull);
  });

  test('dismissing the card or choosing a destination cancels the restore', () {
    final dismissed = MapPendingSelectionRestore()..remember(_marker('a'));
    dismissed.clear();
    expect(dismissed.resolve(const <ArtMarker>[]), isNull);

    final navigated = MapPendingSelectionRestore()..remember(_marker('a'));
    navigated.clear();
    expect(navigated.resolve(const <ArtMarker>[]), isNull);
  });

  test('only deletion of the waiting marker cancels it', () {
    final pending = MapPendingSelectionRestore()..remember(_marker('a'));

    pending.delete('b');
    expect(pending.resolve(const <ArtMarker>[])!.marker.id, 'a');

    pending.remember(_marker('a'));
    pending.delete('a');
    expect(pending.resolve(const <ArtMarker>[]), isNull);
  });

  test('an undisturbed marker remains eligible even outside the last read', () {
    final pending = MapPendingSelectionRestore()..remember(_marker('a'));

    final restore = pending.resolve(<ArtMarker>[_marker('b')])!;
    expect(restore.marker.id, 'a');
    expect(restore.loaded, isFalse);
  });

  test('a loaded copy is preferred over the saved copy', () {
    final loaded = _marker('a');
    final pending = MapPendingSelectionRestore()..remember(_marker('a'));

    final restore = pending.resolve(<ArtMarker>[loaded])!;

    expect(identical(restore.marker, loaded), isTrue);
    expect(restore.loaded, isTrue);
  });
}
