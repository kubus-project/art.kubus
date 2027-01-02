import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/collab_role.dart';
import 'package:art_kubus/utils/community_screen_utils.dart';
import 'package:art_kubus/utils/evidence_url.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:art_kubus/features/analytics/analytics_entity_registry.dart';
import 'package:art_kubus/models/artwork.dart';
import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/models/saved_item.dart';
import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/providers/public_entity_takeover_provider.dart';
import 'package:art_kubus/screens/events/exhibition_workspace_role.dart';
import 'package:art_kubus/services/share/share_types.dart';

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

  test('what each role opens for an event and an exhibition', () {
    const events = <String, String>{
      'owner': 'publish edit manage delete',
      'admin': 'publish edit manage delete',
      'publisher': 'publish edit manage',
      'editor': 'edit manage',
      'curator': 'manage',
      'viewer': '',
      'guard': '',
      '': '',
    };
    const exhibitions = <String, String>{
      'owner': 'publish manage delete',
      'admin': 'publish manage delete',
      'publisher': 'publish manage',
      'host': 'manage delete',
      'editor': 'manage',
      'curator': 'manage',
      'viewer': '',
      'guard': '',
      '': '',
    };
    String event(String? role, {String? account, UserSummaryDto? host}) {
      final event = KubusEvent(id: 'e', title: 'E', myRole: role, host: host);
      return [
        if (event.canPublish) 'publish',
        if (event.canEdit(account)) 'edit',
        if (event.canManage(account)) 'manage',
        if (event.canDelete(account)) 'delete',
      ].join(' ');
    }

    events.forEach((role, rights) => expect(event(role), rights, reason: role));
    exhibitions.forEach((role, rights) {
      final show = Exhibition(id: 's', title: 'S', myRole: role);
      expect(
          [
            if (show.canPublish) 'publish',
            if (show.canManage) 'manage',
            if (show.canDelete) 'delete',
          ].join(' '),
          rights,
          reason: role);
    });

    const host = UserSummaryDto(id: 'Account-1');
    expect(event('viewer', account: 'account-1', host: host),
        'edit manage delete');
    expect(event(null, account: 'account-2', host: host), '');
    expect(event(null, host: const UserSummaryDto(id: '')), '');
  });

  test('a kind goes to the server under its own name', () {
    expect(PromotionEntityType.values.map((kind) => kind.apiValue),
        ['artwork', 'profile', 'institution', 'event', 'exhibition']);
    expect(PromotionPlacementTier.values.map((tier) => tier.apiValue),
        ['premium', 'featured', 'boost']);
    expect(ArtworkArStatus.values.map((status) => status.apiValue),
        ['NONE', 'DRAFT', 'READY', 'ERROR']);
    expect(UserPersona.values.map((persona) => persona.storageValue),
        ['lover', 'creator', 'institution']);
    expect(AnalyticsEntityType.values.map((kind) => kind.apiValue), [
      'user', 'artwork', 'collection', 'post', 'event', 'exhibition', 'dao', //
      'platform',
    ]);
    expect(AnalyticsScope.values.map((scope) => scope.apiValue),
        ['public', 'private']);
    expect(AnalyticsGroupBy.values.map((group) => group.apiValue),
        ['source', 'targetType']);
    expect(ShareEntityType.values.map((kind) => kind.analyticsTargetType), [
      'post', 'artwork', 'marker', 'event', 'exhibition', 'profile', 'nft', //
      'collection', 'institution',
    ]);
    expect(
        ShareEntityType.values.map(PublicEntityTakeoverProvider.wireTypeFor), [
      'post', 'artwork', 'marker', 'event', 'exhibition', 'profile', //
      'collectible', 'collection', 'institution',
    ]);
    expect(SavedItemType.values.map((kind) => kind.storageKey), [
      'artwork', 'community_post', 'event', 'collection', 'exhibition', //
      'artist', 'institution', 'group', 'marker',
    ]);
    expect(
        [
          'artwork', ' Profile ', 'institution', 'event', 'exhibition', //
          'collection', 'post', 'nft', null
        ].map(HomeOpeningEntityTypeApi.tryParse),
        [...HomeOpeningEntityType.values, null, null]);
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
