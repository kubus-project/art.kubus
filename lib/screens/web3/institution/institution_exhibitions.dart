import 'package:flutter/material.dart';

import 'institution_programme.dart';

/// The shows part of the programme alone, independent of the paged events list.
class InstitutionExhibitions extends StatelessWidget {
  const InstitutionExhibitions({super.key, required this.institutionId});

  final String institutionId;

  @override
  Widget build(BuildContext context) =>
      VenueProgramme(institutionId: institutionId, events: false);
}
