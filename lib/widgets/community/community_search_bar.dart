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
    this.width,
    this.height = KubusHeaderMetrics.searchBarHeight,
    this.autofocus = false,
    this.flat = false,
  });

  final KubusSearchController controller;
  final String hintText;
  final String semanticsLabel;
  final ValueChanged<String>? onSubmitted;
  final Widget Function(BuildContext context, String query)? trailingBuilder;
  final double? width;
  final double height;
  final bool autofocus;

  /// The family's flat field (square, ground, one ink edge, no blur), as the
  /// phone Feed draws it. Desktop keeps the default field.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final search = KubusGeneralSearch(
      controller: controller,
      hintText: hintText,
      semanticsLabel: semanticsLabel,
      autofocus: autofocus,
      onSubmitted: onSubmitted,
      trailingBuilder: trailingBuilder,
      style:
          flat ? KubusSearchBarStyle.flat(KubusColorRoles.of(context)) : null,
    );

    if (width == null) {
      return SizedBox(height: height, child: search);
    }

    return SizedBox(
      width: width,
      height: height,
      child: search,
    );
  }
}
