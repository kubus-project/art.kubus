import '../services/auth/auth_deep_link_parser.dart';
import 'deep_link_provider.dart';

class AuthDeepLinkProvider extends PendingTarget<AuthDeepLinkTarget> {
  void setPending(AuthDeepLinkTarget? target) {
    if (pending?.signature() == target?.signature()) return;
    setPendingTarget(target);
  }
}
