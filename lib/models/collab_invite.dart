import 'event.dart';
import '../utils/record_values.dart';

class CollabInvite {
  final String id;
  final String entityType;
  final String entityId;
  final String invitedByUserId;
  final UserSummaryDto? invitedBy;
  final String role;
  final String status; // pending|accepted|declined|expired
  final DateTime? createdAt;
  final DateTime? expiresAt;

  const CollabInvite({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.invitedByUserId,
    this.invitedBy,
    required this.role,
    required this.status,
    this.createdAt,
    this.expiresAt,
  });

  bool get isPending => status.toLowerCase() == 'pending';

  factory CollabInvite.fromJson(Map<String, dynamic> json) {
    final invitedByRaw = json['invitedBy'] ?? json['invited_by'];
    return CollabInvite(
      id: (json['id'] ?? '').toString(),
      entityType: (json['entityType'] ?? json['entity_type'] ?? '').toString(),
      entityId: (json['entityId'] ?? json['entity_id'] ?? '').toString(),
      invitedByUserId:
          (json['invitedByUserId'] ?? json['invited_by_user_id'] ?? '')
              .toString(),
      invitedBy: invitedByRaw is Map<String, dynamic>
          ? UserSummaryDto.fromJson(invitedByRaw)
          : null,
      role: (json['role'] ?? 'viewer').toString(),
      status: (json['status'] ?? 'pending').toString(),
      createdAt: RecordValues.date(
        json['createdAt'] ?? json['created_at'],
        trim: false,
      ),
      expiresAt: RecordValues.date(
        json['expiresAt'] ?? json['expires_at'],
        trim: false,
      ),
    );
  }
}
