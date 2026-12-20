import 'dart:async';

import 'package:art_kubus/providers/artwork_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('two artwork pages observe one shared reservation', () {
    final provider = ArtworkProvider();
    addTearDown(provider.dispose);
    var firstPageNotices = 0;
    var secondPageNotices = 0;
    provider.addListener(() => firstPageNotices++);
    provider.addListener(() => secondPageNotices++);

    final firstPageReservation = provider.takeArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
    );
    expect(firstPageReservation, isNotNull);
    expect(provider.isArtworkReserved('shared-artwork'), isTrue);
    expect(firstPageNotices, 1);
    expect(secondPageNotices, 1);

    final secondPageReservation = provider.takeArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
    );
    expect(secondPageReservation, isNull);
    expect(firstPageNotices, 1);
    expect(secondPageNotices, 1);

    provider.releaseArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
      firstPageReservation!,
    );
    expect(provider.isArtworkReserved('shared-artwork'), isFalse);
    expect(firstPageNotices, 2);
    expect(secondPageNotices, 2);
  });

  test('account reset frees publish and delete, but keeps edition', () async {
    final provider = ArtworkProvider();
    addTearDown(provider.dispose);

    final oldPublication = provider.takeArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
    )!;
    final oldDeletion = provider.takeArtworkReservation(
      'deleted-artwork',
      ArtworkReservationKind.deletion,
    )!;
    provider.clearAccountScopedState();
    expect(provider.isArtworkReserved('shared-artwork'), isFalse);
    expect(provider.isArtworkReserved('deleted-artwork'), isFalse);

    final newPublication = provider.takeArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
    )!;
    final newDeletion = provider.takeArtworkReservation(
      'deleted-artwork',
      ArtworkReservationKind.deletion,
    )!;
    provider.releaseArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
      oldPublication,
    );
    provider.releaseArtworkReservation(
      'deleted-artwork',
      ArtworkReservationKind.deletion,
      oldDeletion,
    );
    expect(provider.isArtworkReserved('shared-artwork'), isTrue);
    expect(provider.isArtworkReserved('deleted-artwork'), isTrue);
    provider.releaseArtworkReservation(
      'shared-artwork',
      ArtworkReservationKind.publication,
      newPublication,
    );
    provider.releaseArtworkReservation(
      'deleted-artwork',
      ArtworkReservationKind.deletion,
      newDeletion,
    );
    expect(provider.isArtworkReserved('shared-artwork'), isFalse);
    expect(provider.isArtworkReserved('deleted-artwork'), isFalse);
  });

  test('submitted edition stays reserved across account change until settled',
      () async {
    final provider = ArtworkProvider();
    addTearDown(provider.dispose);

    final edition = provider.takeArtworkReservation(
      'edition-artwork',
      ArtworkReservationKind.edition,
    )!;
    final submitted = Completer<void>();
    final releasedAfterSubmission =
        provider.releaseArtworkReservationWhenSettled(
      'edition-artwork',
      ArtworkReservationKind.edition,
      edition,
      submitted.future,
    );

    provider.clearAccountScopedState();
    expect(provider.isArtworkReserved('edition-artwork'), isTrue);
    expect(
      provider.takeArtworkReservation(
        'edition-artwork',
        ArtworkReservationKind.edition,
      ),
      isNull,
    );

    submitted.complete();
    await releasedAfterSubmission;
    expect(provider.isArtworkReserved('edition-artwork'), isFalse);
  });
}
