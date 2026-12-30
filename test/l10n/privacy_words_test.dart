import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/screens/community/conversation_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final sl = lookupAppLocalizations(const Locale('sl'));

  test('a private profile promises what the server holds', () {
    expect(
      en.settingsPrivateProfileSubtitle,
      'Only people who already follow you can see your posts. Nobody new can '
      'follow you while your profile is private.',
    );
    expect(
      sl.settingsPrivateProfileSubtitle,
      'Tvoje objave vidijo samo ljudje, ki ti že sledijo. Dokler je profil '
      'zaseben, ti nihče nov ne more slediti.',
    );
  });

  test('the message switch speaks of new conversations only', () {
    expect(
      en.settingsAllowMessagesSubtitle,
      'Let people start new conversations with you. Existing conversations '
      'stay open.',
    );
    expect(
      sl.settingsAllowMessagesSubtitle,
      'Dovoli, da drugi začnejo nove pogovore s tabo. Obstoječi pogovori '
      'ostanejo odprti.',
    );
  });

  test('an invitation by address does not tell whether an account exists', () {
    expect(
      en.collabInviteByAddressSent(1),
      'If this address has an account, it will receive the invitation.',
    );
    expect(
      sl.collabInviteByAddressSent(1),
      'Če ima ta naslov račun, bo prejel vabilo.',
    );
    expect(
      sl.collabInviteByAddressSent(2),
      'Če imata ta naslova račun, bosta prejela vabilo.',
    );
  });

  test('adding someone who takes no messages has its own answer', () {
    expect(
      memberFailureText(en, 'RECIPIENT_UNAVAILABLE'),
      en.messagingRecipientUnavailableToast,
    );
  });
}
