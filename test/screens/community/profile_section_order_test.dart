import 'package:art_kubus/screens/community/profile_section_order.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the public profile puts statistics after identity and practice', () {
    expect(publicProfileSections, <ProfileSection>[
      ProfileSection.identity,
      ProfileSection.stats,
      ProfileSection.work,
      ProfileSection.publicArt,
      ProfileSection.activity,
      ProfileSection.recognition,
    ]);
    expect(publicProfileSections, isNot(contains(ProfileSection.ownerTools)));
  });
}
