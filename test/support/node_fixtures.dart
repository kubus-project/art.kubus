import 'package:art_kubus/models/kubus_node_models.dart';
import 'package:art_kubus/providers/kubus_node_provider.dart';

/// A node as the app sees it, with nothing reaching the wire.
class FakeNode extends KubusNodeProvider {
  FakeNode({
    this.paired = true,
    KubusNodeConnectionState? state,
    this.detail = KubusNodeConnectionDetail.lanConnected,
    this.snapshot,
    this.jobs = const <KubusNodeJob>[],
    this.settings = const <String, dynamic>{},
    this.owned = const <Map<String, dynamic>>[],
    this.ownedRead = true,
    this.error,
    this.failSave = false,
    this.pairFailure,
  }) : _state = state ??
            (paired
                ? KubusNodeConnectionState.paired
                : KubusNodeConnectionState.unpaired);

  final bool paired;
  final KubusNodeConnectionState _state;
  final KubusNodeConnectionDetail detail;
  @override
  final KubusNodeSnapshot? snapshot;
  @override
  final List<KubusNodeJob> jobs;
  final Map<String, dynamic> settings;
  final List<Map<String, dynamic>> owned;

  /// The fake's list stands for one that was read.
  final bool ownedRead;
  @override
  bool get ownedNodesRead => ownedRead;
  @override
  final String? error;
  final bool failSave;
  final Object? pairFailure;
  final List<Map<String, dynamic>> saved = <Map<String, dynamic>>[];

  @override
  bool get isPaired => paired;
  @override
  KubusNodeConnectionState get state => _state;
  @override
  KubusNodeConnectionDetail get connectionDetail => detail;
  @override
  Map<String, dynamic> get computeSettings => settings;
  @override
  bool get computeSettingsAvailable => settings.isNotEmpty;
  @override
  List<Map<String, dynamic>> get ownedNodes => owned;
  @override
  Future<void> loadOwnedNodes() async {}
  @override
  Future<void> refresh() async {}
  @override
  Future<void> pair(KubusNodePairingPayload payload) async {
    if (pairFailure case final failure?) throw failure;
  }

  @override
  Future<Map<String, dynamic>> lookupInstallation(String code) async =>
      <String, dynamic>{
        'installationId': 'one',
        'label': 'Studio tower',
        'fingerprint': '4f2a9c1e77b0aa10',
      };

  @override
  Future<void> updateComputeSettings(Map<String, dynamic> patch) async {
    if (failSave) throw StateError('node-internal refusal');
    saved.add(patch);
  }
}

const KubusNodeSnapshot fullSnapshot = KubusNodeSnapshot(
  info: <String, dynamic>{'label': 'Studio tower'},
  status: <String, dynamic>{
    'participation': <String, dynamic>{'state': 'CONTRIBUTING'},
    'jobs': <String, dynamic>{'running': 2, 'queued': 0},
    'captures': 3,
  },
  capabilities: <Map<String, dynamic>>[],
  worker: <String, dynamic>{
    'status': 'ready',
    'gpu': <String, dynamic>{'available': true, 'name': 'RTX 3080 Ti'},
  },
  storage: <String, dynamic>{
    'publicReplicaBytes': 524288000,
    'privateCaptureBytes': 188743680,
    'repoBytes': 545259520,
    'storageMaxBytes': 1073741824,
  },
  network: <String, dynamic>{
    'peerId': 'example-peer',
    'nodeId': 'example-node'
  },
);

const Map<String, dynamic> fullSettings = <String, dynamic>{
  'enabled': true,
  'paused': false,
  'maxConcurrency': 1,
};

const List<KubusNodeJob> runningJobs = <KubusNodeJob>[
  KubusNodeJob(
      id: 'a', type: 'spatial.reconstruct', state: 'running', progress: 0.62),
  KubusNodeJob(
      id: 'b', type: 'spatial.reconstruct', state: 'queued', progress: 0),
];
