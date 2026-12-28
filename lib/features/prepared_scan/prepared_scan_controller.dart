import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../models/prepared_scan.dart';
import '../../services/backend_api_service.dart';
import '../../services/spatial_device_class.dart';
import '../../services/spatial_web_delivery.dart';

/// The owner's private routes for a prepared scan.
abstract class PreparedScanApi {
  Future<PreparedScan> read(String artworkId);

  Future<PreparedScan> confirm(
    String artworkId, {
    required String candidateDigest,
    required List<String> filesViewed,
    required bool ownCapture,
  });

  Future<PreparedScan> decline(String artworkId, {required String note});

  String fileUrl(PreparedScanFile file);

  Map<String, String> fileHeaders();

  /// Brings an expired session back, so the next file is not asked with it.
  Future<void> restoreSession();
}

class BackendPreparedScanApi implements PreparedScanApi {
  const BackendPreparedScanApi();

  BackendApiService get _backend => BackendApiService();

  @override
  Future<PreparedScan> read(String artworkId) =>
      _backend.getPreparedScan(artworkId);

  @override
  Future<PreparedScan> confirm(
    String artworkId, {
    required String candidateDigest,
    required List<String> filesViewed,
    required bool ownCapture,
  }) =>
      _backend.confirmPreparedScan(
        artworkId,
        candidateDigest: candidateDigest,
        filesViewed: filesViewed,
        ownCapture: ownCapture,
      );

  @override
  Future<PreparedScan> decline(String artworkId, {required String note}) =>
      _backend.declinePreparedScan(artworkId, note: note);

  @override
  String fileUrl(PreparedScanFile file) => _backend.preparedScanFileUrl(file);

  @override
  Map<String, String> fileHeaders() => _backend.preparedScanFileHeaders();

  @override
  Future<void> restoreSession() => _backend.restoreExistingSession();
}

enum PreparedScanStatus { signedOut, loading, loaded, unavailable, failed }

/// What still stands between the artist and "yes".
/// `failed`: the light file cannot be shown, so there is nothing to open.
enum PreparedScanMissing { view, finest, tick, failed }

/// Everything the page knows and may do. One account at a time: a change of
/// account forgets all of it, and replies for the account before are dropped.
class PreparedScanController extends ChangeNotifier {
  PreparedScanController({required this.artworkId, required this.api});

  final String artworkId;
  final PreparedScanApi api;

  /// Counts accepted answers, so the line elsewhere reads again.
  static final ValueNotifier<int> answers = ValueNotifier<int>(0);

  PreparedScanStatus status = PreparedScanStatus.loading;
  PreparedScan? scan;

  /// An answer (or the read after a lost one) is on its way.
  bool pending = false;

  /// The offer is not the one that was looked at.
  bool changed = false;

  /// The last answer's reply did not arrive.
  bool lost = false;

  /// The state has not been asked since, so no second answer may be sent.
  bool unsure = false;

  /// The server refused the last yes and the offer still stands.
  bool refused = false;

  /// The last "not yet" did not go through, for whatever reason.
  bool noteUnsent = false;

  /// The last answer was refused for being one try too many.
  bool tooMany = false;

  /// Set when this page's own yes was accepted, for its one small moment.
  bool celebrate = false;

  bool ownCapture = false;
  final Set<String> _viewed = <String>{};

  /// The finest file arrived whole here and still could not be shown.
  bool _finerTooMuch = false;
  bool _lightFailed = false;

  String? _account;
  bool _started = false;
  int _generation = 0;
  bool _disposed = false;

  void setAccount(String? account) {
    if (_started && account == _account) return;
    _started = true;
    _account = account;
    _generation++;
    scan = null;
    pending = changed = lost = unsure = refused = celebrate = false;
    noteUnsent = tooMany = false;
    _forgetAnswers();
    if (account == null) {
      status = PreparedScanStatus.signedOut;
      _notify();
    } else {
      load();
    }
  }

  void _forgetAnswers() {
    ownCapture = false;
    _finerTooMuch = false;
    _lightFailed = false;
    _viewed.clear();
  }

  Future<void> load() async {
    if (_account == null) return;
    status = PreparedScanStatus.loading;
    _notify();
    final generation = _generation;
    if (!await _refresh(generation) && generation == _generation) {
      if (status == PreparedScanStatus.loading) {
        status = scan == null
            ? PreparedScanStatus.failed
            : PreparedScanStatus.loaded;
        _notify();
      }
    }
  }

