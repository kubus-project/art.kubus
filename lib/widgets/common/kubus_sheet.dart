import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import '../glass_components.dart';
import 'kubus_whole_words.dart';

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
  bool isDismissible = true,
  bool useRootNavigator = false,
  RouteSettings? routeSettings,
  // False only for a sheet that belongs to signing in itself.
  bool closesWithAccount = true,
}) {
  if (MediaQuery.sizeOf(context).width >= KubusGrid.tabletFrom) {
    return showKubusDialog<T>(
      context: context,
      barrierDismissible: isDismissible,
      useRootNavigator: useRootNavigator,
      routeSettings: routeSettings,
      builder: (dialogContext) => KubusAlertDialog(
        closesWithAccount: closesWithAccount,
        title: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: titleContent ?? KubusWholeWords(child: Text(title)),
              ),
            ),
            IconButton(
              tooltip:
                  MaterialLocalizations.of(dialogContext).closeButtonTooltip,
              onPressed: () => Navigator.of(dialogContext).pop(),
              icon: const Icon(Icons.close),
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
    barrierColor: Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(Colors.black, KubusFamilyColors.light.ink, .5)!
            .withValues(alpha: .72)
        : KubusFamilyColors.light.ink.withValues(alpha: .45),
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
