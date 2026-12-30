import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:share_plus/share_plus.dart';

import 'account_identity.dart';
import 'auth/two_factor_required.dart';
import 'backend_api_service.dart';

enum AccountDataExportOutcome {
  saved,
  signInRequired,

  /// Signed in, but too long ago for this: the caller asks to confirm.
  signInTooOld,
  tooManyRequests,

  /// Too large to prepare here: support sends it. Retrying cannot work.
  tooLarge,

  /// Nothing is delivered: the account left while the file was being made, or
  /// the share sheet was closed without a choice.
  dropped,
  failed,
}

typedef AccountDataExportFetch = Future<List<int>> Function();
typedef AccountDataExportDeliver = Future<void> Function(
    Uint8List bytes, String fileName);

/// Delivery that also receives the on-screen rectangle of the control that
/// started the export. iPadOS presents the share sheet as a popover and refuses
/// to open it without an anchor.
typedef AccountDataExportAnchoredDeliver = Future<void> Function(
    Uint8List bytes, String fileName, Rect? shareOrigin);

class _ShareDismissed implements Exception {
  const _ShareDismissed();
}

/// Downloads the signed-in account's own data as one JSON file and hands it to
/// the platform (share sheet on devices, a download in the browser).
///
/// Only the server decides what the file contains; the app never assembles a
/// partial copy from local caches.
class AccountDataExportService {
  AccountDataExportService({
    AccountDataExportFetch? fetch,
    AccountDataExportDeliver? deliver,
    AccountDataExportAnchoredDeliver? anchoredDeliver,
    Future<ShareResult> Function(ShareParams params)? share,
    DateTime Function()? clock,
  })  : _fetch = fetch ?? BackendApiService().fetchAccountDataExport,
        _deliver = anchoredDeliver ??
            (deliver == null
                ? null
                : (bytes, fileName, _) => deliver(bytes, fileName)),
        _share = share ?? SharePlus.instance.share,
        _clock = clock ?? DateTime.now;

  final AccountDataExportFetch _fetch;
  final AccountDataExportAnchoredDeliver? _deliver;
  final Future<ShareResult> Function(ShareParams params) _share;
  final DateTime Function() _clock;
  Future<AccountDataExportOutcome>? _running;

  static String fileNameFor(DateTime now) {
    final utc = now.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'art-kubus-data-export-${utc.year}-${two(utc.month)}-${two(utc.day)}.json';
  }

  /// One export at a time: a second tap joins the one in progress.
  ///
  /// [shareOrigin] is the on-screen rectangle of the control that started the
  /// export; it anchors the share popover on iPad.
  Future<AccountDataExportOutcome> run({Rect? shareOrigin}) =>
      _running ??= _run(shareOrigin).whenComplete(() {
        _running = null;
      });

  /// The file belongs to the account and session that asked for it: once they
  /// have left, also briefly, it is dropped before anything reaches the device.
  Future<AccountDataExportOutcome> _run(Rect? shareOrigin) async {
    final api = BackendApiService();
    final account = api.authAccountKey;
    final signedIn = api.hasAuthSession;
    final attempt = AuthAttempt.active;
    var left = false;
    void check() => left = left ||
        attempt?.current == false ||
        api.pendingAuthAccountKey != account ||
        api.hasAuthSession != signedIn;
    AccountIdentity.addListener(check);
    try {
      return await _export(shareOrigin, () {
        check();
        return left;
      });
    } finally {
      AccountIdentity.removeListener(check);
    }
  }

  Future<AccountDataExportOutcome> _export(
      Rect? shareOrigin, bool Function() left) async {
    final List<int> bytes;
    try {
      bytes = await _fetch();
    } on BackendApiRequestException catch (error) {
      if (left()) return AccountDataExportOutcome.dropped;
      if (isRecentSignInRequired(error)) {
        return AccountDataExportOutcome.signInTooOld;
      }
      switch (error.statusCode) {
        case 401:
        case 403:
          return AccountDataExportOutcome.signInRequired;
        case 413 when error.apiCode == 'EXPORT_TOO_LARGE':
          return AccountDataExportOutcome.tooLarge;
        case 429:
          return AccountDataExportOutcome.tooManyRequests;
        default:
          return AccountDataExportOutcome.failed;
      }
    } catch (_) {
      return left()
          ? AccountDataExportOutcome.dropped
          : AccountDataExportOutcome.failed;
    }
    if (left()) return AccountDataExportOutcome.dropped;
    if (bytes.isEmpty) return AccountDataExportOutcome.failed;
    try {
      await (_deliver ?? _shareFile)(
          Uint8List.fromList(bytes), fileNameFor(_clock()), shareOrigin);
      return AccountDataExportOutcome.saved;
    } on _ShareDismissed {
      return AccountDataExportOutcome.dropped;
    } catch (_) {
      return AccountDataExportOutcome.failed;
    }
  }

  Future<void> _shareFile(
      Uint8List bytes, String fileName, Rect? shareOrigin) async {
    final result = await _share(ShareParams(
      files: [
        XFile.fromData(bytes, mimeType: 'application/json', name: fileName)
      ],
      fileNameOverrides: [fileName],
      sharePositionOrigin: shareOrigin,
    ));
    // Unavailable only means the platform cannot tell, as with a download.
    if (result.status == ShareResultStatus.dismissed) {
      throw const _ShareDismissed();
    }
  }
}
