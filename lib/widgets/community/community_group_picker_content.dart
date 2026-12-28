import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/community_group.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/forms/kubus_form.dart'
    show KubusFlatFieldNode, kubusFlatFieldDecoration, kubusFlatFieldTextStyle;
import '../common/kubus_family_brand.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

class CommunityGroupPickerContent extends StatefulWidget {
  const CommunityGroupPickerContent({
    super.key,
    required this.groups,
    required this.onSelect,
    required this.subtitleBuilder,
    this.footer,
  });

  final List<CommunityGroupSummary> groups;
  final ValueChanged<CommunityGroupSummary> onSelect;
  final String Function(CommunityGroupSummary group) subtitleBuilder;
  final Widget? footer;

  @override
  State<CommunityGroupPickerContent> createState() =>
      _CommunityGroupPickerContentState();
}

class _CommunityGroupPickerContentState
    extends State<CommunityGroupPickerContent> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final query = _query.trim().toLowerCase();
    final groups = widget.groups.where((group) {
      if (query.isEmpty) return true;
      return group.name.toLowerCase().contains(query) ||
          widget.subtitleBuilder(group).toLowerCase().contains(query);
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KubusFlatFieldNode(
          controller: _searchController,
          name: l10n.communityGroupsSearchHint,
          child: TextField(
            key: const ValueKey<String>('community-group-picker-search'),
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            style: kubusFlatFieldTextStyle(context),
            cursorColor: KubusColorRoles.of(context).focus,
            decoration: kubusFlatFieldDecoration(
              context,
              hintText: l10n.communityGroupsSearchHint,
              prefixIcon: const Center(
                widthFactor: 1,
                heightFactor: 1,
                child: KubusIcon(KubusGlyph.search, size: 20),
              ),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s13),
        Expanded(
          child: groups.isEmpty
              ? Align(
                  alignment: AlignmentDirectional.topStart,
                  child: KubusFamilyBrandText(
                    l10n.communityGroupsEmptySearchDescription(_query.trim()),
                    style: type.body,
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: groups.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: KubusSpace.s8),
                  itemBuilder: (context, index) {
                    final group = groups[index];
                    final subtitle = widget.subtitleBuilder(group).trim();
                    return KubusPressable(
                      label: [
                        group.name,
                        if (subtitle.isNotEmpty) subtitle,
                      ].join(', '),
                      onPressed: () => widget.onSelect(group),
                      focusGap: 0,
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(minHeight: KubusSpace.s55),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: KubusSpace.s8,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    KubusFamilyBrandText(
                                      group.name,
                                      style: type.rowTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    if (subtitle.isNotEmpty) ...[
                                      const SizedBox(height: KubusSpace.s8),
                                      KubusFamilyBrandText(
                                        subtitle,
                                        style: type.small,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: KubusSpace.s13),
                              const KubusIcon(
                                KubusGlyph.chevron,
                                size: 16,
                                quarterTurns: 3,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (widget.footer != null) ...[
          const SizedBox(height: KubusSpace.s13),
          widget.footer!,
        ],
      ],
    );
  }
}
