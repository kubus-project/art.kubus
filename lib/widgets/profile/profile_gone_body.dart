import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../public_entity_not_found_body.dart';

/// A profile that is missing, private or deleted (R60.2): the slanted "Oops."
/// page with the way to the map. No Retry. The page around it has the one Back.
///
/// MERGE: the shared parts lane draws this page as `PublicEntityNotFoundBody`;
/// then [build] is that one widget, with this sentence.
class ProfileGoneBody extends StatelessWidget {
  const ProfileGoneBody({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PublicEntityNotFoundBody(
      sentence: l10n.publicEntityGoneReason,
      showBack: false,
      scrolls: false,
    );
  }
}
