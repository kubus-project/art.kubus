import 'package:flutter/foundation.dart';

import '../config/config.dart';
import '../services/account_identity.dart';
import '../services/backend_api_service.dart';

class AvailabilityOperatorTokenRecord {
  const AvailabilityOperatorTokenRecord({
    required this.id,
    required this.label,
    required this.walletAddress,
    required this.tokenPrefix,
    required this.scopes,
    required this.status,
    this.expiresAt,
    this.lastUsedAt,
    this.revokedAt,
    this.createdAt,
  });

  final String id;
  final String label;
  final String walletAddress;
  final String tokenPrefix;
  final List<String> scopes;
  final String status;
  final DateTime? expiresAt;
  final DateTime? lastUsedAt;
  final DateTime? revokedAt;
  final DateTime? createdAt;

  factory AvailabilityOperatorTokenRecord.fromJson(Map<String, dynamic> json) {
    return AvailabilityOperatorTokenRecord(
      id: (json['id'] ?? '').toString(),
      label: (json['label'] ?? '').toString(),
      walletAddress: (json['walletAddress'] ?? '').toString(),
      tokenPrefix: (json['tokenPrefix'] ?? '').toString(),
      scopes: (json['scopes'] as List<dynamic>? ?? const <dynamic>[])
          .map((scope) => scope.toString())
          .where((scope) => scope.trim().isNotEmpty)
          .toList(growable: false),
      status: (json['status'] ?? 'active').toString(),
      expiresAt: DateTime.tryParse((json['expiresAt'] ?? '').toString()),
      lastUsedAt: DateTime.tryParse((json['lastUsedAt'] ?? '').toString()),
      revokedAt: DateTime.tryParse((json['revokedAt'] ?? '').toString()),
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString()),
    );
  }
}

class CreatedAvailabilityOperatorToken {
  const CreatedAvailabilityOperatorToken({
    required this.token,
    required this.record,
  });

  final String token;
  final AvailabilityOperatorTokenRecord record;
}

class AvailabilityNodeStatusSnapshot {
  const AvailabilityNodeStatusSnapshot({
    required this.status,
    required this.pendingKub8,
    required this.settledKub8,
    required this.noRewardEpochs,
    this.archivePendingKub8 = 0,
    this.computePendingKub8 = 0,
    this.nodeId,
    this.nodeLabel,
    this.peerId,
    this.lastHeartbeatAt,
    this.publicCidsPinned = 0,
    this.publicCidsTracked = 0,
    this.rewardableCidsPinned = 0,
    this.rewardableCidsTracked = 0,
    this.uptimeTodayHours = 0,
    this.publicArchiveCoverage = 0,
    this.estimatedContributionScore = 0,
    this.publicReplicaBytes = 0,
    this.privateSpatialBytes = 0,
    this.jobsRunning = 0,
    this.jobsQueued = 0,
    this.workerHealth,
    this.nodeVersion,
    this.verificationStatus,
  });

  final String status;
  final String? nodeId;
  final String? nodeLabel;
  final String? peerId;
  final DateTime? lastHeartbeatAt;
  final int publicCidsPinned;
  final int publicCidsTracked;
  final int rewardableCidsPinned;
  final int rewardableCidsTracked;
  final double uptimeTodayHours;
  final double publicArchiveCoverage;
  final double estimatedContributionScore;
  final double pendingKub8;
  final double settledKub8;
  final int noRewardEpochs;
  final double archivePendingKub8;
  final double computePendingKub8;
  final int publicReplicaBytes;
  final int privateSpatialBytes;
  final int jobsRunning;
  final int jobsQueued;
  final String? workerHealth;
  final String? nodeVersion;
  final String? verificationStatus;

