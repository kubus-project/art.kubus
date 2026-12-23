import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/user.dart';
import '../../models/user_profile.dart';
import '../../services/user_service.dart';
import '../../utils/keyboard_inset_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/kubus_square_button.dart';
import '../navigation/kubus_page.dart';
import '../navigation/kubus_place.dart';
import 'family_page_measure.dart';
import 'profile_edit_form_body.dart';

/// The frame of "Edit": the rising word with Back, the form in the reading
/// column, and two Saves wired to one handler (the top one and the one after
/// the last field).
///
/// Phone and tablet set the top Save under the word's high end, and at large
/// text as the first full-width item of the body, where no word has to break;
/// desktop sets it at the right end of the form's first heading.
class ProfileEditPage extends StatelessWidget {
  const ProfileEditPage({
    super.key,
    required this.form,
    required this.onBack,
    required this.onSave,
    required this.isSaving,
    required this.controller,
    this.isUploading = false,
    this.onCancel,
    this.unavailable,
  });

  final Widget form;
  final VoidCallback onBack;
  final VoidCallback onSave;
  final bool isSaving;
  final ScrollController controller;

  /// A picture is on its way: both Saves wait for it and say so.
  final bool isUploading;

  /// Desktop keeps Cancel beside the last Save.
  final VoidCallback? onCancel;

  /// Replaces the form and both Saves (the read-only fallback mode).
  final Widget? unavailable;

  static const double _formWidth = 554;
  static const Size _saveSize = Size(118, 48);

  /// The refresh other screens listen for after a save. The profile carries no
  /// count of posts, so the one already known for this account is kept.
  static User updatedUser(UserProfile profile) => User(
        id: profile.walletAddress,
        name: profile.displayName,
        username: profile.username,
        bio: profile.bio,
        profileImageUrl: profile.avatar,
        coverImageUrl: MediaUrlResolver.resolve(profile.coverImage),
        followersCount: profile.stats?.followersCount ?? 0,
        followingCount: profile.stats?.followingCount ?? 0,
        postsCount:
            UserService.getCachedUser(profile.walletAddress)?.postsCount ?? 0,
        isFollowing: false,
        isVerified: false,
        joinedDate: profile.createdAt.toIso8601String(),
        achievementProgress: [],
      );

  /// Brings the first field the form rejected into view.
  static void showFirstError(BuildContext? form) {
    if (form == null) return;
    Element? first;
    void visit(Element element) {
      if (first != null) return;
      if (element is StatefulElement) {
        final state = element.state;
        if (state is FormFieldState && state.hasError) {
          first = element;
          return;
        }
      }
      element.visitChildren(visit);
    }

    form.visitChildElements(visit);
    final target = first;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.3,
      duration: MediaQuery.of(target).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Where the platform does not resize the page for its keyboard (web), the
    // form keeps that room itself.
    final keyboard = math.max(
      0.0,
      KeyboardInsetResolver.effectiveBottomInset(context) -
          MediaQuery.viewInsetsOf(context).bottom,
    );
    return FamilyPageMeasure(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final desktop = KubusGrid.forWidth(constraints.maxWidth).isDesktop;
          final available = unavailable == null;
          final uploading = l10n.communityComposerMediaStatusUploading;
          final topInBody = !desktop &&
              MediaQuery.textScalerOf(context).scale(17) >= 17 * 1.3;
          Widget save() => KubusSquareButton(
                key: const Key('profile_edit_save_top'),
                label: isUploading ? uploading : l10n.commonSave,
                isLoading: isSaving,
                onPressed: isUploading ? null : onSave,
              );
          Widget top() => Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: _saveSize.width),
                  child: save(),
                ),
              );
          final body = unavailable ??
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The same slots at every width, so a resize rebuilds
                  // nothing below them.
                  if (topInBody)
                    Padding(
                      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                      child: save(),
                    )
                  else
                    const SizedBox.shrink(),
                  // Desktop: the top Save ends on the form's right edge, on
                  // the first heading's line.
                  ProfileEditTopAction(
                      action: desktop ? top() : null, child: form),
                  const SizedBox(height: KubusSpace.s34),
                  KubusSquareButton(
                    key: const Key('profile_edit_save'),
                    label:
                        isUploading ? uploading : l10n.profileEditSaveChanges,
                    isLoading: isSaving,
                    onPressed: isUploading ? null : onSave,
                  ),
                  if (onCancel != null) ...[
                    const SizedBox(height: KubusSpace.s8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('profile_edit_cancel'),
                        onPressed: isSaving ? null : onCancel,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: EdgeInsets.zero,
                          shape: const RoundedRectangleBorder(),
                        ),
                        child: Text(
                          l10n.commonCancel,
                          style: KubusFamilyType.of(context).link,
                        ),
                      ),
                    ),
                  ],
                ],
              );
          final page = KubusPage(
            title: l10n.commonEdit,
            place: KubusPlace.profile,
            onBack: onBack,
            controller: controller,
            underHighEnd: available && !desktop && !topInBody ? top() : null,
            slivers: [
              SliverToBoxAdapter(
                child: LayoutBuilder(
                  builder: (context, column) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: math.min(_formWidth, column.maxWidth),
                        child: ContentRise(child: body),
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(child: SizedBox(height: keyboard)),
            ],
          );
          // A drag on the page puts the phone's keyboard away.
          return NotificationListener<ScrollUpdateNotification>(
            onNotification: (scroll) {
              if (!desktop && scroll.depth == 0 && scroll.dragDetails != null) {
                FocusManager.instance.primaryFocus?.unfocus();
              }
              return false;
            },
            child: page,
          );
        },
      ),
    );
  }
}
