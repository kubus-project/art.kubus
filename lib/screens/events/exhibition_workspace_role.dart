import '../../models/event.dart';
import '../../models/exhibition.dart';

const _owners = {'owner', 'admin'};
const _publishers = {..._owners, 'publisher'};

/// Rights shown by the client. The API authorizes each mutation independently.
extension EventWorkspaceRole on KubusEvent {
  String get _role => (myRole ?? '').trim().toLowerCase();

  bool get canPublish => _publishers.contains(_role);

  /// The host's own account has the owner's rights whatever role the record
  /// names.
  bool _isHostedBy(String? accountId) {
    final account = (accountId ?? '').trim().toLowerCase();
    return account.isNotEmpty && account == host?.id.trim().toLowerCase();
  }

  bool canDelete(String? accountId) =>
      _owners.contains(_role) || _isHostedBy(accountId);

  bool canEdit(String? accountId) =>
      canPublish || _role == 'editor' || _isHostedBy(accountId);

  bool canManage(String? accountId) => canEdit(accountId) || _role == 'curator';
}

/// The same for an exhibition.
extension ExhibitionWorkspaceRole on Exhibition {
  String get _role => (myRole ?? '').trim().toLowerCase();

  bool get canPublish => _publishers.contains(_role);
  bool get canDelete => _owners.contains(_role) || _role == 'host';
  bool get canManage =>
      canPublish || const {'host', 'editor', 'curator'}.contains(_role);

  /// The account-scoped mine endpoint also returns legacy rows without a role.
  bool get isHostedByMe => const {'', 'owner', 'host', 'admin'}.contains(_role);
  bool get isMyCollaboration =>
      const {'curator', 'editor', 'publisher', 'viewer'}.contains(_role);
}