  factory AvailabilityNodeStatusSnapshot.fromJson({
    required Map<String, dynamic> statusJson,
    required Map<String, dynamic> rewardsJson,
  }) {
    final node = statusJson['node'] is Map<String, dynamic>
        ? statusJson['node'] as Map<String, dynamic>
        : <String, dynamic>{};
    final heartbeat = statusJson['latestHeartbeat'] is Map<String, dynamic>
        ? statusJson['latestHeartbeat'] as Map<String, dynamic>
        : <String, dynamic>{};
    final metadata = heartbeat['metadata'] is Map<String, dynamic>
        ? heartbeat['metadata'] as Map<String, dynamic>
        : <String, dynamic>{};
    final archive = statusJson['archiveContribution'] is Map<String, dynamic>
        ? statusJson['archiveContribution'] as Map<String, dynamic>
        : <String, dynamic>{};
    final summary = statusJson['rewardSummary'] is Map<String, dynamic>
        ? statusJson['rewardSummary'] as Map<String, dynamic>
        : (rewardsJson['summary'] is Map<String, dynamic>
            ? rewardsJson['summary'] as Map<String, dynamic>
            : <String, dynamic>{});
    final contributions = statusJson['contributions'] is Map<String, dynamic>
        ? statusJson['contributions'] as Map<String, dynamic>
        : <String, dynamic>{};
    final archiveContribution = contributions['archive'] is Map<String, dynamic>
        ? contributions['archive'] as Map<String, dynamic>
        : summary;
    final computeContribution = contributions['compute'] is Map<String, dynamic>
        ? contributions['compute'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final healthyMinutes = _num(archive['healthyMinutes']);
    final tracked = _int(metadata['desiredCidCount'] ??
        metadata['publicPinSetCount'] ??
        heartbeat['trackedCidCount']);
    final pinned =
        _int(metadata['pinnedPublicCidCount'] ?? heartbeat['pinnedCidCount']);
    return AvailabilityNodeStatusSnapshot(
      status: (statusJson['status'] ?? 'offline').toString(),
      nodeId:
          (node['id'] ?? '').toString().isEmpty ? null : node['id'].toString(),
      nodeLabel: (node['label'] ?? node['nodeKey'] ?? '').toString(),
      peerId: (heartbeat['peerId'] ?? '').toString().isEmpty
          ? null
          : heartbeat['peerId'].toString(),
      lastHeartbeatAt:
          DateTime.tryParse((heartbeat['receivedAt'] ?? '').toString()),
      publicCidsPinned: pinned,
      publicCidsTracked: tracked,
      rewardableCidsPinned: _int(metadata['pinnedRewardableCidCount']),
      rewardableCidsTracked: _int(metadata['rewardableCidCount']),
      uptimeTodayHours: healthyMinutes > 0 ? healthyMinutes / 60 : 0,
      publicArchiveCoverage:
          tracked > 0 ? pinned / tracked : _num(archive['coverageScore']),
      estimatedContributionScore: _num(archive['effectivePoints']),
      pendingKub8: _num(summary['pendingKub8']),
      settledKub8: _num(summary['settledKub8']),
      noRewardEpochs: _int(summary['noRewardEpochs']),
      archivePendingKub8: _num(archiveContribution['pendingKub8']),
      computePendingKub8: _num(computeContribution['pendingKub8']),
      publicReplicaBytes: _int(metadata['publicReplicaBytes']),
      privateSpatialBytes: _int(metadata['localPrivateSpatialBytes']),
      jobsRunning: _int(metadata['jobsRunning']),
      jobsQueued: _int(metadata['jobsQueued']),
      workerHealth: metadata['spatialWorkerHealth']?.toString(),
      nodeVersion: metadata['nodeVersion']?.toString(),
      verificationStatus:
          (archive['verificationStatus'] ?? metadata['verificationStatus'])
              ?.toString(),
    );
  }

  static int _int(Object? value) => int.tryParse((value ?? '').toString()) ?? 0;
  static double _num(Object? value) =>
      double.tryParse((value ?? '').toString()) ?? 0;
}

class AvailabilityOperatorProvider extends ChangeNotifier {
  AvailabilityOperatorProvider({BackendApiService? api})
      : _api = api ?? BackendApiService() {
    AccountIdentity.addListener(_forgetAccount);
    AccountIdentity.addSessionStartListener(_forgetAccount);
  }

  final BackendApiService _api;

  /// Raised when the account changes: what was read before is gone, and an
  /// answer asked for before it is dropped.
  int _epoch = 0;

  void _forgetAccount() {
    _epoch++;
    _isLoading = false;
    _error = null;
    _tokens = const <AvailabilityOperatorTokenRecord>[];
    _createdToken = null;
    _nodeStatus = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_forgetAccount);
    AccountIdentity.removeSessionStartListener(_forgetAccount);
    super.dispose();
  }

  bool _isLoading = false;
  String? _error;
  List<AvailabilityOperatorTokenRecord> _tokens =
      const <AvailabilityOperatorTokenRecord>[];
  CreatedAvailabilityOperatorToken? _createdToken;
  AvailabilityNodeStatusSnapshot? _nodeStatus;

  bool get isLoading => _isLoading;
  String? get error => _error;
  List<AvailabilityOperatorTokenRecord> get tokens => _tokens;
  CreatedAvailabilityOperatorToken? get createdToken => _createdToken;
  AvailabilityNodeStatusSnapshot? get nodeStatus => _nodeStatus;

  Future<void> loadTokens({required String walletAddress}) async {
    await _run(() async {
      final epoch = _epoch;
      await _loadTokensInternal(walletAddress: walletAddress);
      if (epoch == _epoch) await _loadNodeStatusInternal();
    });
  }

