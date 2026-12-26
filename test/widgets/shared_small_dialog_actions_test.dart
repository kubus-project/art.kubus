import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String dialogActions(String path, String marker) {
    final source =
        File('lib/$path').readAsStringSync().replaceAll('\r\n', '\n');
    final markerIndex = source.indexOf(marker);
    expect(markerIndex, isNot(-1), reason: '$path must retain $marker');
    final actionsIndex = source.indexOf('actions:', markerIndex);
    expect(
      actionsIndex,
      isNot(-1),
      reason: '$path must define dialog actions',
    );
    final open = source.indexOf('[', actionsIndex);
    expect(open, isNot(-1), reason: '$path must have an action list');

    var depth = 0;
    for (var index = open; index < source.length; index++) {
      if (source[index] == '[') depth++;
      if (source[index] == ']') depth--;
      if (depth == 0) return source.substring(open, index + 1);
    }
    fail('$path has an unterminated action list');
  }

  test('small dialogs use the shared text action controls', () {
    const dialogs = <(String, String)>[
      ('screens/art/ar_screen.dart', 'spatialCaptureRecordGoneTitle'),
      ('screens/desktop/web3/desktop_marketplace_screen.dart',
        'Future<void> _listEdition'),
      ('screens/node/kubus_node_screen.dart', 'Future<void> _confirmUnpair'),
      ('screens/spatial/artwork_spatial_mask_review_screen.dart',
        'spatialMaskReviewSummaryTitle'),
      ('widgets/spatial/spatial_viewer_native.dart',
        'spatialArchiveConfirmTitle'),
      ('widgets/spatial/spatial_viewer_web.dart',
        'spatialArchiveConfirmTitle'),
      ('utils/home/home_quick_action_executor.dart',
        'return KubusAlertDialog('),
      ('screens/spatial/spatial_library_detail_screen.dart',
        'spatialEditAssociationTitle'),
      ('screens/spatial/spatial_library_detail_screen.dart',
        'spatialRemotePrivacyTitle'),
      ('screens/spatial/spatial_library_detail_screen.dart',
        'spatialLibraryDeleteRecord'),
      ('widgets/community/community_composer_layout.dart',
        'communityComposerDiscardDraft'),
    ];

    for (final (path, marker) in dialogs) {
      final actions = dialogActions(path, marker);
      expect(
        actions,
        isNot(contains('KubusButton(')),
        reason: '$path: $marker',
      );
      expect(actions, contains('TextButton('), reason: '$path: $marker');
    }

    final marketplace = File(
      'lib/screens/desktop/web3/desktop_marketplace_screen.dart',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    final detailsStart = marketplace.indexOf('Future<void> _showDetails');
    final priceStart = marketplace.indexOf('Future<void> _listEdition');
    expect(detailsStart, isNot(-1));
    expect(priceStart, greaterThan(detailsStart));
    final details = marketplace.substring(detailsStart, priceStart);
    expect(details, isNot(contains('KubusButton(')));
    expect(details, contains('TextButton('));
  });
}
