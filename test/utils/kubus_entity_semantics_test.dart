import 'package:art_kubus/models/promotion.dart';
import 'package:art_kubus/utils/kubus_color_roles.dart';
import 'package:art_kubus/utils/kubus_entity_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Home opening accents', () {
    for (final roles in <KubusColorRoles>[
      KubusColorRoles.light,
      KubusColorRoles.dark,
    ]) {
      final label = roles == KubusColorRoles.light ? 'light' : 'dark';

      test('every record type has its kind colour ($label)', () {
        final expected = <HomeOpeningEntityType, Color>{
          HomeOpeningEntityType.artwork: roles.statTeal,
          HomeOpeningEntityType.profile: roles.statBlue,
          HomeOpeningEntityType.institution: roles.statGreen,
          HomeOpeningEntityType.event: roles.statCoral,
          HomeOpeningEntityType.exhibition: roles.exhibition,
          HomeOpeningEntityType.collection: roles.statAmber,
          HomeOpeningEntityType.post: roles.statBlue,
        };
        for (final type in HomeOpeningEntityType.values) {
          expect(
            KubusEntitySemantics.accentFor(
              KubusEntitySemantics.fromHomeOpening(type),
              roles,
            ),
            expected[type],
            reason: type.name,
          );
        }
      });
    }

    testWidgets('of() resolves via BuildContext theme extension',
        (tester) async {
      late Color resolved;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light().copyWith(
            extensions: const [KubusColorRoles.light],
          ),
          home: Builder(
            builder: (context) {
              resolved =
                  KubusEntitySemantics.of(context, KubusEntityKind.artwork);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(resolved, KubusColorRoles.light.statTeal);
    });
  });
}
