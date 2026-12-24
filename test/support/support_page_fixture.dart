import 'package:art_kubus/providers/collab_provider.dart';
import 'package:art_kubus/providers/notification_provider.dart';
import 'package:art_kubus/providers/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// What the phone island on a Help page reads, as the app provides it.
List<SingleChildWidget> islandProviders({ProfileProvider? profile}) =>
    <SingleChildWidget>[
      profile == null
          ? ChangeNotifierProvider<ProfileProvider>(
              create: (_) => ProfileProvider())
          : ChangeNotifierProvider<ProfileProvider>.value(value: profile),
      ChangeNotifierProvider<NotificationProvider>(
          create: (_) => NotificationProvider()),
      ChangeNotifierProvider<CollabProvider>(create: (_) => CollabProvider()),
    ];

const Map<String, String> _fieldIds = <String, String>{
  'Subject': 'subject',
  'Message': 'message',
  'What happened?': 'message',
  'Steps to reproduce': 'steps',
  'Expected behaviour': 'expected',
  'Actual behaviour': 'actual',
  'Reply': 'reply',
};

/// The field under the label [label]: the label stands above it.
Finder supportField(String label, {Type type = TextFormField}) =>
    find.descendant(
      of: find.byKey(ValueKey<String>('support_field_${_fieldIds[label]}')),
      matching: find.byType(type),
    );
