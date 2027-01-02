// DAO and Governance Models
enum ProposalType {
  platformUpdate,
  rewards,
  featureRequest,
  governance,
  community
}

enum ProposalStatus { draft, active, voting, passed, failed, executed }

enum VoteChoice { yes, no, abstain }

enum DAOSignedActionType {
  proposalCreate('proposal.create'),
  voteCast('vote.cast'),
  delegationSet('delegation.set'),
  reviewSubmit('review.submit'),
  reviewDecision('review.decision');

  const DAOSignedActionType(this.apiValue);

  final String apiValue;
}

class DAOSignedEnvelope {
  static const String currentVersion = 'dao-v1';

  final String version;
  final String actionId;
  final DAOSignedActionType actionType;
  final String walletAddress;
  final String publicKey;
  final DateTime timestamp;
  final String nonce;
  final Map<String, dynamic> payload;
  final Map<String, dynamic> references;
  final String signature;
  final String? referenceId;
  final String? referenceCid;

  const DAOSignedEnvelope({
    required this.version,
    required this.actionId,
    required this.actionType,
    required this.walletAddress,
    required this.publicKey,
    required this.timestamp,
    required this.nonce,
    required this.payload,
    required this.references,
    required this.signature,
    this.referenceId,
    this.referenceCid,
  });

  factory DAOSignedEnvelope.unsigned({
    required String actionId,
    required DAOSignedActionType actionType,
    required String walletAddress,
    required String publicKey,
    required DateTime timestamp,
    required String nonce,
    required Map<String, dynamic> payload,
    required Map<String, dynamic> references,
    String? referenceId,
    String? referenceCid,
  }) {
    return DAOSignedEnvelope(
      version: currentVersion,
      actionId: actionId,
      actionType: actionType,
      walletAddress: walletAddress,
      publicKey: publicKey,
      timestamp: timestamp,
      nonce: nonce,
      payload: payload,
      references: references,
      signature: '',
      referenceId: referenceId,
      referenceCid: referenceCid,
    );
  }

  DAOSignedEnvelope withSignature(String signedValue) {
    return DAOSignedEnvelope(
      version: version,
      actionId: actionId,
      actionType: actionType,
      walletAddress: walletAddress,
      publicKey: publicKey,
      timestamp: timestamp,
      nonce: nonce,
      payload: payload,
      references: references,
      signature: signedValue,
      referenceId: referenceId,
      referenceCid: referenceCid,
    );
  }

  Map<String, dynamic> toSigningPayloadJson() {
    return {
      'version': version,
      'actionId': actionId,
      'actionType': actionType.apiValue,
      'walletAddress': walletAddress,
      'publicKey': publicKey,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'nonce': nonce,
      'payload': payload,
      'references': references,
    };
  }

  Map<String, dynamic> toJson() {
    return {
      ...toSigningPayloadJson(),
      if (referenceId != null && referenceId!.isNotEmpty)
        'referenceId': referenceId,
      if (referenceCid != null && referenceCid!.isNotEmpty)
        'referenceCid': referenceCid,
      'signature': signature,
    };
  }
}

class Proposal {
  final String id;
  final String title;
  final String description;
  final ProposalType type;
  final ProposalStatus status;
  final DateTime createdAt;
  final DateTime? votingEndDate;
  final int yesVotes;
  final int noVotes;
  final int abstainVotes;
  final double quorumRequired;

  Proposal({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.status,
    required this.createdAt,
    this.votingEndDate,
    this.yesVotes = 0,
    this.noVotes = 0,
    this.abstainVotes = 0,
    this.quorumRequired = 0.1, // 10%
    // 50%
  });

  int get totalVotes => yesVotes + noVotes + abstainVotes;

  bool get isActive =>
      status == ProposalStatus.active || status == ProposalStatus.voting;

  factory Proposal.fromJson(Map<String, dynamic> json) {
    return Proposal(
      id: json['id'],
      title: json['title'],
      description: json['description'],
      type: ProposalType.values.firstWhere((e) => e.name == json['type']),
      status: ProposalStatus.values.firstWhere((e) => e.name == json['status']),
      createdAt: DateTime.parse(json['createdAt']),
      votingEndDate: json['votingEndDate'] != null
          ? DateTime.parse(json['votingEndDate'])
          : null,
      yesVotes: json['yesVotes'] ?? 0,
      noVotes: json['noVotes'] ?? 0,
      abstainVotes: json['abstainVotes'] ?? 0,
      quorumRequired: json['quorumRequired']?.toDouble() ?? 0.1,
    );
  }
}

class Vote {
  final String id;
  final String proposalId;
  final String voter;
  final VoteChoice choice;
  final int votingPower;
  final DateTime timestamp;

  Vote({
    required this.id,
    required this.proposalId,
    required this.voter,
    required this.choice,
    required this.votingPower,
    required this.timestamp,
  });

  factory Vote.fromJson(Map<String, dynamic> json) {
    return Vote(
      id: json['id'],
      proposalId: json['proposalId'],
      voter: json['voter'],
      choice: VoteChoice.values.firstWhere((e) => e.name == json['choice']),
      votingPower: json['votingPower'],
      timestamp: DateTime.parse(json['timestamp']),
    );
  }
}

class Delegate {
  final String id;
  final String name;
  final String description;
  final String address;
  final int votingPower;
  final int delegatorCount;
  final String? avatarUrl;

  Delegate({
    required this.id,
    required this.name,
    required this.description,
    required this.address,
    required this.votingPower,
    required this.delegatorCount,
    this.avatarUrl,
  });

  factory Delegate.fromJson(Map<String, dynamic> json) {
    return Delegate(
      id: json['id'],
      name: json['name'],
      description: json['description'],
      address: json['address'],
      votingPower: json['votingPower'],
      delegatorCount: json['delegatorCount'],
      avatarUrl: json['avatarUrl'],
    );
  }
}

class DAOTransaction {
  final String id;
  final String type; // 'treasury', 'proposal_execution', 'delegate_reward'
  final String description;
  final double amount;
  final String currency;
  final DateTime timestamp;
  final String status; // 'pending', 'confirmed', 'failed'

  DAOTransaction({
    required this.id,
    required this.type,
    required this.description,
    required this.amount,
    required this.currency,
    required this.timestamp,
    required this.status,
  });

  factory DAOTransaction.fromJson(Map<String, dynamic> json) {
    return DAOTransaction(
      id: json['id'],
      type: json['type'],
      description: json['description'],
      amount: json['amount'].toDouble(),
      currency: json['currency'],
      timestamp: DateTime.parse(json['timestamp']),
      status: json['status'],
    );
  }
}