  /// True when the server answered, whatever it said.
  Future<bool> _refresh(int generation) async {
    try {
      final next = await api.read(artworkId);
      if (generation != _generation) return false;
      _take(next);
      _notify();
      return true;
    } on BackendApiRequestException catch (error) {
      if (generation != _generation) return false;
      if (error.statusCode != 404) return false;
      _gone();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _take(PreparedScan next) {
    if (next.state == 'withdrawn') return _gone();
    final before = scan;
    if (before != null && before.candidateDigest != next.candidateDigest) {
      changed = true;
      _forgetAnswers();
    }
    scan = next;
    status = PreparedScanStatus.loaded;
  }

  void _gone() {
    scan = null;
    _forgetAnswers();
    status = PreparedScanStatus.unavailable;
    _notify();
  }

  bool viewed(String slot) => _viewed.contains(slot);

  /// The stage has shown this file of the offer [digest].
  void shown(String slot, String? digest) {
    if (digest != scan?.candidateDigest) return;
    if (slot == 'light') _lightFailed = false;
    if (!_viewed.add(slot)) return;
    _notify();
  }

  /// [arrived]: the whole file was here, so the connection is not the reason.
  void finerFailed({required bool arrived}) {
    _finerTooMuch = arrived;
    _notify();
  }

  /// The stage gave up on everything it had to show.
  void stageFailed() {
    _lightFailed = true;
    _notify();
  }

  void setOwnCapture(bool value) {
    ownCapture = value;
    _notify();
  }

  PreparedScanFile? _file(String slot) =>
      scan?.files.where((f) => f.slot == slot).firstOrNull;

  PreparedScanFile? get _finest => _file('finest');

  /// No browser or phone here shows this kind of light file at all.
  bool get lightUnshowable {
    final light = _file('light');
    return light != null && !SpatialWebDelivery.isViewable(light.variant);
  }

  /// This device is the reason the finest file cannot be opened, so the answer
  /// has to wait for one that can. A lost connection is not: the stage says
  /// that itself and offers the file again.
  bool get needsComputer {
    final finest = _finest;
    return finest != null &&
        !viewed(finest.slot) &&
        (!SpatialWebDelivery.isViewable(finest.variant) ||
            (_finerTooMuch && SpatialDeviceClass.constrained));
  }

  /// The server takes a yes only when every file was opened.
  PreparedScanMissing? get missing {
    final current = scan;
    if (current == null || current.files.isEmpty) {
      return PreparedScanMissing.view;
    }
    if (!viewed('light') && (lightUnshowable || _lightFailed)) {
      return PreparedScanMissing.failed;
    }
    for (final file in current.files) {
      if (viewed(file.slot)) continue;
      return file.slot == 'finest' && _viewed.isNotEmpty
          ? PreparedScanMissing.finest
          : PreparedScanMissing.view;
    }
    if (current.capturedByArtist && !ownCapture) {
      return PreparedScanMissing.tick;
    }
    return null;
  }

  Future<void> confirm() async {
    final current = scan;
    final digest = current?.candidateDigest;
    if (current == null || digest == null || missing != null) return;
    await _answer(
      () => api.confirm(
        artworkId,
        candidateDigest: digest,
        filesViewed: <String>[for (final f in current.files) f.slot],
        ownCapture: current.capturedByArtist && ownCapture,
      ),
      yes: true,
    );
  }

  Future<void> decline(String note) async {
    final words = note.trim();
    if (words.isEmpty || pending) return;
    if (unsure) {
      // Nothing is sent before the state is known, and a changed offer is
      // looked at first.
      final digest = scan?.candidateDigest;
      final generation = _generation;
      noteUnsent = false;
      await recheck();
      if (generation != _generation) return;
      if (unsure) {
        noteUnsent = true;
        _notify();
        return;
      }
      if (scan?.candidateDigest != digest) return;
    }
    await _answer(() => api.decline(artworkId, note: words));
  }

  /// After a lost reply: ask where things stand.
  Future<void> recheck() async {
    if (pending) return;
    pending = true;
    _notify();
    final generation = _generation;
    final answered = await _refresh(generation);
    if (generation != _generation) return;
    pending = false;
    if (answered) lost = unsure = false;
    if (answered && scan?.offered != true) answers.value++;
    _notify();
  }

  Future<void> _answer(
    Future<PreparedScan> Function() send, {
    bool yes = false,
  }) async {
    if (pending || unsure || scan?.offered != true) return;
    pending = true;
    changed = lost = refused = noteUnsent = tooMany = false;
    _notify();
    final generation = _generation;
    try {
      final next = await send();
      // Also when this page was left meanwhile: the line elsewhere reads again.
      answers.value++;
      if (generation != _generation) return;
      _take(next);
      celebrate = yes && !next.offered;
    } on BackendApiRequestException catch (error) {
      // A reply for a page that was left says nothing sure: ask again.
      if (generation != _generation) {
        answers.value++;
        return;
      }
      if (error.statusCode == 404) {
        _gone();
      } else if (error.statusCode < 500) {
        final stale = _code(error) == 'SPATIAL_PREPARED_CHANGED';
        final answered = await _refresh(generation);
        if (generation != _generation) return;
        if (stale) {
          changed = true;
          _forgetAnswers();
          // The old offer stays on screen until the new one can be read.
          unsure = lost = !answered;
        } else {
          tooMany = error.statusCode == 429;
          if (yes) {
            refused = true;
          } else {
            noteUnsent = true;
          }
        }
        if (answered && scan?.offered != true) answers.value++;
      } else {
        await _afterLostReply(generation, yes);
      }
    } catch (_) {
      if (generation != _generation) {
        answers.value++;
        return;
      }
      await _afterLostReply(generation, yes);
    }
    if (generation != _generation) return;
    pending = false;
    _notify();
  }

  /// The answer may or may not have arrived: the state is asked before a
  /// second try.
  Future<void> _afterLostReply(int generation, bool yes) async {
    final answered = await _refresh(generation);
    if (generation != _generation) return;
    unsure = !answered;
    final still = !answered || scan?.offered == true;
    lost = yes && still;
    noteUnsent = !yes && still;
    celebrate = yes && !still;
    if (!still) answers.value++;
  }

  static String? _code(BackendApiRequestException error) {
    try {
      final body = jsonDecode(error.body ?? '');
      return body is Map ? body['code'] as String? : null;
    } on FormatException {
      return null;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
