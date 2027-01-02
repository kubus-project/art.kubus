import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:art_kubus/l10n/app_localizations.dart';
import '../../models/exhibition.dart' show ExhibitionPoap;
import '../../services/public_entity_load_outcome.dart';
import '../common/kubus_check_square.dart';
import '../../utils/kubus_family_tokens.dart';
import '../detail/poap_detail_card.dart';
import 'creator_kit.dart';
import 'flat/creator_fields.dart';

/// Mutable POAP badge configuration shared by the event and exhibition
/// creators. Persisted through PUT /api/{events|exhibitions}/:id/poap after
/// the main entity save succeeds.
class CreatorPoapConfig {
  bool enabled = false;
  final titleController = TextEditingController();
  final descriptionController = TextEditingController();
  int rewardKub8 = 0;
  String rarity = 'common';
  String proofType = 'marker_attendance';
  Uint8List? iconBytes;
  String? iconFileName;
  String? iconUrl;

  /// The badge that is stored is being read, or could not be.
  bool readPending = false;
  bool readFailed = false;
  bool previouslyConfigured = false;

  /// Something was written into the form since it was last read or saved.
  bool touched = false;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
  }

  bool get hasTitle => titleController.text.trim().isNotEmpty;

  /// Reads the stored badge into the form; what was written meanwhile stays.
  Future<void> readStored(
    Future<ExhibitionPoap?> Function() fetch, {
    required void Function(VoidCallback apply) update,
  }) async {
    update(() {
      readPending = true;
      readFailed = false;
    });
    try {
      final badge = await fetch();
      update(() {
        readPending = false;
        if (badge == null ||
            (badge.id.isEmpty && badge.title.trim().isEmpty) ||
            touched) {
          return;
        }
        previouslyConfigured = true;
        applyPreview(
          title: badge.title,
          description: badge.description,
          rarity: badge.rarity,
          iconUrl: badge.iconUrl,
          rewardKub8: badge.rewardKub8,
        );
      });
    } catch (error) {
      final notFound = isEntityNotFoundError(error);
      if (!notFound) debugPrint('CreatorPoapConfig: POAP load failed: $error');
      update(() {
        readPending = false;
        readFailed = !notFound;
      });
    }
  }

  void applyPreview({
    required String title,
    String? description,
    required String rarity,
    String? iconUrl,
    required int rewardKub8,
  }) {
    enabled = true;
    this.rarity =
        rarity.trim().isNotEmpty ? rarity.trim().toLowerCase() : 'common';
    proofType = 'marker_attendance';
    this.iconUrl = iconUrl;
    this.rewardKub8 = rewardKub8;
    if (!kPoapRarities.contains(this.rarity)) this.rarity = 'common';
    titleController.text = title;
    descriptionController.text = description ?? '';
  }

  Map<String, dynamic> toPayload({String? uploadedIconUrl}) {
    final icon = (uploadedIconUrl ?? iconUrl ?? '').trim();
    return <String, dynamic>{
      'enabled': enabled,
      if (enabled) 'title': titleController.text.trim(),
      'description': descriptionController.text.trim(),
      if (icon.isNotEmpty) 'iconUrl': icon,
      'rarity': rarity,
      'rewardKub8': rewardKub8,
      'proofType': proofType,
    };
  }
}

/// Badge title storage counts Unicode code points after trimming, as the API
/// does. Kept shared so both creator forms stop the same title before a write.
String? creatorPoapTitleValidationError(
  String? value,
  AppLocalizations l10n, {
  required bool isRequired,
}) {
  if (!isRequired) return null;
  final title = (value ?? '').trim();
  if (title.isEmpty) return l10n.creatorPoapTitleRequired;
  if (title.runes.length > 100) return l10n.creatorPoapTitleTooLong;
  return null;
}

const kPoapRarities = <String>[
  'common',
  'uncommon',
  'rare',
  'epic',
  'legendary',
];

String localizedPoapRarityLabel(AppLocalizations l10n, String rarity) {
  switch (rarity.trim().toLowerCase()) {
    case 'uncommon':
      return l10n.poapRarityUncommon;
    case 'rare':
      return l10n.poapRarityRare;
    case 'epic':
      return l10n.poapRarityEpic;
    case 'legendary':
      return l10n.poapRarityLegendary;
    case 'common':
    default:
      return l10n.poapRarityCommon;
  }
}

