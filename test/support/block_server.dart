import 'dart:convert';

import 'package:art_kubus/services/account_identity.dart';
import 'package:http/http.dart' as http;

/// The server's block list of each account, for a test's own client: ask [answer]
/// first and serve the rest yourself when it gives null.
class FakeBlockServer {
  final Map<String, List<Map<String, Object?>>> _entries =
      <String, List<Map<String, Object?>>>{};

  /// Whom [account] blocks, as `userId` and `walletAddress`, newest first.
  List<Map<String, Object?>> entriesOf(String account) =>
      _entries.putIfAbsent(account, () => <Map<String, Object?>>[]);

  /// Accounts a block can name, by id or by wallet. Anything else is unknown.
  final Map<String, Map<String, Object?>> accounts =
      <String, Map<String, Object?>>{};

  final List<http.Request> requests = <http.Request>[];

  /// Each batch of blocks handed over by the device.
  final List<List<String>> imports = <List<String>>[];

  bool failing = false;

  /// Makes the id and the wallet name one account.
  void know({String? userId, String? wallet}) {
    final account = <String, Object?>{
      'userId': userId ?? 'account-of-$wallet',
      'walletAddress': wallet,
    };
    for (final reference in <String?>[userId, wallet]) {
      if (reference != null) accounts[reference] = account;
    }
  }

  http.Response? answer(http.Request request) {
    final path = request.url.path;
    if (!path.startsWith('/api/blocks')) return null;
    requests.add(request);
    final entries = entriesOf(AccountIdentity.accountKey);
    if (failing) return _json(<String, Object?>{'success': false}, 503);
    if (request.method == 'GET') {
      final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
      final limit = int.parse(request.url.queryParameters['limit'] ?? '100');
      return _json(<String, Object?>{
        'success': true,
        'data': entries.skip(offset).take(limit).toList(),
        'hasMore': entries.length > offset + limit,
      });
    }
    if (request.method == 'DELETE') {
      final account = accounts[Uri.decodeComponent(path.split('/').last)];
      if (account == null) return _unavailable;
      entries.remove(account);
      return _json(<String, Object?>{'success': true});
    }
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    if (path.endsWith('/import')) {
      final batch = (body['entries'] as List).cast<String>();
      imports.add(batch);
      final skipped = <int>[];
      for (final (index, reference) in batch.indexed) {
        if (!_block(entries, reference)) skipped.add(index);
      }
      return _json(<String, Object?>{
        'success': true,
        'data': <String, Object?>{'skipped': skipped},
      });
    }
    final reference = (body['userId'] ?? body['walletAddress']) as String;
    if (!_block(entries, reference)) return _unavailable;
    return _json(<String, Object?>{
      'success': true,
      'data': accounts[reference],
    });
  }

  bool _block(List<Map<String, Object?>> entries, String reference) {
    final account = accounts[reference];
    if (account == null) return false;
    if (!entries.contains(account)) entries.insert(0, account);
    return true;
  }

  static http.Response get _unavailable => _json(<String, Object?>{
        'success': false,
        'errorCode': 'RECIPIENT_UNAVAILABLE',
      }, 404);

  static http.Response _json(Map<String, Object?> body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: const <String, String>{'content-type': 'application/json'},
      );
}
