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
  final edits = <Completer<KubusEvent?>>[];
  Completer<KubusEvent?> get edit => edits.single;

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
  Future<KubusEvent?> updateEvent(String id, Map<String, dynamic> updates) {
    final result = Completer<KubusEvent?>();
    edits.add(result);
    return result.future;
  }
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

  KubusEvent wire(
          {int? revision, String status = 'scheduled', bool rich = false}) =>
      KubusEvent.fromJson({
        'id': 'e',
        'title': 'Museum evening',
        'status': 'published',
        'scheduleStatus': status,
        if (revision != null)
          'updatedAt': DateTime.utc(2026, 12, revision).toIso8601String(),
        'venue': {'id': 'venue', 'name': 'Museum'},
        'sourceAttribution': {
          'label': 'Museum',
          'sourceUrl': 'https://museum.example/event'
        },
        if (rich) 'description': 'Full event notes',
        if (rich) 'myRole': 'editor',
      });

  Future<void> page(KubusEvent event) async {
    final load = events.loadInstitutionProgramme('venue');
    api.pages[('venue', 0)]!.complete((events: [event], nextOffset: null));
    await load;
  }

  Future<void> hydrate(KubusEvent event) async {
    final load = events.fetchEvent('e', force: true);
    api.details.last.complete(event);
    await load;
  }

  for (final pageRevision in <int?>[1, 2, null]) {
    test(
        'a hydrated event ignores a lower, equal or unknown page ($pageRevision) while detail advances',
        () async {
      final initial = wire(revision: 2, rich: true);
      await hydrate(initial);
      final pending = events.fetchEvent('e', force: true);
      await page(wire(revision: pageRevision, status: 'postponed'));
      expect(events.eventById('e'), same(initial));
      expect(events.isEventDetailHydrated('e'), isTrue);
      final cancelled = wire(revision: 3, status: 'cancelled', rich: true);
      api.details.last.complete(cancelled);
      expect(await pending, same(cancelled));
      expect(
          events.institutionProgramme('venue')!.events.single, same(cancelled));
    });
  }

  for (final pageRevision in <int?>[2, null]) {
    test(
        'identical sparse facts ($pageRevision) cannot supersede an unstamped pending singleton',
        () async {
      final initial = wire(revision: 2);
      await page(initial);
      final pending = events.fetchEvent('e', force: true);
      await page(wire(revision: pageRevision));
      expect(events.eventById('e'), same(initial));
      final cancelled = wire(status: 'cancelled', rich: true);
      api.details.last.complete(cancelled);
      expect(await pending, same(cancelled));
      expect(events.institutionProgramme('venue')!.events.single.description,
          'Full event notes');
    });
  }

  for (final detailRevision in <int?>[2, 3, null, 4]) {
    test(
        'after a genuinely newer page, an earlier detail at $detailRevision respects revision and dispatch order',
        () async {
      await hydrate(wire(revision: 1, rich: true));
      final pending = events.fetchEvent('e', force: true);
      await page(wire(revision: 3, status: 'cancelled'));
      final current = events.eventById('e')!;
      expect(current.scheduleStatus, 'cancelled');
      expect(current.description, 'Full event notes');
      expect(events.isEventDetailHydrated('e'), isFalse);
      final detail =
          wire(revision: detailRevision, status: 'postponed', rich: true);
      api.details.last.complete(detail);
      final wins = detailRevision == 4;
      expect(await pending, same(wins ? detail : current));
      expect(events.isEventDetailHydrated('e'), wins);
      if (!wins) {
        await hydrate(wire(revision: 3, status: 'cancelled', rich: true));
        expect(events.isEventDetailHydrated('e'), isTrue);
      }
    });
  }

  test('a no-op page does not hide a definitive singleton 404', () async {
    await hydrate(wire(revision: 1, rich: true));
    final pending = expectLater(
        events.fetchEvent('e', force: true), throwsA(isA<StateError>()));
    await page(wire(revision: 1));
    api.details.last.completeError(StateError('Request failed: 404'));
    await pending;
    expect(events.eventById('e'), isNull);
    expect(events.institutionProgramme('venue')!.events, isEmpty);
  });

  for (final writeRevision in <int?>[null, 2]) {
    test(
        'a confirmed editor change ($writeRevision) beats contemporaneous sparse and singleton reads',
        () async {
      await page(wire(revision: 1));
      final edit = events.updateEvent('e', {'scheduleStatus': 'cancelled'});
      final pending = events.fetchEvent('e', force: true);
      final racingPage = events.loadInstitutionProgramme('venue');
      api.edit.complete(KubusEvent.fromJson({
        'id': 'e',
        'scheduleStatus': 'cancelled',
        if (writeRevision != null)
          'updatedAt': DateTime.utc(2026, 12, writeRevision).toIso8601String()
      }));
      final current = await edit;
      api.pages[('venue', 0)]!.complete(
          (events: [wire(revision: writeRevision)], nextOffset: null));
      await racingPage;
      // When the edit omitted its stamp, the inherited revision is only a
      // lower bound. A pending GET cannot claim to be newer than that edit.
      api.details.last.complete(wire(revision: 2, rich: true));
      expect(await pending, same(current));
      for (final stamp in <int?>[1, writeRevision, null]) {
        await page(wire(revision: stamp));
        expect(events.eventById('e'), same(current));
      }
      expect(events.institutionProgramme('venue')!.events.single.scheduleStatus,
          'cancelled');
      expect(current!.venue?.name, 'Museum');
      final fresh = wire(revision: 3, status: 'postponed', rich: true);
      await hydrate(fresh);
      expect(events.eventById('e'), same(fresh));
    });
  }

  for (final stamp in <int?>[1, null]) {
    test(
        'out-of-order confirmed edits keep the later edit for ambiguous revision $stamp',
        () async {
      await hydrate(wire(revision: 1, rich: true));
      final first = events.updateEvent('e', {'scheduleStatus': 'postponed'});
      final last = events.updateEvent('e', {'scheduleStatus': 'cancelled'});
      api.edits[1].complete(wire(revision: stamp, status: 'cancelled'));
      final accepted = await last;
      api.edits[0].complete(wire(revision: stamp, status: 'postponed'));
      expect(await first, same(accepted));
      await page(wire(revision: stamp));
      expect(events.eventById('e'), same(accepted));
      expect(accepted!.description, 'Full event notes');
    });
  }

  test('a meaningful unversioned page outranks an older unversioned read',
      () async {
    await page(wire());
    final old = events.fetchEvent('e', force: true);
    await page(wire(status: 'cancelled'));
    final accepted = events.eventById('e');
    api.details.last.complete(wire(status: 'scheduled', rich: true));
    expect(await old, same(accepted));
    expect(accepted!.scheduleStatus, 'cancelled');
    final fresh = wire(status: 'postponed', rich: true);
    await hydrate(fresh);
    expect(events.eventById('e'), same(fresh));
  });

  test(
      'a newer public revision advances a dated edit and preserves its omitted detail',
      () async {
    await hydrate(wire(revision: 1, rich: true));
    final edit = events.updateEvent('e', {'scheduleStatus': 'postponed'});
    final read = events.loadInstitutionProgramme('venue');
    api.edit.complete(wire(revision: 2, status: 'postponed'));
    await edit;
    api.pages[('venue', 0)]!.complete(
        (events: [wire(revision: 3, status: 'cancelled')], nextOffset: null));
    await read;
    final current = events.institutionProgramme('venue')!.events.single;
    expect(current.scheduleStatus, 'cancelled');
    expect(current.description, 'Full event notes');
    expect(current.myRole, 'editor');
    expect(events.isEventDetailHydrated('e'), isFalse);
  });

  test('an edit from the removed lifetime cannot overwrite a recreated ID',
      () async {
    await hydrate(wire(revision: 1, rich: true));
    final oldEdit = events.updateEvent('e', {'scheduleStatus': 'cancelled'});
    final removed = events.deleteEvent('e');
    api.deletion.complete(true);
    await removed;
    final recreated = wire(revision: 2, status: 'postponed');
    await page(recreated);
    api.edit.complete(wire(revision: 5, status: 'cancelled'));
    expect(await oldEdit, same(recreated));
    expect(
        events.institutionProgramme('venue')!.events.single, same(recreated));
  });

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
      final oldLifetime = events.fetchEvent('e', force: true);
      final staleResponse = api.details.last;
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
      final apparentlyNewer = _event('e', status: 'cancelled', revision: 10);
      api.pages[('old-venue', 0)]!
          .complete((events: [apparentlyNewer], nextOffset: null));
      await oldOtherVenue;
      staleResponse.complete(apparentlyNewer);
      expect(await oldLifetime, same(recreated));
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
