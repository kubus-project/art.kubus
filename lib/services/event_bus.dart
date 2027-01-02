import 'dart:async';

import '../models/user.dart';

/// Tells open pages and the chat that somebody's profile changed.
class EventBus {
  static final EventBus _instance = EventBus._internal();
  factory EventBus() => _instance;
  EventBus._internal();

  final StreamController<User> _changed = StreamController.broadcast();
  final StreamController<List<User>> _read = StreamController.broadcast();

  /// The profile of the signed-in account was loaded, saved or given a picture.
  Stream<User> get profileUpdated => _changed.stream;
  void emitProfileUpdated(User person) => _changed.add(person);

  /// Several people were read anew.
  Stream<List<User>> get profilesUpdated => _read.stream;
  void emitProfilesUpdated(List<User> people) => _read.add(people);
}
