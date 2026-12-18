import 'package:flutter/material.dart';

import '../../../config/config.dart';
import '../../../features/map/nearby/public_programme_flags.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/public_venue_projection.dart';
import '../../../screens/events/event_detail_screen.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../common/programme_source_credit.dart';

/// What the programme control says about the venue, as its accessible name.
///
/// A person who cannot see the flags on the map hears what they stand for:
/// "On now: 1 exhibition, 2 events", counted the way the flags are (what is
/// happening at [now], in the flags' own order, exhibitions first). A venue
/// with nothing on right now has no flag, so it says what its programme holds
/// instead: "2 events".
String venueProgrammeSummary(
  AppLocalizations l10n,
  PublicVenueProjection venue, {
  DateTime? now,
}) {
  String describe(int exhibitions, int events) => <String>[
        if (exhibitions > 0) l10n.venueProgrammeExhibitionsCount(exhibitions),
        if (events > 0) l10n.venueProgrammeEventsCount(events),
      ].join(', ');

  final onNow = programmeFlagsByVenueMarker(
    <PublicVenueProjection>[venue],
    now: now,
    includeEvents: AppConfig.isFeatureEnabled('events'),
    includeExhibitions: AppConfig.isFeatureEnabled('exhibitions'),
  )[venue.markerId];
  if (onNow != null && !onNow.isEmpty) {
    return l10n.venueProgrammeOnNow(describe(onNow.exhibitions, onNow.events));
  }
  final exhibitions =
      venue.items.where((item) => item.type == 'exhibition').length;
  return describe(exhibitions, venue.items.length - exhibitions);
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
