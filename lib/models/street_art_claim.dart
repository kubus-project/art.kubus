enum StreetArtClaimStatus {
  pendingOwnerReview,
  pendingDaoReview,
  approved,
  rejectedOwner,
  rejectedDao,
  unknown,
}

enum StreetArtClaimStage {
  ownerReview,
  daoReview,
  resolved,
  unknown,
}

enum StreetArtClaimReviewAction {
  approve,
  reject,
  escalate,
  approveDao,
  rejectDao,
}

extension StreetArtClaimReviewActionApi on StreetArtClaimReviewAction {
  String get apiValue {
    switch (this) {
      case StreetArtClaimReviewAction.approve:
        return 'approve';
      case StreetArtClaimReviewAction.reject:
        return 'reject';
      case StreetArtClaimReviewAction.escalate:
        return 'escalate';
      case StreetArtClaimReviewAction.approveDao:
        return 'approve_dao';
      case StreetArtClaimReviewAction.rejectDao:
        return 'reject_dao';
    }
  }
}

class StreetArtClaim {
  const StreetArtClaim({
    required this.id,
    required this.claimantWallet,
    required this.reason,
    required this.status,
    required this.reviewStage,
    this.claimantProfileName,
    this.evidenceUrl,
    this.ownerUserId,
  });

  final String id;
  final String claimantWallet;
  final String? claimantProfileName;
  final String? evidenceUrl;
  final String reason;
  final StreetArtClaimStatus status;
  final StreetArtClaimStage reviewStage;
  final String? ownerUserId;

  bool get isResolved => reviewStage == StreetArtClaimStage.resolved;
  bool get isOpen => !isResolved;

  factory StreetArtClaim.fromJson(Map<String, dynamic> json) {
    String readString(List<String> keys) {
      for (final key in keys) {
        final raw = json[key];
        if (raw == null) continue;
        final value = raw.toString().trim();
        if (value.isNotEmpty) return value;
      }
      return '';
    }

    String? readNullableString(List<String> keys) {
      final value = readString(keys);
      return value.isEmpty ? null : value;
    }

    final statusRaw = readString(const ['status']);
    final stageRaw = readString(const ['reviewStage', 'review_stage']);

    return StreetArtClaim(
      id: readString(const ['id']),
      claimantWallet: readString(const ['claimantWallet', 'claimant_wallet']),
      claimantProfileName: readNullableString(
        const ['claimantProfileName', 'claimant_profile_name'],
      ),
      evidenceUrl: readNullableString(const ['evidenceUrl', 'evidence_url']),
      reason: readString(const ['reason']),
      status: _parseStatus(statusRaw),
      reviewStage: _parseStage(stageRaw),
      ownerUserId: readNullableString(const ['ownerUserId', 'owner_user_id']),
    );
  }

  static StreetArtClaimStatus _parseStatus(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'pending_owner_review':
        return StreetArtClaimStatus.pendingOwnerReview;
      case 'pending_dao_review':
        return StreetArtClaimStatus.pendingDaoReview;
      case 'approved':
        return StreetArtClaimStatus.approved;
      case 'rejected_owner':
        return StreetArtClaimStatus.rejectedOwner;
      case 'rejected_dao':
        return StreetArtClaimStatus.rejectedDao;
      default:
        return StreetArtClaimStatus.unknown;
    }
  }

  static StreetArtClaimStage _parseStage(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'owner_review':
        return StreetArtClaimStage.ownerReview;
      case 'dao_review':
        return StreetArtClaimStage.daoReview;
      case 'resolved':
        return StreetArtClaimStage.resolved;
      default:
        return StreetArtClaimStage.unknown;
    }
  }
}
