import 'package:art_kubus/widgets/auth_methods_panel.dart';
import 'package:art_kubus/models/protected_action_requirements.dart';
import 'package:flutter/material.dart';

class RegisterScreen extends StatelessWidget {
  const RegisterScreen({
    super.key,
    this.redirectRoute,
    this.redirectArguments,
    this.signInBelow = false,
  });

  /// Opened from sign-in, which still stands below.
  final bool signInBelow;

  /// Route to return to once the account exists. Carried through from the
  /// contextual activation prompt so a guest lands back on the exact entity
  /// they were trying to act on instead of a generic shell.
  final String? redirectRoute;
  final Object? redirectArguments;

  @override
  Widget build(BuildContext context) {
    final routeArguments = ModalRoute.of(context)?.settings.arguments;
    final routeRequirements = routeArguments is Map
        ? ProtectedActionRequirements.fromStorage(
            routeArguments['requirements']?.toString(),
          )
        : null;
    return AuthMethodsPanel(
      googleAuthOrigin: 'register',
      redirectRoute: redirectRoute,
      redirectArguments: redirectArguments,
      requirements:
          routeRequirements ?? ProtectedActionRequirements.accountOnly,
      signInBelow: signInBelow,
    );
  }
}
