import '../../config/config.dart';
import '../../providers/profile_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../utils/wallet_utils.dart';

class Web3CapabilityContext {
  const Web3CapabilityContext({
    required this.authority,
    required this.profileHydrated,
    required this.profileSignedIn,
    required this.profileIsArtist,
    required this.profileIsInstitution,
    required this.web3Enabled,
    required this.governanceEnabled,
    required this.marketplaceEnabled,
    required this.editionCreationEnabled,
    this.entityOwnerAddress,
    this.entityIsListed = false,
    this.proposalAllowsVoting = true,
  });

  factory Web3CapabilityContext.fromProviders({
    required ProfileProvider profileProvider,
    required WalletProvider walletProvider,
    String? entityOwnerAddress,
    bool entityIsListed = false,
    bool proposalAllowsVoting = true,
  }) {
    return Web3CapabilityContext(
      authority: walletProvider.authority,
      profileHydrated: profileProvider.hasHydratedProfile,
      profileSignedIn: profileProvider.isSignedIn,
      profileIsArtist: profileProvider.currentUser?.isArtist ?? false,
      profileIsInstitution: profileProvider.currentUser?.isInstitution ?? false,
      web3Enabled: AppConfig.isFeatureEnabled('web3'),
      governanceEnabled: AppConfig.isFeatureEnabled('dao'),
      marketplaceEnabled: AppConfig.isFeatureEnabled('marketplace'),
      editionCreationEnabled: AppConfig.isFeatureEnabled('nftMinting'),
      entityOwnerAddress: entityOwnerAddress,
      entityIsListed: entityIsListed,
      proposalAllowsVoting: proposalAllowsVoting,
    );
  }

  final WalletAuthoritySnapshot authority;
  final bool profileHydrated;
  final bool profileSignedIn;
  final bool profileIsArtist;
  final bool profileIsInstitution;
  final bool web3Enabled;
  final bool governanceEnabled;
  final bool marketplaceEnabled;
  final bool editionCreationEnabled;
  final String? entityOwnerAddress;
  final bool entityIsListed;
  final bool proposalAllowsVoting;
}

class Web3Capabilities {
  const Web3Capabilities({
    required this.needsAccount,
    required this.hasAccount,
    required this.hasWalletIdentity,
    required this.signerReady,
    required this.canTransact,
    required this.canViewGovernance,
    required this.canViewOwnGovernanceHistory,
    required this.canVote,
    required this.canCreateProposal,
    required this.canDelegate,
    required this.canViewDigitalEditions,
    required this.canCreateEdition,
    required this.canManageEdition,
    required this.canListEdition,
    required this.canUnlistEdition,
  });

  final bool needsAccount;
  final bool hasAccount;
  final bool hasWalletIdentity;
  final bool signerReady;
  final bool canTransact;

  final bool canViewGovernance;
  final bool canViewOwnGovernanceHistory;
  final bool canVote;
  final bool canCreateProposal;
  final bool canDelegate;

  final bool canViewDigitalEditions;
  final bool canCreateEdition;
  final bool canManageEdition;
  final bool canListEdition;
  final bool canUnlistEdition;
}

class Web3CapabilityResolver {
  const Web3CapabilityResolver._();

  static Web3Capabilities resolve(Web3CapabilityContext context) {
    final authority = context.authority;
    // Whether an account is signed in is the profile provider's one answer; the
    // wallet authority says nothing about it. A wallet-less account signs in
    // through its own profile, so it counts here without a wallet.
    final hasAccount = context.profileSignedIn;
    // Mutations continue to fail closed until the authenticated profile has
    // hydrated. Profile roles and personas must never flash stale privileges.
    final profileReadyForPrivileges =
        context.profileHydrated && context.profileSignedIn;
    final hasWalletIdentity = authority.hasWalletIdentity;
    final signerReady = authority.canTransact;
    final canTransact = hasAccount &&
        profileReadyForPrivileges &&
        hasWalletIdentity &&
        signerReady;
    final isEditionCreator =
        context.profileIsArtist || context.profileIsInstitution;
    final ownsEntity = hasWalletIdentity &&
        WalletUtils.equals(
          authority.walletAddress,
          context.entityOwnerAddress,
        );

    final canViewGovernance = context.web3Enabled && context.governanceEnabled;
    final canParticipateInGovernance = canViewGovernance && canTransact;
    final canViewDigitalEditions =
        context.web3Enabled && context.marketplaceEnabled;
    final canManageEdition =
        canViewDigitalEditions && canTransact && ownsEntity;

    return Web3Capabilities(
      needsAccount: !hasAccount,
      hasAccount: hasAccount,
      hasWalletIdentity: hasWalletIdentity,
      signerReady: signerReady,
      canTransact: canTransact,
      canViewGovernance: canViewGovernance,
      canViewOwnGovernanceHistory:
          canViewGovernance && hasAccount && hasWalletIdentity,
      canVote: canParticipateInGovernance && context.proposalAllowsVoting,
      canCreateProposal: canParticipateInGovernance,
      canDelegate: canParticipateInGovernance,
      canViewDigitalEditions: canViewDigitalEditions,
      canCreateEdition: canViewDigitalEditions &&
          canTransact &&
          context.editionCreationEnabled &&
          isEditionCreator,
      canManageEdition: canManageEdition,
      canListEdition: canManageEdition && !context.entityIsListed,
      canUnlistEdition: canManageEdition && context.entityIsListed,
    );
  }
}
