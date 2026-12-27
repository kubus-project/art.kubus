import '../../l10n/app_localizations.dart';
import '../../models/dao.dart';

/// The kind of a proposal in words.
String governanceTypeLabel(AppLocalizations l10n, ProposalType type) =>
    switch (type) {
      ProposalType.platformUpdate => l10n.daoProposalTypePlatformUpdate,
      ProposalType.rewards => l10n.daoProposalTypeRewards,
      ProposalType.featureRequest => l10n.daoProposalTypeFeatureRequest,
      ProposalType.governance => l10n.daoProposalTypeGovernance,
      ProposalType.community => l10n.daoProposalTypeCommunity,
    };

/// The word for a treasury movement; an unknown kind is said as it is written.
String governanceTransactionLabel(AppLocalizations l10n, String type) =>
    switch (type) {
      'treasury' => l10n.governanceTxTreasury,
      'proposal_execution' => l10n.governanceTxExecution,
      'delegate_reward' => l10n.governanceTxReward,
      _ => type.replaceAll('_', ' '),
    };