/// Creator section for configuring a POAP badge with a live preview.
/// Pure presentation — the owning screen holds the [CreatorPoapConfig] and
/// rebuilds via [onChanged].
class CreatorPoapSection extends StatelessWidget {
  final CreatorPoapConfig config;
  final VoidCallback onChanged;
  final VoidCallback onPickIcon;
  final bool enabled;
  final String? inlineTitle, inlineSubtitle;

  const CreatorPoapSection({
    super.key,
    required this.config,
    required this.onChanged,
    required this.onPickIcon,
    this.inlineTitle,
    this.inlineSubtitle,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    void toggle(bool value) {
      config.enabled = value;
      onChanged();
    }

    final fields = <Widget>[
      if (inlineTitle != null)
        KubusCheckRow(
            label: [
              inlineTitle!,
              if (inlineSubtitle != null) inlineSubtitle!,
            ].join(', '),
            title:
                Text(inlineTitle!, style: KubusFamilyType.of(context).rowTitle),
            subtitle: inlineSubtitle == null ? null : Text(inlineSubtitle!),
            value: config.enabled,
            onChanged: enabled ? toggle : null)
      else
        CreatorSwitchTile(
            title: l10n.creatorPoapEnableTitle,
            subtitle: l10n.creatorPoapEnableSubtitle,
            value: config.enabled,
            onChanged: enabled ? toggle : null),
      if (config.enabled) ...[
        const CreatorFieldSpacing(),
        CreatorTextBox(
          controller: config.titleController,
          label: l10n.creatorPoapTitleLabel,
          enabled: enabled,
          // The server keeps a badge's title in 100 characters.
          maxLength: 100,
          helper: l10n.creatorPoapTitleTooLong,
          onChanged: (_) => onChanged(),
          validator: (v) => creatorPoapTitleValidationError(
            v,
            l10n,
            isRequired: config.enabled,
          ),
        ),
        const CreatorFieldSpacing(),
        CreatorTextBox(
          controller: config.descriptionController,
          label: l10n.creatorPoapDescriptionLabel,
          enabled: enabled,
          maxLines: 4,
          maxLength: CreatorDescriptionTextField.maxDescriptionLength,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          onChanged: (_) => onChanged(),
        ),
        const CreatorFieldSpacing(),
        CreatorChoice<String>(
          label: l10n.creatorPoapRarityLabel,
          options: [
            for (final code in kPoapRarities)
              (code, localizedPoapRarityLabel(l10n, code)),
          ],
          selected: config.rarity,
          onSelected: enabled
              ? (value) {
                  config.rarity = value;
                  onChanged();
                }
              : null,
        ),
        const CreatorFieldSpacing(),
        CreatorLabel(l10n.creatorPoapIconLabel),
        const SizedBox(height: KubusSpace.s8),
        CreatorCoverImagePicker(
          imageBytes: config.iconBytes,
          imageUrl: config.iconUrl,
          uploadLabel: l10n.commonUpload,
          changeLabel: l10n.commonChangeCover,
          removeTooltip: l10n.commonRemove,
          onPick: onPickIcon,
          onRemove: () {
            config.iconBytes = null;
            config.iconFileName = null;
            config.iconUrl = null;
            onChanged();
          },
          enabled: enabled,
        ),
        const CreatorFieldSpacing(),
        CreatorLabel(l10n.creatorPoapPreviewLabel),
        const SizedBox(height: KubusSpace.s8),
        PoapDetailCard(
          title: config.titleController.text.trim().isNotEmpty
              ? config.titleController.text.trim()
              : l10n.creatorPoapSectionTitle,
          description: config.descriptionController.text.trim().isNotEmpty
              ? config.descriptionController.text.trim()
              : l10n.creatorPoapSectionSubtitle,
          iconUrl: config.iconUrl,
          rarityLabel: localizedPoapRarityLabel(l10n, config.rarity),
          eligibilityLabel: l10n.exhibitionDetailPoapProofTypeMarkerAttendance,
          claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
          claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
        ),
      ],
    ];
    return inlineTitle != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: fields)
        : CreatorSection(title: l10n.creatorPoapSectionTitle, children: fields);
  }
}