  Future<CreatedAvailabilityOperatorToken> createToken({
    required String label,
    required String walletAddress,
    required int expiresInDays,
  }) async {
    CreatedAvailabilityOperatorToken? created;
    await _run(() async {
      final epoch = _epoch;
      final response = await _api.createAvailabilityOperatorToken(
        label: label,
        walletAddress: walletAddress,
        expiresInDays: expiresInDays,
        // The backend owns the current default scope contract. This applies
        // only to explicit token creation; stored tokens retain their scopes.
      );
      final token = (response['token'] ?? '').toString();
      final recordMap = response['record'] is Map<String, dynamic>
          ? response['record'] as Map<String, dynamic>
          : <String, dynamic>{};
      if (!token.startsWith('kubus_node_')) {
        throw StateError('Backend did not return a scoped operator token.');
      }
      if (epoch != _epoch) return;
      created = CreatedAvailabilityOperatorToken(
        token: token,
        record: AvailabilityOperatorTokenRecord.fromJson(recordMap),
      );
      if (epoch != _epoch) return;
      _createdToken = created;
      try {
        await _loadTokensInternal(walletAddress: walletAddress);
        await _loadNodeStatusInternal();
      } catch (e) {
        AppConfig.debugPrint(
          'AvailabilityOperatorProvider token refresh failed after create: $e',
        );
      }
    });
    final made = created;
    if (made == null) throw StateError('Authentication session changed');
    return made;
  }

  Future<void> revokeToken({
    required String tokenId,
    required String walletAddress,
  }) async {
    await _run(() async {
      await _api.revokeAvailabilityOperatorToken(
        tokenId,
        reason: 'user_revoked',
      );
      await _loadTokensInternal(walletAddress: walletAddress);
    });
  }

  void clearCreatedToken() {
    _createdToken = null;
    notifyListeners();
  }

  String buildEnvSnippet({
    required String token,
    required String walletAddress,
  }) {
    final apiBaseUrl =
        AppConfig.baseApiUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return [
      'KUBUS_API_BASE_URL=$apiBaseUrl',
      'KUBUS_OPERATOR_TOKEN=$token',
      'KUBUS_OPERATOR_WALLET=$walletAddress',
      'KUBUS_NODE_LABEL=kubus-node-1',
      'KUBUS_NODE_ENDPOINT_URL=http://127.0.0.1:8080',
      'IPFS_RPC_URL=http://kubo:5001',
      'IPFS_GATEWAY_URL=http://127.0.0.1:8080',
      'LOCAL_STATE_PATH=/var/lib/kubus-node/state.json',
      'LOG_LEVEL=info',
      'HEARTBEAT_INTERVAL_MS=60000',
      'CID_SYNC_INTERVAL_MS=300000',
      'COMMITMENT_INTERVAL_MS=900000',
      'STATUS_INTERVAL_MS=120000',
      'MAX_PINNED_CIDS=100',
      'MAX_PINNED_BYTES=10737418240',
      'CID_CLASS_FILTERS=hot,warm',
      'LOCAL_API_ENABLED=true',
      'LOCAL_API_ALLOW_LAN=true',
      'LOCAL_API_HOST=0.0.0.0',
      'LOCAL_API_PORT=8787',
      'NODE_ENV=production',
    ].join('\n');
  }

  Future<void> _run(Future<void> Function() body) async {
    // While another account's sign-in is being stored, the token still speaks
    // for the previous one.
    if (_api.hasPendingAccountSwitch) return;
    final epoch = _epoch;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await body();
    } catch (e) {
      if (epoch == _epoch) _error = e.toString();
      AppConfig.debugPrint('AvailabilityOperatorProvider failed: $e');
      rethrow;
    } finally {
      if (epoch == _epoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadTokensInternal({required String walletAddress}) async {
    final epoch = _epoch;
    final rows = await _api.listAvailabilityOperatorTokens(
      walletAddress: walletAddress,
    );
    if (epoch != _epoch) return;
    _tokens = rows
        .map(AvailabilityOperatorTokenRecord.fromJson)
        .where((token) => token.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> _loadNodeStatusInternal() async {
    final epoch = _epoch;
    final dashboard = await _api.getAvailabilityAccountOperatorDashboard();
    if (epoch != _epoch) return;
    final statusJson = dashboard?['nodeStatus'] is Map<String, dynamic>
        ? dashboard!['nodeStatus'] as Map<String, dynamic>
        : null;
    if (statusJson == null ||
        statusJson['node'] == null ||
        statusJson['status'] == 'none') {
      _nodeStatus = null;
      return;
    }
    _nodeStatus = AvailabilityNodeStatusSnapshot.fromJson(
      statusJson: statusJson,
      rewardsJson: <String, dynamic>{
        'summary': statusJson['rewardSummary'],
      },
    );
  }
}
