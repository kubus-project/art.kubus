import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/collectible.dart';
import '../../utils/kubus_date_format.dart';

String editionRarityLabel(CollectibleRarity rarity, AppLocalizations l10n) =>
    switch (rarity) {
      CollectibleRarity.common => l10n.collectibleRarityCommon,
      CollectibleRarity.uncommon => l10n.collectibleRarityUncommon,
      CollectibleRarity.rare => l10n.collectibleRarityRare,
      CollectibleRarity.epic => l10n.collectibleRarityEpic,
      CollectibleRarity.legendary => l10n.collectibleRarityLegendary,
      CollectibleRarity.mythic => l10n.collectibleRarityMythic,
    };

String editionStatusLabel(CollectibleStatus status, AppLocalizations l10n) =>
    switch (status) {
      CollectibleStatus.minted => l10n.collectibleStatusMinted,
      CollectibleStatus.listed => l10n.collectibleStatusListed,
      CollectibleStatus.sold => l10n.collectibleStatusSold,
      CollectibleStatus.transferred => l10n.collectibleStatusTransferred,
      CollectibleStatus.burned => l10n.collectibleStatusBurned,
    };

/// The name of a recorded property that says something to a reader. Everything
/// else the record carries (its own keys, evidence, lists) is null and is not
/// shown.
String? editionPropertyLabel(String key, AppLocalizations l10n) =>
    switch (key) {
      'minted_by' => l10n.marketplacePropertyMintedByLabel,
      'mint_address' => l10n.marketplacePropertyMintAddressLabel,
      _ => null,
    };

String editionDate(BuildContext context, DateTime date) =>
    KubusDateFormat.dMMMy(Localizations.localeOf(context).toLanguageTag())
        .format(date);
