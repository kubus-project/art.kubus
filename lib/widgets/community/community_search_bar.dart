import 'package:flutter/material.dart';

import '../../widgets/search/kubus_general_search.dart';
import '../../widgets/search/kubus_search_bar.dart';
import '../../widgets/search/kubus_search_controller.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';

class CommunitySearchBar extends StatelessWidget {
  const CommunitySearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.semanticsLabel,
    this.onSubmitted,
    this.trailingBuilder,
    this.autofocus = false,
  });

  final KubusSearchController controller;
  final String hintText;
  final String semanticsLabel;
  final ValueChanged<String>? onSubmitted;
  final Widget Function(BuildContext context, String query)? trailingBuilder;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    // The family's flat field: square, ground, one ink edge, no blur.
    return SizedBox(
      height: KubusHeaderMetrics.searchBarHeight,
      child: KubusGeneralSearch(
        controller: controller,
        hintText: hintText,
        semanticsLabel: semanticsLabel,
        autofocus: autofocus,
        onSubmitted: onSubmitted,
        trailingBuilder: trailingBuilder,
        style: KubusSearchBarStyle.flat(KubusColorRoles.of(context)),
      ),
    );
  }
}
