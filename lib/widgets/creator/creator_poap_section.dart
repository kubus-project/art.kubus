import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../common/kubus_check_square.dart';
import '../../utils/kubus_family_tokens.dart';
import '../detail/poap_detail_card.dart';
import 'creator_kit.dart';
import 'flat/creator_fields.dart';

/// Mutable POAP badge configuration shared by the event and exhibition
/// creators. Persisted through PUT /api/{events|exhibitions}/:id/poap after
/// the main entity save succeeds.
class CreatorPoapConfig {
  bool enabled;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController rewardController;
  String rarity;
  String proofType; // marker_attendance | scan_proof
  Uint8List? iconBytes;
  String? iconFileName;
  String? iconUrl;

  CreatorPoapConfig({
    this.enabled = false,
    String? title,
    String? description,
    int rewardKub8 = 0,
    this.rarity = 'common',
    this.proofType = 'marker_attendance',
    this.iconUrl,
  })  : titleController = TextEditingController(text: title ?? ''),
        descriptionController = TextEditingController(text: description ?? ''),
        rewardController = TextEditingController(
            text: rewardKub8 > 0 ? rewardKub8.toString() : '');

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    rewardController.dispose();
  }

  bool get hasTitle => titleController.text.trim().isNotEmpty;

  int get rewardKub8 {
    final parsed = int.tryParse(rewardController.text.trim());
    if (parsed == null || parsed < 0) return 0;
    return parsed;
  }

  Map<String, dynamic> toPayload({String? uploadedIconUrl}) {
    final icon = (uploadedIconUrl ?? iconUrl ?? '').trim();
    return <String, dynamic>{
      'enabled': enabled,
      'title': titleController.text.trim(),
      'description': descriptionController.text.trim(),
      if (icon.isNotEmpty) 'iconUrl': icon,
      'rarity': rarity,
      'rewardKub8': rewardKub8,
      'proofType': proofType,
    };
  }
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
  final Color? accentColor;
  final String? inlineTitle, inlineSubtitle;

  const CreatorPoapSection({
    super.key,
    required this.config,
    required this.onChanged,
    required this.onPickIcon,
    this.inlineTitle,
    this.inlineSubtitle,
    this.enabled = true,
    this.accentColor,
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
            onChanged: enabled ? toggle : null,
            activeColor: accentColor),
      if (config.enabled) ...[
        const CreatorFieldSpacing(),
        CreatorTextBox(
          controller: config.titleController,
          label: l10n.creatorPoapTitleLabel,
          enabled: enabled,
          onChanged: (_) => onChanged(),
          validator: (v) {
            if (config.enabled && (v ?? '').trim().isEmpty) {
              return l10n.creatorPoapTitleRequired;
            }
            return null;
          },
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
        if (AppConfig.web3Enabled) ...[
          const CreatorFieldSpacing(),
          CreatorTextBox(
            controller: config.rewardController,
            label: l10n.creatorPoapRewardLabel,
            keyboardType: TextInputType.number,
            enabled: enabled,
            onChanged: (_) => onChanged(),
          ),
          const CreatorFieldSpacing(),
        ],
        CreatorChoice<String>(
          label: l10n.creatorPoapProofTypeLabel,
          options: [
            ('marker_attendance', l10n.creatorPoapProofMarkerAttendance),
            ('scan_proof', l10n.creatorPoapProofScan),
          ],
          selected: config.proofType,
          onSelected: enabled
              ? (value) {
                  config.proofType = value;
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
          rewardLabel: AppConfig.web3Enabled && config.rewardKub8 > 0
              ? '+${config.rewardKub8} KUB8'
              : null,
          eligibilityLabel: config.proofType == 'scan_proof'
              ? l10n.creatorPoapProofScan
              : l10n.creatorPoapProofMarkerAttendance,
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
