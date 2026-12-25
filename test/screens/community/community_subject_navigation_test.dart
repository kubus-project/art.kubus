import 'dart:async';

import 'package:art_kubus/models/community_subject.dart';
import 'package:art_kubus/screens/desktop/desktop_shell_scope.dart';
import 'package:art_kubus/screens/events/event_detail_screen.dart';
import 'package:art_kubus/utils/community_subject_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/product_surface_harness.dart';

void main() {
  testWidgets('an event subject opens one event page in the desktop shell', (
    tester,
  ) async {
    final opened = <Widget>[];
    await pumpProductSurface(
      tester,
      size: const Size(1440, 900),
      child: DesktopShellScope(
        pushScreen: opened.add,
        popScreen: () {},
        navigateToRoute: (_) {},
        openNotifications: () {},
        openFunctionsPanel: (_, {Widget? content}) {},
        setFunctionsPanelContent: (_) {},
        closeFunctionsPanel: () {},
        canPop: true,
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => unawaited(
                CommunitySubjectNavigation.open(
                  context,
                  subject: const CommunitySubjectRef(
                    type: 'event',
                    id: ' event-1 ',
                    title: 'Bodies of Water',
                  ),
                  titleOverride: 'Bodies of Water',
                ),
              ),
              child: const Text('Open event'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open event'));
    await tester.pump();

    expect(opened, hasLength(1));
    final page = (opened.single as DesktopSubScreen).child;
    expect(page, isA<EventDetailScreen>());
    expect((page as EventDetailScreen).eventId, 'event-1');
    expect(tester.takeException(), isNull);
  });
}
