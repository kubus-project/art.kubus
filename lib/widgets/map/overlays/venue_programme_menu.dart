import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/public_venue_projection.dart';
import '../../../screens/events/event_detail_screen.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../common/programme_source_credit.dart';

/// "1 exhibition, 2 events": what the venue's flags on the map stand for, in
/// the flags' own order (exhibitions first). It is the accessible name of the
/// programme control, so a person who cannot see the flags hears the same.
String venueProgrammeSummary(
  AppLocalizations l10n,
  PublicVenueProjection venue,
) {
  final exhibitions =
      venue.items.where((item) => item.type == 'exhibition').length;
  final events = venue.items.length - exhibitions;
  return <String>[
    if (exhibitions > 0) l10n.venueProgrammeExhibitionsCount(exhibitions),
    if (events > 0) l10n.venueProgrammeEventsCount(events),
  ].join(', ');
}

/// Opens the published programme for the particular institution pin the visitor selected.
class VenueProgrammeMenu extends StatefulWidget {
  const VenueProgrammeMenu({
    super.key,
    required this.institutionId,
    required this.markerId,
    this.load,
  });

  final String institutionId;
  final String markerId;
  final Future<PublicVenueProjection?> Function(String)? load;

  @override
  State<VenueProgrammeMenu> createState() => _VenueProgrammeMenuState();
}

class _VenueProgrammeMenuState extends State<VenueProgrammeMenu> {
  late Future<PublicVenueProjection?> _venue;

  @override
  void initState() {
    super.initState();
    _loadVenue();
  }

  @override
  void didUpdateWidget(VenueProgrammeMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.institutionId != oldWidget.institutionId ||
        widget.markerId != oldWidget.markerId) {
      _loadVenue();
    }
  }

  void _loadVenue() {
    final load = widget.load ?? BackendApiService().getPublicVenueProjection;
    _venue = load(widget.institutionId);
  }

  Future<void> _open(PublicVenueItemProjection item) async {
    if (item.type == 'exhibition') {
      await CreatorShellNavigation.openExhibitionDetailWorkspace(context,
          exhibitionId: item.id, titleOverride: item.title);
    } else {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => EventDetailScreen(eventId: item.id)));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicVenueProjection?>(
        future: _venue,
        builder: (context, snapshot) {
          final venue = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done ||
              venue == null ||
              venue.markerId != widget.markerId ||
              venue.institutionId != widget.institutionId ||
              venue.items.isEmpty) {
            return const SizedBox.shrink();
          }
          final l10n = AppLocalizations.of(context)!;
          return PopupMenuButton<PublicVenueItemProjection>(
            tooltip: '${l10n.institutionNotionProgramme} · '
                '${venueProgrammeSummary(l10n, venue)}',
            icon: const Icon(Icons.event_outlined),
            onSelected: _open,
            itemBuilder: (context) => [
              for (final item in venue.items)
                PopupMenuItem(
                  value: item,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                          '${item.type == 'exhibition' ? l10n.commonExhibition : l10n.commonEvent} · ${item.title}'),
                      ProgrammeSourceCredit(credit: item.sourceAttribution),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}
