import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import 'profile_posts_preview_section.dart';
import 'profile_opening.dart';
import 'profile_opening_geometry.dart';

/// The shared two-column continuation below the owner or visitor opening.
/// The opening owns the cover and person; this board only places public work,
/// posts, lists and the owner's lower tools on the measured page columns.
class ProfileDesktopBoard extends StatelessWidget {
  const ProfileDesktopBoard({
    super.key,
    required this.overhang,
    required this.hasWorks,
    this.works,
    this.posts,
    this.lists,
    this.badges,
    this.account,
  });

  final double overhang;
  final bool hasWorks;
  final Widget? works;
  final Widget? posts;
  final Widget? lists;
  final Widget? badges;
  final Widget? account;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final available = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          final pageWidth =
              math.min(available, ProfileOpeningGeometry.maxPageWidth);
          final geometry = ProfileOpeningGeometry.desktop(width: pageWidth);
          final l10n = AppLocalizations.of(context)!;
          final wordRoom = geometry.contentLeft - geometry.plateLeft - 21;
          final postWidth = geometry.coverWidth - geometry.contentLeft;
          final columnGap = geometry.personLeft - geometry.coverWidth;
          final sideWidth = pageWidth - 40 - geometry.personLeft;

          Widget wordColumn(String value, {double top = 0}) => SizedBox(
                width: geometry.contentLeft,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: geometry.plateLeft,
                    top: top,
                  ),
                  child: ProfileSlantedWord(
                    value,
                    room: wordRoom,
                    headingLevel: 2,
                  ),
                ),
              );

          Widget shiftedPosts(Widget child, double width) =>
              ProfilePostsReach(width: width, child: child);

          final sections = <Widget>[];
          if (hasWorks) {
            sections.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  wordColumn(
                    l10n.exhibitionCreatorWorksStep,
                    top: math.max(0, overhang + 34 - 55),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 40),
                      child: works ?? const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            );
            if (posts != null || lists != null) {
              sections.add(const SizedBox(height: KubusSpace.s89));
              sections.add(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    posts == null
                        ? SizedBox(width: geometry.personLeft)
                        : wordColumn(l10n.userProfilePostsTitle),
                    if (posts != null) ...[
                      shiftedPosts(posts!, postWidth),
                      SizedBox(width: columnGap),
                    ],
                    if (lists != null)
                      SizedBox(width: sideWidth, child: lists!),
                  ],
                ),
              );
            }
          } else {
            if (posts != null) {
              sections.add(
                Padding(
                  padding: EdgeInsets.only(
                    top: math.max(34, overhang + 34 - 55),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      wordColumn(l10n.userProfilePostsTitle),
                      Expanded(child: posts!),
                    ],
                  ),
                ),
              );
            }
            if (lists != null) {
              if (posts != null) {
                sections.add(const SizedBox(height: KubusSpace.s55));
              }
              sections.add(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: geometry.personLeft),
                    SizedBox(width: sideWidth, child: lists!),
                  ],
                ),
              );
            }
          }

          if (badges != null || account != null) {
            sections.add(const SizedBox(height: KubusSpace.s89));
            sections.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: geometry.contentLeft),
                  SizedBox(
                    width: postWidth,
                    child: badges ?? const SizedBox.shrink(),
                  ),
                  SizedBox(width: columnGap),
                  SizedBox(
                    width: sideWidth,
                    child: account ?? const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          }
          return SizedBox(
            width: pageWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: sections,
            ),
          );
        },
      );
}
