import '../../models/exhibition.dart';

/// Rights shown by the client. The API authorizes each mutation independently.
extension ExhibitionWorkspaceRole on Exhibition {
  String get _role => (myRole ?? '').trim().toLowerCase();

  bool get canPublish => const {'owner', 'admin', 'publisher'}.contains(_role);
  bool get canManage =>
      canPublish || const {'host', 'editor', 'curator'}.contains(_role);

  /// The account-scoped mine endpoint also returns legacy rows without a role.
  bool get isHostedByMe => const {'', 'owner', 'host', 'admin'}.contains(_role);
  bool get isMyCollaboration =>
      const {'curator', 'editor', 'publisher', 'viewer'}.contains(_role);
}
