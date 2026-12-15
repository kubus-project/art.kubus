import '../../models/user_profile.dart';
import '../../providers/account_verification_provider.dart';

/// Both owner layouts use the same verified roles for badges, actions and
/// profile covers. Public visitors use only the published profile flags.
({bool isArtist, bool isInstitution}) ownerProfileRoles(
  UserProfile? user,
  AccountVerificationProvider verification,
) =>
    (
      isArtist: (user?.isArtist ?? false) || verification.isArtist,
      isInstitution:
          (user?.isInstitution ?? false) || verification.hasInstitutionAccess,
    );
