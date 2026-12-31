import 'dart:math' as math;

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/username_policy.dart';
import 'package:art_kubus/utils/username_policy_messages.dart';
import 'package:art_kubus/widgets/forms/kubus_form.dart';
import 'package:flutter/material.dart';

import '../../utils/kubus_family_tokens.dart';
import 'introduction_frame.dart';
import 'introduction_field.dart';
import '../../widgets/common/kubus_whole_words.dart';

enum IntroductionProfileKind { person, artist, institution }

@immutable
class IntroductionProfileDraft {
  const IntroductionProfileDraft({
    required this.name,
    required this.username,
    required this.about,
    required this.practice,
    required this.yearsActive,
    required this.website,
  });

  final String name;
  final String username;
  final String about;
  final String practice;
  final String yearsActive;
  final String website;
}

/// Profile editor whose fields are local presentation state until Save returns
/// to the flow owner.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.title,
    required this.kind,
    required this.photo,
    required this.photoLabel,
    required this.addPhotoLabel,
    required this.nameLabel,
    required this.usernameLabel,
    required this.aboutLabel,
    required this.aboutHint,
    required this.practiceLabel,
    required this.yearsLabel,
    required this.websiteLabel,
    required this.saveLabel,
    required this.laterLabel,
    required this.actionFailureFallback,
    required this.initialName,
    required this.initialUsername,
    required this.initialAbout,
    required this.initialPractice,
    required this.initialYears,
    required this.initialWebsite,
    required this.onChoosePhoto,
    required this.onSave,
    required this.onLater,
    this.draft,
    this.onChanged,
    this.stepIndex,
    this.stepCount,
    this.stepAnnouncement,
    this.onBack,
  });

  final String title;
  final IntroductionProfileKind kind;
  final Widget photo;
  final String photoLabel;
  final String addPhotoLabel;
  final String nameLabel;
  final String usernameLabel;
  final String aboutLabel;
  final String aboutHint;
  final String practiceLabel;
  final String yearsLabel;
  final String websiteLabel;
  final String saveLabel;
  final String laterLabel;
  final String actionFailureFallback;
  final String initialName;
  final String initialUsername;
  final String initialAbout;
  final String initialPractice;
  final String initialYears;
  final String initialWebsite;
  final IntroductionAsyncCallback onChoosePhoto;
  final Future<String?> Function(IntroductionProfileDraft draft) onSave;
  final IntroductionAsyncCallback onLater;

  /// What was typed before this page was left. It stands instead of the
  /// initial words and is never replaced by them.
  final IntroductionProfileDraft? draft;
  final ValueChanged<IntroductionProfileDraft>? onChanged;
  final int? stepIndex;
  final int? stepCount;
  final String? stepAnnouncement;
  final VoidCallback? onBack;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _username;
  late final TextEditingController _about;
  late final TextEditingController _practice;
  late final TextEditingController _years;
  late final TextEditingController _website;

  @override
  void initState() {
    super.initState();
    _name =
        TextEditingController(text: widget.draft?.name ?? widget.initialName);
    _username = TextEditingController(
        text: widget.draft?.username ?? widget.initialUsername);
    _about =
        TextEditingController(text: widget.draft?.about ?? widget.initialAbout);
    _practice = TextEditingController(
        text: widget.draft?.practice ?? widget.initialPractice);
    _years = TextEditingController(
        text: widget.draft?.yearsActive ?? widget.initialYears);
    _website = TextEditingController(
        text: widget.draft?.website ?? widget.initialWebsite);
    _name.addListener(_notifyChanged);
    _username.addListener(_notifyChanged);
    _about.addListener(_notifyChanged);
    _practice.addListener(_notifyChanged);
    _years.addListener(_notifyChanged);
    _website.addListener(_notifyChanged);
  }

  @override
  void didUpdateWidget(ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(_name, oldWidget.initialName, widget.initialName);
    _sync(_username, oldWidget.initialUsername, widget.initialUsername);
    _sync(_about, oldWidget.initialAbout, widget.initialAbout);
    _sync(_practice, oldWidget.initialPractice, widget.initialPractice);
    _sync(_years, oldWidget.initialYears, widget.initialYears);
    _sync(_website, oldWidget.initialWebsite, widget.initialWebsite);
  }

  void _sync(TextEditingController controller, String oldValue, String value) {
    if (oldValue == value || controller.text == value) return;
    // Typed words stay when the account's own ones arrive late.
    if (widget.draft != null && controller.text != oldValue) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _about.dispose();
    _practice.dispose();
    _years.dispose();
    _website.dispose();
    super.dispose();
  }

  String? _validateUsername(String? raw) {
    if ((raw ?? '').trim().isEmpty) return null;
    final l10n = AppLocalizations.of(context)!;
    return usernameRejectionMessage(l10n, UsernamePolicy.rejectionFor(raw));
  }

  Future<String?> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return null;
    return widget.onSave(_draft());
  }

  IntroductionProfileDraft _draft() => IntroductionProfileDraft(
        name: _name.text,
        username: _username.text,
        about: _about.text,
        practice: _practice.text,
        yearsActive: _years.text,
        website: _website.text,
      );

  void _notifyChanged() {
    widget.onChanged?.call(_draft());
  }

  @override
  Widget build(BuildContext context) => IntroductionFrame(
        title: widget.title,
        stepIndex: widget.stepIndex,
        stepCount: widget.stepCount,
        stepAnnouncement: widget.stepAnnouncement,
        onBack: widget.onBack,
        desktopFrom: 900,
        desktopContentTop: 120,
        desktopContentMaxWidth: 610,
        desktopContentX: 500,
        titleAside: _portrait(),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              IntroductionField(
                label: widget.nameLabel,
                controller: _name,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: KubusSpace.s13),
              IntroductionField(
                key: const Key('introduction-profile-username-field'),
                label: widget.usernameLabel,
                controller: _username,
                validator: _validateUsername,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: KubusSpace.s13),
              IntroductionField(
                label: widget.aboutLabel,
                controller: _about,
                hintText: widget.aboutHint,
                kind: KubusFieldKind.multiline,
                minLines: 2,
                maxLines: 4,
              ),
              if (widget.kind == IntroductionProfileKind.artist) ...<Widget>[
                const SizedBox(height: KubusSpace.s13),
                IntroductionField(
                  label: widget.practiceLabel,
                  controller: _practice,
                  hintText: null,
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: KubusSpace.s13),
                IntroductionField(
                  label: widget.yearsLabel,
                  controller: _years,
                  kind: KubusFieldKind.number,
                  textInputAction: TextInputAction.next,
                ),
              ],
              if (widget.kind ==
                  IntroductionProfileKind.institution) ...<Widget>[
                const SizedBox(height: KubusSpace.s13),
                IntroductionField(
                  label: widget.websiteLabel,
                  controller: _website,
                  kind: KubusFieldKind.url,
                  textInputAction: TextInputAction.done,
                ),
              ],
              const SizedBox(height: KubusSpace.s21),
              IntroductionAsyncButton(
                key: const Key('introduction-profile-save'),
                label: widget.saveLabel,
                failureFallback: widget.actionFailureFallback,
                onPressed: _save,
              ),
              const SizedBox(height: KubusSpace.s8),
              IntroductionAsyncTextAction(
                label: widget.laterLabel,
                failureFallback: widget.actionFailureFallback,
                onPressed: widget.onLater,
              ),
            ],
          ),
        ),
      );

  Widget _portrait() => SizedBox(
        // Large letters widen it, so that no word breaks in two.
        width: math.max(
            116,
            kubusWidestWord(context, widget.addPhotoLabel,
                    KubusFamilyType.of(context).link) +
                1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Semantics(
              image: true,
              label: widget.photoLabel,
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 97,
                  child: ClipRect(child: widget.photo),
                ),
              ),
            ),
            const SizedBox(height: KubusSpace.s8),
            IntroductionAsyncTextAction(
              label: widget.addPhotoLabel,
              failureFallback: widget.actionFailureFallback,
              onPressed: widget.onChoosePhoto,
            ),
          ],
        ),
      );
}
