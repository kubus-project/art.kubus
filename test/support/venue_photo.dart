import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'profile_image_http_fixture.dart';

/// A venue page credits its photograph only once the photograph is shown, so a
/// test of the credit has to let one load. Call before the page is pumped.
Future<void> serveVenuePhoto(WidgetTester tester) async {
  final pictures = ProfileImageHttpFixture();
  await tester.runAsync(() async {
    final bytes = await pictures.imageBytes(width: 960, height: 720);
    pictures.registerImage('cover.jpg', bytes);
    pictures.registerImage('proxy', bytes);
  });
  debugNetworkImageHttpClientProvider = () => pictures.createHttpClient(null);
}

/// Lets the picture decode and the page lay out around it. Ends with the
/// image client removed, as the framework requires before a test ends.
Future<void> settleVenuePhoto(WidgetTester tester) async {
  await showVenuePhoto(tester);
  debugNetworkImageHttpClientProvider = null;
}

/// The pumps alone, for a test that installed its own image client.
Future<void> showVenuePhoto(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 500));
  }
}
