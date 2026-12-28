// A programme API that knows its reader by the Authorization header only, the
// way the backend's optionalAuth does: no header, or one it refuses, is a
// guest, and a draft does not exist for a guest.
import 'dart:async';
import 'dart:convert';

import 'package:art_kubus/services/backend_api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const programmeOwner = 'owner-a';

class ProgrammeSessionServer {
  ProgrammeSessionServer({
    this.status = 'draft',
    this.refuses,
    this.failsFor,
  });

  /// Status of the record itself; its linked record is always a draft.
  String status;

  /// Answer a record or relation read that carries a session with this status.
  int? refuses;

  /// Fail the exact read, offline, for a reader this answers true.
  bool Function(String? reader)? failsFor;

  /// Answers the routes a test adds; null leaves the route to the server.
  FutureOr<http.Response?> Function(http.Request request, String? reader)?
      extra;

  /// The id the reader's own exhibition list names.
  String? mine;

  /// Whether paid promotion is offered; it is off unless a test opens it.
  bool promotionsOpen = false;

  final List<http.Request> requests = <http.Request>[];

  static String? readerOf(http.BaseRequest request) {
    final header = request.headers['Authorization'] ??
        request.headers['authorization'] ??
        '';
    final parts = header.replaceFirst('Bearer ', '').split('.');
    if (parts.length < 2) return null;
    final payload =
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1])));
    return (jsonDecode(payload) as Map<String, dynamic>)['sub'] as String?;
  }

  /// Who read [path], in order.
  List<String?> readers(String path) => [
        for (final request in requests)
          if (request.url.path == path) readerOf(request),
      ];

  void install() => BackendApiService().setHttpClient(MockClient(_answer));

  static http.Response _ok(Object data) =>
      http.Response(jsonEncode({'success': true, 'data': data}), 200);

  static http.Response _missing() =>
      http.Response('{"success":false,"error":"Not found"}', 404);

  Map<String, dynamic> _record(String id, String title, String status,
          {required bool owner}) =>
      {
        'id': id,
        'title': title,
        'status': status,
        'timeZone': 'Europe/Ljubljana',
        'description': List.filled(120, 'Ink on paper.').join('\n'),
        if (owner) 'myRole': 'owner',
      };

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final reader = readerOf(request);
    final added = await extra?.call(request, reader);
    if (added != null) return added;
    final owner = reader == programmeOwner;
    final segments = request.url.pathSegments;
    if (promotionsOpen && request.url.path == '/api/app/promotion-config') {
      return _ok({'enabled': true});
    }
    if (request.url.path == '/api/exhibitions' && owner && mine != null) {
      return _ok({
        'exhibitions': [_record(mine!, 'Quiet currents', status, owner: true)],
      });
    }
    if (segments.length < 3 ||
        !const {'events', 'exhibitions'}.contains(segments[1])) {
      return _ok(<String, dynamic>{});
    }
    final kind = segments[1];
    final relation = segments.length == 4 &&
        segments[3] == (kind == 'events' ? 'exhibitions' : 'events');
    if (reader != null &&
        refuses != null &&
        (segments.length == 3 || relation)) {
      return http.Response(
          '{"success":false,"error":"Invalid or expired token"}', refuses!);
    }
    final single = kind == 'events' ? 'event' : 'exhibition';
    final id = segments[2];
    if (segments.length == 3) {
      if (request.method == 'PUT') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        status = body['status'] as String? ?? status;
        return _ok(
            {single: _record(id, 'Quiet currents', status, owner: true)});
      }
      if (failsFor?.call(reader) ?? false) {
        throw http.ClientException('offline');
      }
      if (status != 'published' && !owner) return _missing();
      return _ok({single: _record(id, 'Quiet currents', status, owner: owner)});
    }
    final other = kind == 'events' ? 'exhibitions' : 'events';
    if (relation) {
      return _ok({
        other: [
          if (owner) _record('linked', 'Unlisted annex', 'draft', owner: true),
        ],
      });
    }
    return _ok(<String, dynamic>{});
  }
}
