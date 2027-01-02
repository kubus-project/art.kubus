// A write or claim started under one account must leave nothing behind for the
// next one: the record, the lists, the badge and the busy flags stay as the
// account change left them.
import 'dart:async';
import 'dart:typed_data';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:art_kubus/services/media_upload_optimizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _poap = <String, dynamic>{
  'poap': {'id': 'p', 'title': 'Badge', 'code': 'b'},
  'claimed': true,
};

class _Api extends Fake implements BackendApiService {
  final created = Completer<Exhibition?>();
  final updated = Completer<Exhibition?>();
  final deleted = Completer<bool>();
  final linked = Completer<Map<String, dynamic>>();
  final unlinked = Completer<Map<String, dynamic>>();
  final claimed = Completer<ExhibitionPoapStatus?>();
  final eventClaimed = Completer<EventPoapStatus?>();
  final badges = <Completer<ExhibitionPoapStatus?>>[];

  Exhibition record = Exhibition(id: 'x', title: 'Second account');

  @override
  Future<Exhibition?> getExhibition(String id) async => record;

  final uploaded = Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> uploadFile({
    required List<int> fileBytes,
    required String fileName,
    required String fileType,
    Map<String, String>? metadata,
    String? walletAddress,
    String targetStorage = 'http',
    bool compress = true,
    UploadCompressionPolicy? compressionPolicy,
    void Function(UploadCompressionProgress progress)? onCompressionProgress,
  }) =>
      uploaded.future;

  @override
  Future<Exhibition?> createExhibition(Map<String, dynamic> payload) =>
      created.future;

  @override
  Future<Exhibition?> updateExhibition(
          String id, Map<String, dynamic> updates) =>
      updated.future;

  @override
  Future<bool> deleteExhibition(String id) => deleted.future;

  @override
  Future<Map<String, dynamic>> linkExhibitionArtworks(
          String exhibitionId, List<String> artworkIds) =>
      linked.future;

  @override
  Future<Map<String, dynamic>> unlinkExhibitionArtwork(
          String exhibitionId, String artworkId) =>
      unlinked.future;

  @override
  Future<Map<String, dynamic>> upsertExhibitionPoap(
          String exhibitionId, Map<String, dynamic> payload) async =>
      <String, dynamic>{};

  @override
  Future<ExhibitionPoapStatus?> claimExhibitionPoap(
    String exhibitionId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) =>
      claimed.future;

  @override
  Future<EventPoapStatus?> claimEventPoap(
    String eventId, {
    String? attendanceMarkerId,
    String? claimProofToken,
    String? proofSource,
  }) =>
      eventClaimed.future;

  @override
  Future<ExhibitionPoapStatus?> getExhibitionPoap(String exhibitionId) {
    badges.add(Completer<ExhibitionPoapStatus?>());
    return badges.last.future;
  }
}

