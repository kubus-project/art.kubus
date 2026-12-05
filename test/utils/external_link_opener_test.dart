import 'package:art_kubus/utils/external_link_opener.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('refuses anything that is not https without touching the platform',
      () async {
    expect(await openExternalHttpsLink(Uri.parse('http://example.test/')),
        isFalse);
    expect(
        await openExternalHttpsLink(Uri.parse('file:///etc/passwd')), isFalse);
    expect(
        await openExternalHttpsLink(Uri.parse('javascript:alert(1)')), isFalse);
  });
}
