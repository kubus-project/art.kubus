import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../config/config.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_edit_form_utils.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_inputs_while_busy.dart';
import '../forms/kubus_form.dart';
import '../inline_loading.dart';
import '../../utils/kubus_color_roles.dart';
import '../common/kubus_stock_icon.dart';

/// Privacy switches edited on the profile form.
enum ProfilePrivacyField {
  privateProfile,
  showActivityStatus,
  shareLastVisitedLocation,
  showCollection,
  allowMessages,
}

/// Draft values of the privacy switches.
@immutable
class ProfilePrivacyDraft {
  const ProfilePrivacyDraft({
    required this.privateProfile,
    required this.showActivityStatus,
    required this.shareLastVisitedLocation,
    required this.showCollection,
    required this.allowMessages,
  });

  final bool privateProfile;
  final bool showActivityStatus;
  final bool shareLastVisitedLocation;
  final bool showCollection;
  final bool allowMessages;
}

/// Controllers for the text fields the profile backend actually stores.
class ProfileEditControllers {
  const ProfileEditControllers({
    required this.username,
    required this.displayName,
    required this.bio,
    required this.twitter,
    required this.instagram,
    required this.website,
    required this.specialty,
    required this.yearsActive,
  });

  final TextEditingController username;
  final TextEditingController displayName;
  final TextEditingController bio;
  final TextEditingController twitter;
  final TextEditingController instagram;
  final TextEditingController website;
  final TextEditingController specialty;
  final TextEditingController yearsActive;
}

/// Shared PRODUCT v5 profile edit form, used by the mobile and desktop
/// screens so both edit the same fields in the same order.
///
/// Only fields the profile model persists are shown: identity (username,
/// display name, bio, cover, avatar), links (X, Instagram, website), artist
/// practice (specialties and years active, artists only), privacy switches
/// and a read-only role line. Institutions get an explanatory note instead
/// of repurposed artist fields: there is no institution schema to edit here.
/// Hands the form the control that shares its first heading's line.
class ProfileEditTopAction extends InheritedWidget {
  const ProfileEditTopAction(
      {super.key, required this.action, required super.child});

  final Widget? action;

  static Widget? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ProfileEditTopAction>()
      ?.action;

  @override
  bool updateShouldNotify(ProfileEditTopAction oldWidget) =>
      action != oldWidget.action;
}

class ProfileEditFormBody extends StatelessWidget {
  const ProfileEditFormBody({
    super.key,
    required this.controllers,
    required this.isArtist,
    required this.isInstitution,
    this.isSaving = false,
    required this.privacy,
    required this.onPrivacyChanged,
    required this.coverPreview,
    required this.hasCover,
    required this.onPickCover,
    required this.isUploadingCover,
    this.showCoverFieldWhenEmpty = false,
    required this.avatarBuilder,
    required this.hasAvatar,
    required this.onPickAvatar,
    required this.isUploadingAvatar,
    this.switchKeyPrefix = 'profile_edit_privacy_',
    this.formNotice,
  });

  final ProfileEditControllers controllers;
  final bool isArtist;
  final bool isInstitution;
  final bool isSaving;
  final ProfilePrivacyDraft privacy;
  final void Function(ProfilePrivacyField field, bool value) onPrivacyChanged;

  final Widget coverPreview;
  final bool hasCover;
  final VoidCallback onPickCover;
  final bool isUploadingCover;
  final bool showCoverFieldWhenEmpty;

  /// The avatar at the given diameter (the draft's picture, or the drawing
  /// the profile shows without one).
  final Widget Function(double diameter) avatarBuilder;
  final bool hasAvatar;
  final VoidCallback onPickAvatar;
  final bool isUploadingAvatar;

  /// Prefix for the privacy switch keys (tests and parity checks rely on
  /// `profile_edit_privacy_*` on mobile and `desktop_profile_edit_privacy_*`
  /// on desktop).
  final String switchKeyPrefix;

  /// Form-level message (validation summary or save failure), shown above
  /// the first section and announced.
  final String? formNotice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final c = controllers;

