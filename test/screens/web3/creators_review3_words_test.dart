import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Counted sentences take the right Slovene form.
void main() {
  test('invite results in one, two, few and many', () async {
    final sl = await AppLocalizations.delegate.load(const Locale('sl'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect([
      for (final n in [1, 2, 3, 5]) sl.artworkCreatorInviteSentPlural(n)
    ], [
      'Umetnina je ustvarjena. Poslano je 1 vabilo.',
      'Umetnina je ustvarjena. Poslani sta 2 vabili.',
      'Umetnina je ustvarjena. Poslana so 3 vabila.',
      'Umetnina je ustvarjena. Poslanih je 5 vabil.',
    ]);
    expect(sl.artworkCreatorInviteFailedPlural(1),
        'Umetnina je ustvarjena. 1 vabila ni bilo mogo\u010de poslati.');
    expect(sl.artworkCreatorInviteFailedPlural(2),
        'Umetnina je ustvarjena. 2 vabil ni bilo mogo\u010de poslati.');
    expect(en.artworkCreatorInviteSentPlural(1),
        'Artwork created. 1 invite sent.');
    expect(en.artworkCreatorInviteFailedPlural(2),
        'Artwork created. 2 invites could not be sent.');
  });
}
