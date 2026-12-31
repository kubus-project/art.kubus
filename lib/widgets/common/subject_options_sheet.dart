import 'package:flutter/material.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import 'kubus_family_brand.dart';
import 'kubus_sheet.dart';
import 'kubus_whole_words.dart';
import '../glass_components.dart';
import '../../widgets/common/kubus_account_watch.dart';
import 'kubus_stock_icon.dart';

class SubjectOptionsAction {
  final String id;
  final IconData? icon;
  final String label;
  final bool isDestructive;
  final bool enabled;
  final VoidCallback onSelected;

  const SubjectOptionsAction({
    required this.id,
    this.icon,
    required this.label,
    required this.onSelected,
    this.isDestructive = false,
    this.enabled = true,
  });
}

/// How [showSubjectOptionsSheet] is presented.
enum SubjectOptionsPresentation {
  /// The family sheet: from the foot of a phone, a centred panel when wide.
  adaptive,

  /// A centered, constrained management dialog. Opt in only where the caller
  /// is a desktop surface; every other caller keeps [adaptive].
  centeredDialog,
}

Future<void> showSubjectOptionsSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<SubjectOptionsAction> actions,
  SubjectOptionsPresentation presentation = SubjectOptionsPresentation.adaptive,
  void Function(Route<dynamic>?)? onRouteOpened,
}) async {
  if (actions.isEmpty) return;

  if (presentation == SubjectOptionsPresentation.centeredDialog) {
    final chosen = await _showSubjectOptionsDialog(
      context: context,
      title: title,
      subtitle: subtitle,
      actions: actions,
      onRouteOpened: onRouteOpened,
    );
    chosen?.onSelected();
    return;
  }

  var selectionMade = false;
  final selectedAction = await showKubusSheet<SubjectOptionsAction>(
    context: context,
    title: title,
    titleContent: _SubjectOptionsTitle(title: title, subtitle: subtitle),
    builder: (sheetContext) {
      onRouteOpened?.call(ModalRoute.of(sheetContext));
      return _SubjectOptionsList(
        actions: actions,
        onChoose: (action) {
          if (selectionMade) return;
          selectionMade = true;
          Navigator.of(sheetContext).pop(action);
        },
      );
    },
  );
  selectedAction?.onSelected();
}

/// The name of the thing the options act on, with its kind under it.
class _SubjectOptionsTitle extends StatelessWidget {
  const _SubjectOptionsTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final kind = subtitle?.trim() ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KubusWholeWords(
          child: KubusFamilyBrandText(title, style: type.subheading),
        ),
        if (kind.isNotEmpty) KubusFamilyBrandText(kind, style: type.small),
      ],
    );
  }
}

/// The options as plain rows, shared by the sheet and the centered dialog.
class _SubjectOptionsList extends StatelessWidget {
  const _SubjectOptionsList({required this.actions, required this.onChoose});

  final List<SubjectOptionsAction> actions;
  final ValueChanged<SubjectOptionsAction> onChoose;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final action in actions)
            KubusOptionRow(
              key: ValueKey<String>('option-${action.id}'),
              label: action.label,
              destructive: action.isDestructive,
              onTap: action.enabled ? () => onChoose(action) : null,
            ),
        ],
      );
}

/// The centered management dialog. Escape, the close control and the scrim
/// dismiss it; focus returns to the caller's control when it closes. Reduced
/// motion removes the transition.
Future<SubjectOptionsAction?> _showSubjectOptionsDialog({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<SubjectOptionsAction> actions,
  void Function(Route<dynamic>?)? onRouteOpened,
}) {
  final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  // The control that opened the dialog gets focus back when it closes.
  final openerFocus = FocusManager.instance.primaryFocus;
  var selectionMade = false;

  // showGeneralDialog rather than showKubusDialog: that helper wraps the route
  // in a full-screen ColoredBox, which swallows the scrim tap, so an outside
  // click could never dismiss it. Only this dialog is affected by the change.
  final dialog = showAccountGeneralDialog<SubjectOptionsAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Theme.of(context)
        .colorScheme
        .scrim
        .withValues(alpha: KubusGlassEffects.backdropDimming),
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
    pageBuilder: (routeContext, animation, secondaryAnimation) {
      onRouteOpened?.call(ModalRoute.of(routeContext));
      return SafeArea(
        child: Center(
          child: _buildSubjectOptionsDialog(
            routeContext,
            title: title,
            subtitle: subtitle,
            actions: actions,
            onChoose: (action) {
              if (selectionMade) return;
              selectionMade = true;
              Navigator.of(routeContext).pop(action);
            },
          ),
        ),
      );
    },
    transitionBuilder: (routeContext, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(opacity: curved, child: child);
    },
  );

  return dialog.then((chosen) {
    final opener = openerFocus;
    if (opener != null && opener.context != null && opener.canRequestFocus) {
      opener.requestFocus();
    }
    return chosen;
  });
}

Widget _buildSubjectOptionsDialog(
  BuildContext dialogContext, {
  required String title,
  String? subtitle,
  required List<SubjectOptionsAction> actions,
  required ValueChanged<SubjectOptionsAction> onChoose,
}) {
  return KubusAlertDialog(
    size: KubusDialogSize.standard,
    scrollable: true,
    semanticLabel: title,
    titlePadding: const EdgeInsets.fromLTRB(
      KubusSpace.s34,
      KubusSpace.s34,
      KubusSpace.s34 - 12,
      KubusSpace.s13,
    ),
    title: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _SubjectOptionsTitle(title: title, subtitle: subtitle),
        ),
        const SizedBox(width: KubusSpace.s13),
        IconButton(
          tooltip: MaterialLocalizations.of(dialogContext).closeButtonTooltip,
          onPressed: () => Navigator.of(dialogContext).pop(),
          icon: const KubusStockIcon(Icons.close),
        ),
      ],
    ),
    content: _SubjectOptionsList(actions: actions, onChoose: onChoose),
  );
}
