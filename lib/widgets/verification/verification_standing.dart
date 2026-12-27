import 'package:flutter/material.dart';

import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../dashboard/kubus_dashboard_chrome.dart';
import '../inline_loading.dart';

/// Where an account stands with a review: a heading, the state as a 13 px
/// square and words, what the server said, and what can be done now. It stands
/// on the page's ground, with no box around it.
class VerificationStanding extends StatelessWidget {
  const VerificationStanding({
    super.key,
    required this.title,
    required this.tone,
    this.description,
    this.statusLabel,
    this.detail,
    this.isLoading = false,
    this.actions = const <Widget>[],
  });

  final String title;
  final KubusStatusTone tone;
  final String? description;
  final String? statusLabel;
  final String? detail;
  final bool isLoading;

  /// The one filled action first, then underlined links.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final secondary = type.body.copyWith(color: colors.secondary);
    bool said(String? value) => value != null && value.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KubusSpace.s13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: KubusFamilyBrandText(title, style: type.subheading),
          ),
          if (said(description)) ...[
            const SizedBox(height: KubusSpace.s8),
            KubusFamilyBrandText(description!, style: secondary),
          ],
          if (statusLabel != null) ...[
            const SizedBox(height: KubusSpace.s13),
            Row(
              children: [
                ExcludeSemantics(
                  child: ColoredBox(
                    color:
                        kubusStatusToneColor(KubusColorRoles.of(context), tone),
                    child: const SizedBox.square(dimension: KubusSpace.s13),
                  ),
                ),
                const SizedBox(width: KubusSpace.s8),
                Expanded(
                  child: Text(statusLabel!, style: type.rowTitle),
                ),
              ],
            ),
          ],
          if (said(detail)) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusFamilyBrandText(detail!, style: type.body),
          ],
          if (isLoading) ...[
            const SizedBox(height: KubusSpace.s13),
            const SizedBox.square(
              dimension: 18,
              child: InlineLoading(tileSize: 4),
            ),
          ],
          for (var i = 0; i < actions.length; i++) ...[
            SizedBox(height: i == 0 ? KubusSpace.s21 : KubusSpace.s8),
            actions[i],
          ],
        ],
      ),
    );
  }
}
