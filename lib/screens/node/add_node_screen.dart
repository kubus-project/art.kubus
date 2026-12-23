import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/node/node_installation_pairing.dart';

/// The page for authorizing a freshly installed kubus Node with its setup code.
class AddNodeScreen extends StatelessWidget implements KubusIslandAware {
  const AddNodeScreen({super.key, this.focusSetupCode = false});

  /// True where the person asked to enter a code.
  final bool focusSetupCode;

  static Future<bool?> show(BuildContext context,
          {bool focusSetupCode = false}) =>
      Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => AddNodeScreen(focusSetupCode: focusSetupCode),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Beside the word the explanation has room; enlarged text needs the line.
    final underWord = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return KubusPage(
      title: l10n.kubusNodeAddTitle,
      place: KubusPlace.node,
      underHighEnd: underWord
          ? KubusFamilyBrandText(
              l10n.kubusAddNodeIntro,
              style: KubusFamilyType.of(context).small,
            )
          : null,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 480,
              child: NodeInstallationPairing(
                showIntro: !underWord,
                autofocus: focusSetupCode,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
