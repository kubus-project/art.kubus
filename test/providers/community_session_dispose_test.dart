import 'package:art_kubus/providers/community_session.dart';
import 'package:flutter_test/flutter_test.dart';

class _CommunitySessionProbe extends CommunitySession {
  int requests = 0;

  void demandMissingData() {
    loadWhenMissing(() => true, () async {
      requests++;
    });
  }

  @override
  void clearAccount() {}
}

void main() {
  test('load demand made after disposal cannot dispatch a request', () async {
    final provider = _CommunitySessionProbe();
    provider.dispose();

    provider.demandMissingData();
    await Future<void>.delayed(Duration.zero);

    expect(provider.requests, 0);
  });
}
