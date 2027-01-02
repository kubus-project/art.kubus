import 'package:art_kubus/providers/map_deep_link_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps claimed intent until explicit acknowledgement', () {
    final provider = MapDeepLinkProvider();
    provider.openMarker(markerId: 'm1');
    provider.openMarker(markerId: 'm2');

    final first = provider.claimPending();
    expect(first?.intent.markerId, 'm1');
    expect(provider.claimPending()?.token, first?.token);
    expect(provider.pendingCount, 2);

    expect(provider.acknowledge(first!.token), isTrue);
    final second = provider.claimPending();
    expect(second?.intent.markerId, 'm2');
    expect(provider.pendingCount, 1);
  });

  test('release makes an unconsumed intent claimable again', () {
    final provider = MapDeepLinkProvider()..openMarker(markerId: 'm1');
    final first = provider.claimPending()!;

    expect(provider.release(first.token), isTrue);
    final second = provider.claimPending()!;

    expect(second.token, isNot(first.token));
    expect(second.intent.markerId, 'm1');
    expect(provider.pendingCount, 1);
  });

  test('updates an unclaimed duplicate tail target', () {
    final provider = MapDeepLinkProvider();
    provider.openMarker(markerId: 'm1');
    provider.openMarker(markerId: 'm1');

    expect(provider.pendingCount, 1);
    expect(provider.claimPending()?.intent.markerId, 'm1');
  });
}