    Key fieldKey(String name) => Key('profile_edit_field_$name');
    final identity = <Widget>[
      _MediaRow(
        label: l10n.commonCoverImage,
        help: l10n.profileEditCoverImageRecommendedSize('1920x1080px'),
        hasValue: hasCover,
        preview: coverPreview,
        showPreview: showCoverFieldWhenEmpty,
        buttonKey: const Key('profile_edit_upload_cover'),
        onPick: onPickCover,
        isBusy: isUploadingCover,
      ),
      _MediaRow(
        label: l10n.profileEditProfilePictureTitle,
        help: l10n.profileEditCoverImageRecommendedSize('512x512px'),
        hasValue: hasAvatar,
        preview: _avatarFrame(context, 89),
        // Without a picture of their own the person still sees the drawing
        // the profile shows.
        leading: _avatarFrame(context, 55),
        buttonKey: const Key('profile_edit_upload_avatar'),
        onPick: onPickAvatar,
        isBusy: isUploadingAvatar,
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('username'),
        label: l10n.profileEditUsernameLabel,
        controller: c.username,
        hintText: l10n.profileEditUsernameHint,
        required: true,
        autofillHints: const [AutofillHints.username],
        prefixIcon: const KubusStockIcon(Icons.alternate_email, size: 20),
        validator: (value) =>
            ProfileEditFormUtils.validateUsername(l10n, value),
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('display_name'),
        label: l10n.profileEditDisplayNameLabel,
        controller: c.displayName,
        hintText: l10n.profileEditDisplayNameHint,
        required: true,
        autofillHints: const [AutofillHints.name],
        validator: (value) =>
            ProfileEditFormUtils.validateDisplayName(l10n, value),
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('bio'),
        label: l10n.profileEditBioLabel,
        controller: c.bio,
        kind: KubusFieldKind.multiline,
        hintText: l10n.profileEditBioHint,
        minLines: 4,
        maxLength: ProfileEditFormUtils.bioMaxLength,
      ),
    ];

