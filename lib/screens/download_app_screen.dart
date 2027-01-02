import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/place_navigation.dart';
import '../l10n/app_localizations.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/kubus_snackbar.dart';
import '../widgets/navigation/kubus_island.dart';
import '../widgets/navigation/kubus_page.dart';
import '../widgets/navigation/kubus_place.dart';
import 'desktop/desktop_shell_scope.dart';

/// What AR shows in a browser: why there is no camera view here, the one build
/// that can be had, and the way back to browsing. No code to scan and no store
/// button until there is a real one behind it (R55.6).
class DownloadAppScreen extends StatelessWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const DownloadAppScreen({super.key});

  @override
  bool get ownsDesktopBack => true;

  static final Uri releases =
      Uri.parse('https://github.com/kubus-project/art.kubus/releases');

  Future<void> _openReleases(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(releases, mode: LaunchMode.externalApplication);
    } catch (_) {
      // The existing failure snackbar handles a launcher exception.
    }
    if (opened || !messenger.mounted) return;
    messenger.showKubusSnackBar(SnackBar(
      content: Text(l10n.downloadAppCouldNotOpenStoreToast('$releases')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final hostBack = DesktopPagePresentation.maybeOf(context)?.onBack;
    final pushed = ModalRoute.of(context)?.canPop ?? false;
    void browse() {
      if (hostBack != null) return hostBack();
      if (pushed) {
        unawaited(Navigator.of(context).maybePop());
      } else {
        unawaited(openShellTab(context, 0));
      }
    }

    const square = RoundedRectangleBorder();
    return KubusPage(
      title: l10n.downloadViewInArWord,
      place: KubusPlace.ar,
      isTab: !pushed && hostBack == null,
      onBack: hostBack,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.downloadViewInArHeading, style: type.heading),
                  const SizedBox(height: KubusSpace.s8),
                  Text(l10n.downloadViewInArSentence, style: type.body),
                  const SizedBox(height: KubusSpace.s34),
                  FilledButton(
                    onPressed: () => unawaited(_openReleases(context)),
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.ink,
                      foregroundColor: colors.ground,
                      minimumSize: const Size(144, 48),
                      shape: square,
                      textStyle: type.control,
                    ),
                    child: Text(l10n.downloadTestBuildButton),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Text(l10n.downloadTestBuildNote, style: type.body),
                  const SizedBox(height: KubusSpace.s21),
                  TextButton(
                    onPressed: browse,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.active,
                      minimumSize: const Size(44, 48),
                      padding: EdgeInsets.zero,
                      shape: square,
                      textStyle: type.body.copyWith(
                          fontWeight: FontWeight.w800,
                          decoration: TextDecoration.underline),
                    ),
                    child: Text(l10n.downloadAppContinueBrowsingButton),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
