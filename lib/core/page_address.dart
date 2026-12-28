import 'package:flutter/widgets.dart';

import '../screens/desktop/desktop_shell_scope.dart';
import 'public_entry_navigation.dart';

/// A page of the app that is opened without a named route of its own keeps its
/// web address while it is the page on screen: a reload or a copied link then
/// opens the same page again, whether it was reached by address or from inside
/// the app. Closing it gives the bar back to the page beneath.
mixin KubusPageAddress<T extends StatefulWidget> on State<T> {
  /// The path that opens this page.
  String get pageAddress;

  /// Shows [uri] on this page when the browser goes to it, and answers whether
  /// the page did. A page whose address names an open part overrides this.
  bool showAddress(Uri uri) => uri.path == Uri.parse(pageAddress).path;

  Object? _claim;
  bool _onTop = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final onTop = !(DesktopShellScope.of(context)?.isCovered ?? false);
    final changed = _claim == null || onTop != _onTop;
    _onTop = onTop;
    _claim ??= PublicEntryNavigation.instance.claimPageAddress(
      context,
      address: () => _onTop ? pageAddress : null,
      restore: (uri) => _onTop && showAddress(uri),
    );
    if (changed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) PublicEntryNavigation.instance.visibilityChanged();
      });
    }
  }

  /// Call after [pageAddress] became another one while the page stays open.
  void pageAddressChanged() =>
      PublicEntryNavigation.instance.visibilityChanged();

  @override
  void dispose() {
    final claim = _claim;
    // The address follows once the tree has settled.
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => PublicEntryNavigation.instance.releasePageAddress(claim));
    super.dispose();
  }
}