    final links = <Widget>[
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('twitter'),
        label: l10n.profileEditSocialTwitterLabel,
        controller: c.twitter,
        hintText: l10n.profileEditSocialHandleHint,
        prefixIcon: const KubusStockIcon(Icons.alternate_email, size: 20),
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('instagram'),
        label: l10n.profileEditSocialInstagramLabel,
        controller: c.instagram,
        hintText: l10n.profileEditSocialHandleHint,
        prefixIcon: const KubusStockIcon(Icons.alternate_email, size: 20),
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('website'),
        label: l10n.profileEditSocialWebsiteLabel,
        controller: c.website,
        kind: KubusFieldKind.url,
        hintText: l10n.profileEditSocialWebsiteHint,
        prefixIcon: const KubusStockIcon(Icons.language, size: 20),
        validator: (value) => ProfileEditFormUtils.validateWebsite(l10n, value),
      ),
    ];

    final practice = <Widget>[
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('specialty'),
        label: l10n.profileEditArtistSpecialtiesLabel,
        controller: c.specialty,
        hintText: l10n.profileEditArtistSpecialtiesHint,
        helperText: l10n.profileEditArtistSpecialtiesHelper,
      ),
      KubusFormTextField(
        flat: true,
        fieldKey: fieldKey('years_active'),
        label: l10n.profileEditArtistYearsActiveLabel,
        controller: c.yearsActive,
        kind: KubusFieldKind.number,
        hintText: l10n.profileEditArtistYearsActiveHint,
        validator: (value) =>
            ProfileEditFormUtils.validateYearsActive(l10n, value),
      ),
    ];

    Key switchKey(String name) => Key('$switchKeyPrefix$name');
    final privacyRows = <Widget>[
      KubusFormSwitchRow(
        flat: true,
        switchKey: switchKey('private_profile'),
        title: l10n.settingsPrivateProfileTitle,
        description: l10n.settingsPrivateProfileSubtitle,
        value: privacy.privateProfile,
        onChanged: (v) =>
            onPrivacyChanged(ProfilePrivacyField.privateProfile, v),
      ),
      KubusFormSwitchRow(
        flat: true,
        switchKey: switchKey('show_activity_status'),
        title: l10n.settingsShowActivityStatusTitle,
        description: l10n.settingsShowActivityStatusSubtitle,
        value: privacy.showActivityStatus,
        onChanged: (v) =>
            onPrivacyChanged(ProfilePrivacyField.showActivityStatus, v),
      ),
      KubusFormSwitchRow(
        flat: true,
        switchKey: switchKey('share_last_visited_location'),
        title: l10n.settingsShareLastVisitedLocationTitle,
        description: l10n.settingsShareLastVisitedLocationSubtitle,
        value: privacy.shareLastVisitedLocation,
        onChanged: privacy.showActivityStatus
            ? (v) => onPrivacyChanged(
                ProfilePrivacyField.shareLastVisitedLocation, v)
            : null,
      ),
      // Digital editions are web3: store builds have none.
      if (AppConfig.enableWeb3)
        KubusFormSwitchRow(
          flat: true,
          switchKey: switchKey('show_collection'),
          title: l10n.settingsShowCollectionTitle,
          description: l10n.settingsShowCollectionSubtitle,
          value: privacy.showCollection,
          onChanged: (v) =>
              onPrivacyChanged(ProfilePrivacyField.showCollection, v),
        ),
      KubusFormSwitchRow(
        flat: true,
        switchKey: switchKey('allow_messages'),
        title: l10n.settingsAllowMessagesTitle,
        description: l10n.settingsAllowMessagesSubtitle,
        value: privacy.allowMessages,
        onChanged: (v) =>
            onPrivacyChanged(ProfilePrivacyField.allowMessages, v),
      ),
    ];

    final sections = <Widget>[
      if (formNotice != null) _FormNotice(message: formNotice!),
      _section(
        context,
        title: l10n.profileEditBasicInformationTitle,
        description: l10n.profileEditPublicProfileDetailsSubtitle,
        trailing: ProfileEditTopAction.of(context),
        children: identity,
      ),
      _section(
        context,
        title: l10n.profileEditSocialLinksTitle,
        description: l10n.profileEditSocialLinksSubtitle,
        children: links,
      ),
      if (isArtist)
        _section(
          context,
          title: l10n.profileEditArtistInformationTitle,
          description: l10n.profileEditArtistDetailsSubtitle,
          children: practice,
        ),
      if (isInstitution)
        _section(
          context,
          title: l10n.profileEditInstitutionInformationTitle,
          children: [_InfoLine(text: l10n.profileEditInstitutionAboutBody)],
        ),
      _section(
        context,
        title: l10n.profileEditPrivacyVisibilityTitle,
        description: l10n.profileEditPrivacyVisibilitySubtitle,
        spacing: 0,
        children: privacyRows,
      ),
      if (isArtist || isInstitution)
        _section(
          context,
          title: l10n.profileEditVerifiedStatusTitle,
          children: [
            _RoleLine(
              title: isInstitution
                  ? l10n.profileEditVerifiedInstitutionTitle
                  : l10n.profileEditVerifiedArtistTitle,
              subtitle: isInstitution
                  ? (AppConfig.enableWeb3
                      ? l10n.profileEditVerifiedInstitutionSubtitle
                      : l10n.profileEditVerifiedInstitutionReview)
                  : (AppConfig.enableWeb3
                      ? l10n.profileEditVerifiedArtistSubtitle
                      : l10n.profileEditVerifiedArtistReview),
            ),
          ],
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0)
            SizedBox(
              height: formNotice != null && i == 1
                  ? KubusSpace.s21
                  : KubusSpace.s55,
            ),
          sections[i],
        ],
      ],
    );
  }

  Widget _avatarFrame(BuildContext context, double diameter) {
    final colors = KubusFamilyColors.of(context);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: diameter,
        child: Stack(
          fit: StackFit.expand,
          children: [
            avatarBuilder(diameter),
            if (isUploadingAvatar)
              ColoredBox(
                color: colors.ground.withValues(alpha: 0.6),
                child: const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: InlineLoading(tileSize: 4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    String? description,
    required List<Widget> children,
    double spacing = KubusSpace.s21,
    Widget? trailing,
  }) {
    final type = KubusFamilyType.of(context);
    final heading = Semantics(
      header: true,
      headingLevel: 2,
      child: Text(
        title,
        style: type.subheading.copyWith(fontSize: 21, height: 26 / 21),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing == null)
          heading
        else
          Row(children: [
            Expanded(child: heading),
            const SizedBox(width: KubusSpace.s13),
            trailing,
          ]),
        if (description != null) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(description, style: type.body),
        ],
        const SizedBox(height: KubusSpace.s21),
        KubusInputsWhileBusy(
          busy: isSaving,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// A picture slot: its preview when it has one, then the name, the advised size
/// and a square action.
class _MediaRow extends StatelessWidget {
  const _MediaRow({
    required this.label,
    required this.help,
    required this.hasValue,
    required this.preview,
    required this.buttonKey,
    required this.onPick,
    required this.isBusy,
    this.showPreview = false,
    this.leading,
  });

  final String label;
  final String help;
  final bool hasValue;
  final Widget preview;
  final Widget? leading;
  final Key buttonKey;
  final VoidCallback onPick;
  final bool isBusy;
  final bool showPreview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    // Large text puts the action under the words.
    final stacked = MediaQuery.textScalerOf(context).scale(10) >= 15;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: type.rowTitle),
        const SizedBox(height: KubusSpace.s8),
        Text(help, style: type.small),
      ],
    );
    final action = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 89),
      child: KubusSquareButton(
        key: buttonKey,
        label: hasValue ? l10n.commonChange : l10n.commonUpload,
        outlined: true,
        isLoading: isBusy,
        onPressed: onPick,
      ),
    );
    final head = leading != null && !hasValue
        ? Row(
            children: [
              leading!,
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: words),
            ],
          )
        : words;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasValue || showPreview) ...[
            preview,
            const SizedBox(height: KubusSpace.s13),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      head,
                      const SizedBox(height: KubusSpace.s8),
                      action,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: head),
                      const SizedBox(width: KubusSpace.s13),
                      action,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FormNotice extends StatelessWidget {
  const _FormNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s8),
            child: ExcludeSemantics(
              child: ColoredBox(
                color: KubusColorRoles.of(context).destructive,
                child: const SizedBox.square(dimension: KubusSpace.s13),
              ),
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Text(message, style: KubusFamilyType.of(context).body),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: KubusFamilyType.of(context).body);
}

