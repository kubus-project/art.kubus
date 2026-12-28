import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/support_links.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../home/home_parts.dart';
import '../../widgets/kubus_snackbar.dart';

/// The closing section on Home. Let translated actions wrap independently.
class SupportSectionCard extends StatelessWidget {
  const SupportSectionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HomeHeading(l.supportSectionTitle),
      KubusFamilyBrandText(l.supportSectionSubtitle, style: type.body),
      Align(
          alignment: Alignment.centerLeft,
          child: HomeLink(l.supportSectionMoreInfo, () => _info(context))),
      for (final link in [
        (l.supportMethodKofi, l.supportMethodKofiHint, SupportLinks.kofiUrl),
        (
          l.supportMethodPaypal,
          l.supportMethodPaypalHint,
          SupportLinks.paypalDonateUrl
        ),
        (
          l.supportMethodGithubSponsors,
          l.supportMethodGithubSponsorsHint,
          SupportLinks.githubSponsorsUrl
        )
      ])
        HomeRow(
            HomeEntry(link.$1, () => _open(context, link.$3), detail: link.$2),
            arrow: true)
    ]);
  }

  void _feedback() {
    if (AppConfig.enableHapticFeedback && !kIsWeb) {
      HapticFeedback.selectionClick();
    }
  }

  Future<void> _open(BuildContext context, String url) async {
    _feedback();
    try {
      if (await launchUrl(Uri.parse(url),
          mode: SupportLinks.preferredLaunchMode)) {
        return;
      }
    } catch (_) {
      // The platform may reject a missing or blocked external handler.
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showKubusSnackBar(SnackBar(
        content: Text(AppLocalizations.of(context)!.commonSomethingWentWrong)));
  }

  void _info(BuildContext context) {
    _feedback();
    final l = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
            backgroundColor: KubusFamilyColors.of(ctx).ground,
            insetPadding: const EdgeInsets.all(KubusSpace.s21),
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(KubusSpace.s21),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: KubusSpace.s13,
                    children: [
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                                child: Text(l.supportDialogTitle,
                                    style: type.subheading)),
                            HomeSquare(KubusGlyph.close, l.commonClose,
                                () => Navigator.pop(ctx))
                          ]),
                      Text(l.supportDialogSubtitle, style: type.body),
                      for (final tier in [
                        (l.supportTier5Amount, l.supportTier5Body),
                        (l.supportTier15Amount, l.supportTier15Body),
                        (l.supportTier50Amount, l.supportTier50Body)
                      ]) ...[
                        Text(tier.$1, style: type.rowTitle),
                        KubusFamilyBrandText(tier.$2, style: type.body)
                      ],
                      HomeLink(l.commonClose, () => Navigator.pop(ctx))
                    ]))));
  }
}
