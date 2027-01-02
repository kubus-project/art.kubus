enum AttestationType {
  attendance,
  approval,
  participationProof,
  curatorial,
  institutional,
  collectibleProof,
}

AttestationType _attestationTypeFromValue(String? value) {
  final normalized = (value ?? '').trim().toLowerCase();
  switch (normalized) {
    case 'attendance':
      return AttestationType.attendance;
    case 'approval':
      return AttestationType.approval;
    case 'participation_proof':
    case 'participationproof':
      return AttestationType.participationProof;
    case 'curatorial':
      return AttestationType.curatorial;
    case 'institutional':
      return AttestationType.institutional;
    case 'collectible_proof':
    case 'collectibleproof':
      return AttestationType.collectibleProof;
    default:
      return AttestationType.participationProof;
  }
}

enum AttestationMintPolicy {
  none,
  optional,
  required,
}

AttestationMintPolicy _attestationMintPolicyFromValue(String? value) {
  final normalized = (value ?? '').trim().toLowerCase();
  switch (normalized) {
    case 'required':
      return AttestationMintPolicy.required;
    case 'optional':
      return AttestationMintPolicy.optional;
    case 'none':
    default:
      return AttestationMintPolicy.none;
  }
}

class AttestationMintDetails {
  const AttestationMintDetails({
    required this.eligible,
    required this.policy,
    required this.status,
  });

  final bool eligible;
  final AttestationMintPolicy policy;
  final String status;

  factory AttestationMintDetails.fromJson(Map<String, dynamic> json) {
    return AttestationMintDetails(
      eligible: json['eligible'] == true,
      policy: _attestationMintPolicyFromValue(json['policy']?.toString()),
      status: (json['status'] ?? '').toString(),
    );
  }
}

class UnifiedAttestation {
  const UnifiedAttestation({
    required this.id,
    required this.type,
    required this.status,
    required this.mint,
    this.issuedAt,
  });

  final String id;
  final AttestationType type;
  final String status;
  final AttestationMintDetails mint;
  final DateTime? issuedAt;

  factory UnifiedAttestation.fromJson(Map<String, dynamic> json) {
    final mintRaw = json['mint'];
    final mint = mintRaw is Map<String, dynamic>
        ? AttestationMintDetails.fromJson(mintRaw)
        : AttestationMintDetails.fromJson(const <String, dynamic>{});

    return UnifiedAttestation(
      id: (json['id'] ?? '').toString(),
      type: _attestationTypeFromValue(json['type']?.toString()),
      status: (json['status'] ?? '').toString(),
      mint: mint,
      issuedAt: DateTime.tryParse(
          (json['issuedAt'] ?? json['issued_at'] ?? '').toString()),
    );
  }
}