class _RoleLine extends StatelessWidget {
  const _RoleLine({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: type.rowTitle),
          const SizedBox(height: KubusSpace.s8),
          Text(subtitle, style: type.small),
        ],
      ),
    );
  }
}

/// Flat cover preview in its real landscape ratio. Choosing is the row's
/// explicit action.
class ProfileEditCoverPreview extends StatefulWidget {
  const ProfileEditCoverPreview({
    super.key,
    required this.image,
    required this.isBusy,
    this.emptyField,
  });

  final ImageProvider? image;
  final bool isBusy;
  final Widget? emptyField;

  @override
  State<ProfileEditCoverPreview> createState() =>
      _ProfileEditCoverPreviewState();
}

class _ProfileEditCoverPreviewState extends State<ProfileEditCoverPreview> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  double _aspectRatio = 16 / 9;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watchImage();
  }

  @override
  void didUpdateWidget(covariant ProfileEditCoverPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _watchImage();
  }

  void _watchImage() {
    final provider = widget.image;
    if (provider == null) {
      if (_listener != null) _stream?.removeListener(_listener!);
      _stream = null;
      _listener = null;
      _aspectRatio = 16 / 9;
      return;
    }
    final stream = provider.resolve(createLocalImageConfiguration(context));
    if (_stream?.key == stream.key && _listener != null) return;
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = stream;
    _listener = ImageStreamListener((image, synchronousCall) {
      if (!mounted || !identical(_stream, stream) || image.image.height == 0) {
        return;
      }
      final next = (image.image.width / image.image.height)
          .clamp(4 / 3, 16 / 9)
          .toDouble();
      if ((next - _aspectRatio).abs() > 0.001) {
        setState(() => _aspectRatio = next);
      }
    }, onError: (_, __) {});
    stream.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: _aspectRatio,
        child: ClipRect(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.ground,
              border: widget.image == null && widget.emptyField == null
                  ? KubusBorders.outline(colors.ink)
                  : null,
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.image != null)
                  Image(
                    image: widget.image!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                      color: colors.ground,
                    ),
                  )
                else if (widget.emptyField != null)
                  widget.emptyField!,
                if (widget.isBusy)
                  ColoredBox(
                    color: colors.ground.withValues(alpha: 0.6),
                    child: const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: InlineLoading(
                          expand: true,
                          shape: BoxShape.circle,
                          tileSize: 4,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
