import 'event.dart';

class CollabMember {
  final String userId;
  final String role;
  final UserSummaryDto? user;

  const CollabMember({
    required this.userId,
    required this.role,
    this.user,
  });

  factory CollabMember.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    return CollabMember(
      userId: (json['userId'] ??
              json['memberUserId'] ??
              json['member_user_id'] ??
              '')
          .toString(),
      role: (json['role'] ?? '').toString(),
      user: userRaw is Map<String, dynamic>
          ? UserSummaryDto.fromJson(userRaw)
          : null,
    );
  }
}