/// The account changes, then the next account holds its own record.
Future<void> _switch(ExhibitionsProvider provider) async {
  provider.clearAccountScopedState();
  await provider.fetchExhibition('x', force: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  late _Api api;
  late ExhibitionsProvider provider;
  setUp(() {
    api = _Api();
    provider = ExhibitionsProvider(api: api);
  });

  void expectUntouched() {
    expect(provider.exhibitions.map((e) => e.title), ['Second account']);
    expect(provider.exhibitionById('x')?.artworkIds, isEmpty);
    expect(provider.poapStatusFor('x'), isNull);
    expect(provider.isMutating, isFalse);
    expect(provider.isRelationSyncing, isFalse);
    expect(provider.isPoapClaiming, isFalse);
  }

  test('a late create is not kept', () async {
    final write = provider.createExhibition(<String, dynamic>{});
    await _switch(provider);
    api.created.complete(Exhibition(id: 'n', title: 'Unlisted'));
    expect(await write, isNull);
    expectUntouched();
  });

  test('a late update is not kept', () async {
    final write = provider.updateExhibition('x', <String, dynamic>{});
    await _switch(provider);
    api.updated.complete(Exhibition(id: 'x', title: 'Unlisted'));
    expect(await write, isNull);
    expectUntouched();
  });

  test('a late delete removes nothing', () async {
    final write = provider.deleteExhibition('x');
    await _switch(provider);
    api.deleted.complete(true);
    await write;
    expectUntouched();
  });

  test('a late artwork link changes nothing', () async {
    final write = provider.linkExhibitionArtworks('x', ['art']);
    await _switch(provider);
    api.linked.complete(<String, dynamic>{});
    await write;
    expectUntouched();
  });

  test('a late artwork unlink changes nothing', () async {
    api.record =
        Exhibition(id: 'x', title: 'Second account', artworkIds: ['art']);
    final write = provider.unlinkExhibitionArtwork('x', 'art');
    await _switch(provider);
    api.unlinked.complete(<String, dynamic>{});
    await write;
    expect(provider.exhibitionById('x')?.artworkIds, ['art']);
  });

  test('a late cover upload is not handed back', () async {
    final write = provider.uploadExhibitionCover(
        bytes: Uint8List(1), fileName: 'cover.jpg');
    await _switch(provider);
    api.uploaded.complete(<String, dynamic>{'uploadedUrl': '/cover.jpg'});
    expect(await write, isNull);
    expect(provider.isUploadingCover, isFalse);
  });

  test('a late exhibition claim is not kept', () async {
    final write = provider.claimExhibitionPoap('x');
    await _switch(provider);
    api.claimed.complete(ExhibitionPoapStatus.fromJson(_poap));
    expect(await write, isNull);
    expectUntouched();
  });

  test('a late event claim is not kept', () async {
    final events = EventsProvider(api: api);
    final write = events.claimEventPoap('e');
    events.clearAccountScopedState();
    api.eventClaimed.complete(EventPoapStatus.fromJson(_poap));
    expect(await write, isNull);
    expect(events.poapStatusFor('e'), isNull);
    expect(events.isPoapClaiming, isFalse);
  });

  test('a late write does not end the busy state of the next one', () async {
    final first = provider.updateExhibition('x', <String, dynamic>{});
    provider.clearAccountScopedState();
    provider.createExhibition(<String, dynamic>{}).ignore();
    api.updated.complete(null);
    await first;
    expect(provider.isMutating, isTrue);
  });

  test('a late badge read leaves the newer read loading', () async {
    final first = provider.fetchExhibitionPoap('x');
    provider.clearAccountScopedState();
    final second = provider.fetchExhibitionPoap('x');
    api.badges.first.complete(null);
    await first;
    expect(provider.isPoapLoading, isTrue);
    api.badges.last.complete(null);
    await second;
    expect(provider.isPoapLoading, isFalse);
  });
  test('a badge read that began before a claim does not undo it', () async {
    final read = provider.fetchExhibitionPoap('x');
    final claim = provider.claimExhibitionPoap('x');
    api.claimed.complete(ExhibitionPoapStatus.fromJson(_poap));
    await claim;
    api.badges.single.complete(ExhibitionPoapStatus.fromJson(
        <String, dynamic>{..._poap, 'claimed': false}));
    expect((await read)?.claimed, isTrue);
    expect(provider.poapStatusFor('x')?.claimed, isTrue);
  });

  test('a failed refresh after a badge write keeps the next account\'s badge',
      () async {
    final write = provider.upsertExhibitionPoap('x', <String, dynamic>{});
    while (api.badges.isEmpty) {
      await pumpEventQueue();
    }
    await _switch(provider);
    final next = provider.fetchExhibitionPoap('x');
    api.badges.last.complete(ExhibitionPoapStatus.fromJson(_poap));
    await next;
    api.badges.first.completeError(StateError('outage'));
    await write;
    expect(provider.poapStatusFor('x'), isNotNull);
  });
}
