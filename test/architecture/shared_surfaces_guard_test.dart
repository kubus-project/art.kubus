import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Iterable<(String, String)> _sources() sync* {
  for (final entity in Directory('lib').listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    final path = entity.path.replaceAll(r'\', '/');
    if (path.startsWith('lib/l10n/')) continue;
    // Keys are nobody's surface, and a test has no business reading them.
    if (path == 'lib/config/api_keys.dart') {
      continue;
    }
    yield (path, entity.readAsStringSync());
  }
}

/// The text of the call whose opening bracket is at [open].
String _call(String source, int open) {
  var depth = 0;
  for (var i = open; i < source.length; i++) {
    if (source[i] == '(') depth++;
    if (source[i] == ')' && --depth == 0) return source.substring(open, i + 1);
  }
  return source.substring(open);
}

int _line(String source, int at) =>
    '\n'.allMatches(source.substring(0, at)).length + 1;

void main() {
  test('every notice goes through showKubusSnackBar', () {
    final raw = RegExp(r'\bshowSnackBar\(');
    expect([
      for (final (path, source) in _sources())
        if (path != 'lib/widgets/kubus_snackbar.dart')
          for (final match in raw.allMatches(source))
            '$path:${_line(source, match.start)}',
    ], isEmpty);
  });

  test('the theme error colour, which is ink, says nothing destructive', () {
    // A destructive act is drawn with KubusColorRoles.destructive (R60.4).
    // Each use of the error colour is counted here with what it says, so a new
    // one has to be read before the count moves.
    const stated = <String, (int, String)>{
      'lib/screens/art/ar_screen.dart': (
        9,
        'toast tone: the notice maps this background to its error square; a file error; accent of a pressed like, not a destructive act'
      ),
      'lib/screens/auth/session_reauth_prompt.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/community/group_feed_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square; text or mark of a failed or invalid state'
      ),
      'lib/screens/community/post_detail_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/community/profile_edit_screen.dart': (
        8,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/community/profile_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/community/user_profile_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/community/community_screen_parts/community_screen_p4.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_profile_edit_screen.dart': (
        8,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_user_profile_screen.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p3.dart':
          (1, 'text or mark of a failed or invalid state'),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p4.dart':
          (1, 'character count over the limit'),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p5.dart':
          (
        4,
        'toast tone: the notice maps this background to its error square; character count over the limit'
      ),
      'lib/screens/desktop/community/desktop_community_screen_parts/desktop_community_screen_p6.dart':
          (
        3,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/events/exhibition_creator_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/events/exhibition_detail_screen.dart': (
        5,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/node/kubus_node_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/node/node_pairing_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/onboarding/onboarding_flow_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/settings/availability_node_operator_screen.dart': (
        1,
        'state of a node that does not answer'
      ),
      'lib/screens/settings/settings_preferences.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p2.dart': (
        2,
        'warning sign, not a destructive act: recovery phrase export and wallet import'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p3.dart': (
        4,
        'toast tone: the notice maps this background to its error square; outgoing direction of a transaction'
      ),
      'lib/screens/spatial/artwork_spatial_mask_review_screen.dart': (
        4,
        'text or mark of a failed or invalid state and of a mask not yet decided'
      ),
      'lib/screens/spatial/artwork_spatial_review_screen.dart': (
        2,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/spatial/artwork_spatial_upload_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/artist/artist_portfolio_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/artist/artist_studio.dart': (
        1,
        'badge of waiting invites'
      ),
      'lib/screens/web3/artist/artwork_ar_manager_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/dao/governance_hub.dart': (
        5,
        'toast tone: the notice maps this background to its error square; a requirement not met'
      ),
      'lib/screens/web3/institution/institution_claim_sheet.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/institution/institution_detail_screen.dart': (
        1,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/marketplace/marketplace.dart': (
        2,
        'toast tone: the notice maps this background to its error square'
      ),
      'lib/screens/web3/wallet/mnemonic_reveal_screen.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/wallet/qr_scanner_screen.dart': (
        5,
        'toast tone: the notice maps this background to its error square; text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/wallet/receive_token_screen.dart': (
        4,
        'toast tone: the notice maps this background to its error square; warning sign, not a destructive act'
      ),
      'lib/screens/web3/wallet/send_token_screen.dart': (
        11,
        'toast tone: the notice maps this background to its error square; text or mark of a failed or invalid state'
      ),
      'lib/screens/web3/wallet/token_swap.dart': (
        4,
        'toast tone: the notice maps this background to its error square; text or mark of a failed or invalid state'
      ),
      'lib/widgets/auth_entry_shell.dart': (1, 'text of a field in error'),
      'lib/widgets/art_map_view.dart': (1, 'title of a map failure card'),
      'lib/widgets/attestation_badge_panel.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/email_verification_status_badge.dart': (
        3,
        'state of an unverified address'
      ),
      'lib/widgets/kubus_snackbar.dart': (
        1,
        'reads the tone from the background a caller gave'
      ),
      'lib/widgets/security_gate_overlay.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/wallet_custody_status_panel.dart': (
        3,
        'state of a wallet that needs recovery'
      ),
      'lib/widgets/community/community_composer_character_counter.dart': (
        1,
        'character count over the limit'
      ),
      'lib/widgets/community/community_composer_media_tray.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/community/community_likes_sheet.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/detail/artwork_engagement_sections.dart': (
        1,
        'accent of a pressed like, not a destructive act'
      ),
      'lib/widgets/detail/detail_shell_header.dart': (
        1,
        'default accent of a pressed action, not a destructive one'
      ),
      'lib/widgets/map/dialogs/street_art_claims_dialog.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/onboarding/onboarding_wallet_connect_step.dart': (
        3,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/security/security_hub_view.dart': (
        2,
        'text or mark of a failed or invalid state'
      ),
      'lib/widgets/verification/institution_verification_panel.dart': (
        1,
        'text or mark of a failed or invalid state'
      ),
    };
    final error = RegExp(r'\b(colorScheme|scheme|cs)\s*\.\s*(error|onError)\b');
    expect({
      for (final (path, source) in _sources())
        if (path.startsWith('lib/screens/') || path.startsWith('lib/widgets/'))
          if (error.allMatches(source).isNotEmpty)
            path: error.allMatches(source).length,
    }, {
      for (final entry in stated.entries) entry.key: entry.value.$1,
    });
  });

  test('a raw dialog or sheet leaves with its account', () {
    // Public reading, the guest and sign-in gates, and surfaces that already
    // close themselves with the session: how many, and why.
    const open = <String, (int, String)>{
      'lib/features/analytics/widgets/analytics_filter_sheet.dart': (
        1,
        'filters of a chart, nothing is written'
      ),
      'lib/widgets/artwork_gallery_view.dart': (
        1,
        'public pictures of an artwork'
      ),
      'lib/widgets/auth_wallet_entry_menu.dart': (
        1,
        'the guest sign-in choice'
      ),
      'lib/widgets/settings_confirmation.dart': (
        1,
        'the opener of the confirmation, which closes with its session itself'
      ),
      'lib/widgets/auth/contextual_activation_sheet.dart': (
        1,
        'the guest gate, it stays through signing in'
      ),
      'lib/widgets/common/kubus_marker_overlay_card_footer.dart': (
        1,
        'public credits of a marker'
      ),
      'lib/widgets/detail/public_link_blocks.dart': (1, 'public links'),
      'lib/widgets/spatial/walk/walk_stage.dart': (
        1,
        'the size of a public download'
      ),
      'lib/widgets/map/panels/marker_composer_controls.dart': (
        1,
        'a choice list, nothing private'
      ),
      'lib/widgets/support/support_section.dart': (
        1,
        'public ways to support kubus'
      ),
    };
    final call = RegExp(
        r'\b(showDialog|showModalBottomSheet|showGeneralDialog)\b\s*(<[^(;]*>)?\(');
    final bound =
        RegExp(r'KubusAccountBound\(|BackdropGlassSheet\(|KubusAlertDialog\(');
    final counts = <String, int>{};
    for (final (path, source) in _sources()) {
      for (final match in call.allMatches(source)) {
        final body = _call(source, match.end - 1);
        if (!bound.hasMatch(body)) {
          counts[path] = (counts[path] ?? 0) + 1;
        }
      }
    }
    expect(counts, {
      for (final entry in open.entries) entry.key: entry.value.$1,
    });
  });

  test('a dialog that stays through an account change says why', () {
    const stays = <String, (int, String)>{
      'lib/providers/security_gate_provider.dart': (
        1,
        'the suspended notice is part of signing out'
      ),
      'lib/screens/settings_screen_parts/settings_screen_p1.dart': (
        1,
        'disconnecting the wallet is part of signing out'
      ),
    };
    final optOut = RegExp(r'closesWithAccount:\s*false');
    expect({
      for (final (path, source) in _sources())
        if (optOut.hasMatch(source)) path: optOut.allMatches(source).length,
    }, {
      for (final entry in stays.entries) entry.key: entry.value.$1,
    });
  });
}
