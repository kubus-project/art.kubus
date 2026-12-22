// A badge or relation read asked under one account must not be stored under the
// next, the same as the record reads.
import 'dart:async';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/models/exhibition.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/providers/exhibitions_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements BackendApiService {
  final events = Completer<List<KubusEvent>>();
  final exhibitions = Completer<List<Exhibition>>();
  final eventBadge = Completer<EventPoapStatus?>();
  final exhibitionBadge = Completer<ExhibitionPoapStatus?>();

  @override
  Future<List<Exhibition>> listEventExhibitions(String eventId,
          {int limit = 50, int offset = 0}) =>
      exhibitions.future;

  @override
  Future<List<KubusEvent>> listExhibitionEvents(String exhibitionId,
          {int limit = 50, int offset = 0}) =>
      events.future;

  @override
  Future<EventPoapStatus?> getEventPoap(String eventId) => eventBadge.future;

  @override
  Future<ExhibitionPoapStatus?> getExhibitionPoap(String exhibitionId) =>
      exhibitionBadge.future;
}

final _poap = <String, dynamic>{
  'poap': {'id': 'p', 'title': 'Badge', 'code': 'b'},
  'claimed': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a late event badge is not kept', () async {
    final api = _Api();
    final provider = EventsProvider(api: api);
    final load = provider.fetchEventPoap('e', force: true);
    provider.clearAccountScopedState();
    api.eventBadge.complete(EventPoapStatus.fromJson(_poap));
    expect(await load, isNull);
    expect(provider.poapStatusFor('e'), isNull);
  });

  test('a late list of an event\'s exhibitions is not kept', () async {
    final api = _Api();
    final provider = EventsProvider(api: api);
    final load = provider.loadEventExhibitions('e');
    provider.clearAccountScopedState();
    api.exhibitions.complete([Exhibition(id: 'x', title: 'Unlisted')]);
    expect(await load, isEmpty);
    expect(provider.exhibitionsForEvent('e'), isEmpty);
    expect(provider.isRelationSyncing, isFalse);
  });

  test('a late exhibition badge is not kept', () async {
    final api = _Api();
    final provider = ExhibitionsProvider(api: api);
    final load = provider.fetchExhibitionPoap('x', force: true);
    provider.clearAccountScopedState();
    api.exhibitionBadge.complete(ExhibitionPoapStatus.fromJson(_poap));
    expect(await load, isNull);
    expect(provider.poapStatusFor('x'), isNull);
  });

  test('a late programme of an exhibition is not kept', () async {
    final api = _Api();
    final provider = ExhibitionsProvider(api: api);
    final load = provider.listExhibitionEvents('x');
    provider.clearAccountScopedState();
    api.events.complete([KubusEvent(id: 'e', title: 'Unlisted')]);
    expect(await load, isEmpty);
    expect(provider.programEventsFor('x'), isEmpty);
    expect(provider.isRelationSyncing, isFalse);
  });
}
