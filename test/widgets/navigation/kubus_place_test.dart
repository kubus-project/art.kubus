import 'package:art_kubus/widgets/navigation/kubus_place.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<KubusPlace> places({
    bool signedIn = true,
    bool web3 = true,
    bool nodes = true,
    bool invites = true,
  }) =>
      resolveKubusPlaces(
        signedIn: signedIn,
        web3: web3,
        nodes: nodes,
        invites: invites,
      );

  test('an account sees every place', () {
    expect(places(), KubusPlace.values);
  });

  test('a build without web3 has no wallet, editions or governance', () {
    final store = places(web3: false);

    expect(
      store.where((place) => place.group == KubusPlaceGroup.labs),
      isEmpty,
    );
    expect(
      KubusPlace.values.toSet().difference(store.toSet()),
      {KubusPlace.wallet, KubusPlace.editions, KubusPlace.governance},
    );
  });

  test('the build switch reaches the island', () {
    const web3 = bool.fromEnvironment('KUBUS_WEB3_ENABLED', defaultValue: true);

    expect(
      resolveKubusPlaces(signedIn: true).contains(KubusPlace.wallet),
      web3,
      reason: 'run again with --dart-define=KUBUS_WEB3_ENABLED=false',
    );
  });

  test('Node and invites follow their own switches', () {
    expect(places(nodes: false), isNot(contains(KubusPlace.node)));
    expect(places(invites: false), isNot(contains(KubusPlace.invites)));
    expect(places(signedIn: false), isNot(contains(KubusPlace.invites)));
  });

  test(
      'a visitor can enter the map, AR, the community, home and the wallet gate',
      () {
    expect(
      places(signedIn: false).where((place) => !place.needsAccount),
      [
        KubusPlace.map,
        KubusPlace.ar,
        KubusPlace.community,
        KubusPlace.home,
        KubusPlace.profile,
        KubusPlace.notifications,
        KubusPlace.settings,
        KubusPlace.wallet,
      ],
    );
  });

  test('the first five keep the tab order of the phone shell', () {
    expect(KubusPlace.main, [
      KubusPlace.map,
      KubusPlace.ar,
      KubusPlace.community,
      KubusPlace.home,
      KubusPlace.profile,
    ]);
  });

  test('every desktop route belongs to one of the five', () {
    for (final entry in const {
      '/explore': KubusPlace.map,
      '/ar': KubusPlace.ar,
      '/community': KubusPlace.community,
      '/home': KubusPlace.home,
      '/institution': KubusPlace.profile,
      '/kubus-node': KubusPlace.profile,
      '/wallet': KubusPlace.profile,
      '/marketplace': KubusPlace.profile,
      '/governance': KubusPlace.profile,
    }.entries) {
      expect(KubusPlace.ofRoute(entry.key), entry.value);
    }
    expect(KubusPlace.ofRoute('/messages'), KubusPlace.community);
    expect(KubusPlace.ofRoute('/artist-studio'), KubusPlace.profile);
  });

  test('the upright menu marks a place, or Profile for one without a square',
      () {
    expect(KubusPlace.lit(KubusPlace.map), {KubusPlace.map});
    expect(KubusPlace.lit(KubusPlace.wallet), {KubusPlace.wallet});
    expect(KubusPlace.lit(KubusPlace.institution),
        {KubusPlace.institution, KubusPlace.profile});
    expect(KubusPlace.lit(null), isEmpty);
  });
}
