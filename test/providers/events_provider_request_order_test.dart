import 'dart:async';

import 'package:art_kubus/models/event.dart';
import 'package:art_kubus/providers/events_provider.dart';
import 'package:art_kubus/services/backend_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Page = ({List<KubusEvent> events, int? nextOffset});

class _ControlledEvents extends Fake implements BackendApiService {
  final pages = <(String, int), Completer<_Page?>>{};
  final details = <Completer<KubusEvent?>>[];
  final general = Completer<List<Map<String, dynamic>>>();
  final deletion = Completer<bool>();
  final edit = Completer<KubusEvent?>();

  @override
  Future<_Page?> listInstitutionProgramme(String institutionId,
      {int offset = 0}) {
    final result = Completer<_Page?>();
    pages[(institutionId, offset)] = result;
    return result.future;
  }

  @override
  Future<List<Map<String, dynamic>>> listEvents(
          {bool? upcoming,
          String? from,
          String? to,
          double? lat,
          double? lng,
          double? radiusKm,
          String? hostUserId,
          int limit = 50,
          int offset = 0}) =>
      general.future;

  @override
  Future<KubusEvent?> getEvent(String id) {
    final result = Completer<KubusEvent?>();
    details.add(result);
    return result.future;
  }

  @override
  Future<bool> deleteEvent(String id) => deletion.future;

  @override
  Future<KubusEvent?> updateEvent(String id, Map<String, dynamic> updates) =>
      edit.future;
}

KubusEvent _event(String id, {String status = 'scheduled', int? revision}) =>
    KubusEvent(
        id: id,
        title: '$id $status',
        status: 'published',
        scheduleStatus: status,
        updatedAt: revision == null ? null : DateTime.utc(2026, 12, revision));

void main() {
  late _ControlledEvents api;
  late EventsProvider events;
  setUp(() {
    api = _ControlledEvents();
    events = EventsProvider(api: api);
  });
  tearDown(() => events.dispose());

  for (final removal in ['DELETE', '404']) {
    test(
        '$removal rejects older pages and permits a later recreation with its own venue order',
        () async {
      final old = _event('e', revision: 1);
      final other = _event('other');
      final first = events.loadInstitutionProgramme('venue');
      api.pages[('venue', 0)]!.complete((events: [old, other], nextOffset: 2));
      await first;
      final oldNext = events.loadInstitutionProgramme('venue', offset: 2);
      final oldOtherVenue = events.loadInstitutionProgramme('old-venue');
      final oldGeneral = events.loadEvents(refresh: true);
      final oldSingleton = events.fetchEvent('e', force: true);
      if (removal == 'DELETE') {
        final delete = events.deleteEvent('e');
        api.deletion.complete(true);
        await delete;
      } else {
        final removed = expectLater(
            events.fetchEvent('e', force: true), throwsA(isA<StateError>()));
        api.details.last.completeError(StateError('Request failed: 404'));
        await removed;
      }

      expect(events.eventById('e'), isNull);
      api.pages[('venue', 2)]!
          .complete((events: [old, _event('third')], nextOffset: null));
      api.general.complete([old.toJson(), other.toJson()]);
      api.details.first.complete(old);
      expect(await oldSingleton, isNull);
      await Future.wait([oldNext, oldGeneral]);
      expect(events.eventById('e'), isNull);
      expect(events.events.map((e) => e.id), ['other']);
      expect(events.institutionProgramme('venue')!.events.map((e) => e.id),
          ['other', 'third']);

      final fresh = events.loadInstitutionProgramme('new-venue');
      final recreated = _event('e', status: 'postponed', revision: 2);
      api.pages[('new-venue', 0)]!
          .complete((events: [other, recreated], nextOffset: null));
      await fresh;
      api.pages[('old-venue', 0)]!.complete((events: [old], nextOffset: null));
      await oldOtherVenue;
      expect(events.institutionProgramme('old-venue')!.events, isEmpty);
      expect(events.institutionProgramme('new-venue')!.events.map((e) => e.id),
          ['other', 'e']);
      expect(events.eventById('e'), same(recreated));
    });
  }

  test(
      'an out-of-order unversioned singleton or old 404 cannot undo the later singleton',
      () async {
    final oldRead = events.fetchEvent('e', force: true);
    final oldFailure = events.fetchEvent('e', force: true);
    final newRead = events.fetchEvent('e', force: true);
    final current = _event('e', status: 'cancelled');
    api.details.last.complete(current);
    expect(await newRead, same(current));
    expect(events.isDetailLoading, isTrue);
    api.details.first.complete(_event('e'));
    expect(await oldRead, same(current));
    api.details[1].completeError(StateError('Request failed: 404'));
    expect(await oldFailure, same(current));
    expect(events.eventById('e')!.scheduleStatus, 'cancelled');
    expect(events.isDetailLoading, isFalse);
    expect(events.isEventDetailHydrated('e'), isTrue);
  });

  test(
      'a late detail and an older server revision cannot undo a confirmed edit',
      () async {
    final seeded = events.loadInstitutionProgramme('venue');
    api.pages[('venue', 0)]!
        .complete((events: [_event('e', revision: 1)], nextOffset: null));
    await seeded;
    final old = events.fetchEvent('e', force: true);
    final edit = events.updateEvent('e', {'scheduleStatus': 'cancelled'});
    api.edit.complete(_event('e', status: 'cancelled', revision: 3));
    final edited = await edit;
    api.details.first.complete(_event('e', revision: 1));
    expect(await old, same(edited));
    final lagging = events.fetchEvent('e', force: true);
    api.details.last.complete(_event('e', revision: 2));
    expect(await lagging, same(edited));
    expect(events.institutionProgramme('venue')!.events.single.scheduleStatus,
        'cancelled');
    final fresh = events.fetchEvent('e', force: true);
    final next = _event('e', status: 'postponed', revision: 4);
    api.details.last.complete(next);
    expect(await fresh, same(next));
    expect(events.institutionProgramme('venue')!.events.single, same(next));
  });

  test('a previous account page cannot repopulate the new account', () async {
    final old = events.loadInstitutionProgramme('venue');
    final fromOldAccount = api.pages[('venue', 0)]!;
    events.clearAccountScopedState();
    final fresh = events.loadInstitutionProgramme('venue');
    api.pages[('venue', 0)]!
        .complete((events: [_event('new')], nextOffset: null));
    await fresh;
    fromOldAccount.complete((events: [_event('old')], nextOffset: null));
    await old;
    expect(events.eventById('old'), isNull);
    expect(events.institutionProgramme('venue')!.events.single.id, 'new');
  });
}
