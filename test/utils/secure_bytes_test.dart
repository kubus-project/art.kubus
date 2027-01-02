import 'dart:convert';

import 'package:art_kubus/utils/secure_bytes.dart';
import 'package:art_kubus/utils/uuid.dart';
import 'package:flutter_test/flutter_test.dart';

String _token(Object? payload) => 'head.'
    '${encodeBase64Url(utf8.encode(jsonEncode(payload)))}.signature';

void main() {
  test('random bytes differ and carry the length that was asked for', () {
    expect(secureRandomBytes(18), hasLength(18));
    expect(secureRandomHex(16), matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(secureRandomHex(16), isNot(secureRandomHex(16)));
    expect(looksLikeRfcUuid(randomUuid()), isTrue);
  });

  test('base64url is written without padding and read with or without it', () {
    final written = encodeBase64Url(<int>[255, 254]);
    expect(written, '__4');
    expect(decodeBase64Url(written), <int>[255, 254]);
    expect(decodeBase64Url('__4='), <int>[255, 254]);
    expect(() => decodeBase64Url('*'), throwsFormatException);
  });

  test('a token says what it holds, and nothing when it cannot be read', () {
    expect(tokenPayload(' ${_token({'id': 'a', 'exp': 5})} '),
        <String, dynamic>{'id': 'a', 'exp': 5});
    for (final unreadable in <String>[
      '',
      'one',
      'a.*.c',
      _token(<int>[1])
    ]) {
      expect(tokenPayload(unreadable), isNull, reason: unreadable);
    }
  });
}
