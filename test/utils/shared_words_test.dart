import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/collab_role.dart';
import 'package:art_kubus/utils/community_screen_utils.dart';
import 'package:art_kubus/utils/evidence_url.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test('a role is named, and an unknown one is never passed off as another',
      () {
    expect(collabRoleLabel(l10n, ' Admin '), l10n.collabRoleAdmin);
    expect(collabRoleLabel(l10n, 'creator'), l10n.commonOwner);
    expect(collabRoleLabel(l10n, 'steward'), 'steward');
  });

  test('a linked event is called an event', () {
    expect(communitySubjectTypeLabel(l10n, 'event'), l10n.commonEvent);
  });

  test('evidence may be an http or https address with a dotted host', () {
    expect(validateEvidenceUrl('http://museum.example/a', l10n), isNull);
    expect(validateEvidenceUrl('https://museum.example/a', l10n), isNull);
    expect(validateEvidenceUrl('  ', l10n), isNull);
    for (final bad in ['ftp://museum.example', 'https://localhost', 'museum']) {
      expect(
          validateEvidenceUrl(bad, l10n), l10n.institutionClaimEvidenceInvalid,
          reason: bad);
    }
  });
}
