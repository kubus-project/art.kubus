import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import 'kubus_family_brand.dart';
import 'kubus_icon.dart';
import 'kubus_whole_words.dart';

/// Frees what the opener of a sheet holds, such as a text controller, once the
/// sheet has slid away. The future of [showKubusSheet] ends when the route is
/// popped, while its fields are still on screen.
class KubusDisposedWithSheet extends StatefulWidget {
  const KubusDisposedWithSheet({
    super.key,
    required this.onDispose,
    required this.child,
  });

  final VoidCallback onDispose;
  final Widget child;

  @override
  State<KubusDisposedWithSheet> createState() => _KubusDisposedWithSheetState();
}

class _KubusDisposedWithSheetState extends State<KubusDisposedWithSheet> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Opens a sheet in the family look: from the foot of a phone, and as the
/// centred 532 px panel on a wider window.
///
/// [builder] gives the content below the [title]. It scrolls by itself only if
/// it brings its own scroll view; otherwise the sheet scrolls it.
Future<T?> showKubusSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required String title,
  Widget? titleContent,
  bool showCloseButton = true,
  bool isDismissible = true,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  // False only for a sheet that belongs to signing in itself.
  bool closesWithAccount = true,
  // For a sheet that only shows or offers choices: a tap beside it closes it on
  // a wide window too, as it does on a phone.
  bool tapBesideCloses = false,
}) {
  if (MediaQuery.sizeOf(context).width >= KubusGrid.tabletFrom) {
    return showKubusDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      tapBesideCloses: tapBesideCloses && isDismissible,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: (dialogContext) => KubusAlertDialog(
        closesWithAccount: closesWithAccount,
        // The cross ends where the content ends: its box is 12 wider.
        titlePadding: showCloseButton
            ? const EdgeInsets.fromLTRB(KubusSpace.s34, KubusSpace.s34,
                KubusSpace.s34 - 12, KubusSpace.s13)
            : null,
        title: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: titleContent ??
                    KubusWholeWords(
                      child: Text(
                        title,
                        style: KubusFamilyType.of(dialogContext).subheading,
                      ),
                    ),
              ),
            ),
            if (showCloseButton)
              IconButton(
                tooltip:
                    MaterialLocalizations.of(dialogContext).closeButtonTooltip,
                onPressed: () => Navigator.of(dialogContext).pop(),
                icon: const KubusIcon(KubusGlyph.close),
              ),
          ],
        ),
        content: builder(dialogContext),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    backgroundColor: Colors.transparent,
    barrierColor: kubusBarrierColor(context),
    shape: const RoundedRectangleBorder(),
    builder: (sheetContext) => BackdropGlassSheet(
      closesWithAccount: closesWithAccount,
      child: Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: titleContent ??
                  KubusWholeWords(
                    child: Text(
                      title,
                      style: KubusFamilyType.of(sheetContext).subheading,
                    ),
                  ),
            ),
            const SizedBox(height: KubusSpace.s13),
            Flexible(
              child: SingleChildScrollView(child: builder(sheetContext)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// One choice in a sheet: its words on the sheet's left edge, the whole width
/// to press.
class KubusOptionRow extends StatelessWidget {
  const KubusOptionRow({
    super.key,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.trailing,
    this.subtitle,
  });

  final String label;

  /// Null while the choice cannot be made.
  final VoidCallback? onTap;
  final bool destructive;
  final Widget? trailing;

  /// What the choice means, under its words.
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        enabled: onTap != null,
        contentPadding: EdgeInsets.zero,
        minTileHeight: 48,
        shape: const RoundedRectangleBorder(),
        title: KubusFamilyBrandText(
          label,
          style: KubusFamilyType.of(context).rowTitle.copyWith(
                color: onTap == null
                    ? colors.secondary
                    : destructive
                        ? KubusColorRoles.of(context).destructive
                        : colors.ink,
              ),
        ),
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}
