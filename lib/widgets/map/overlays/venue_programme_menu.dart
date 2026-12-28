import 'package:flutter/material.dart';

import '../../../config/config.dart';
import '../../../features/map/nearby/public_programme_flags.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/public_venue_projection.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../common/kubus_icon.dart';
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
    this.lead,
    this.after,
  });

  /// Set when the control leads its row: its ink starts this far into its box.
  final double? lead;

  /// What follows in the same row, told whether this control is drawn.
  final Widget Function(bool shown)? after;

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
      await CreatorShellNavigation.openEventDetailWorkspace(
        context,
        eventId: item.id,
        titleOverride: item.title,
      );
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
            return widget.after?.call(false) ?? const SizedBox.shrink();
          }
          final l10n = AppLocalizations.of(context)!;
          const glyph = KubusGlyph.event;
          final lead = widget.lead;
          final dpr = MediaQuery.devicePixelRatioOf(context);
          // The drawing is centred in its box; leading a row it starts at
          // [VenueProgrammeMenu.lead] instead.
          final painter = KubusGlyphPainter(
              glyph: glyph, color: Colors.black, pixelRatio: dpr);
          final inset = painter.inkShift(const Size.square(24)).dx +
              painter.edge(glyph.ink.left, 24);
          // With a child instead of an icon the menu button has no button role.
          final menu = PopupMenuButton<PublicVenueItemProjection>(
            tooltip: '${l10n.institutionNotionProgramme} · '
                '${venueProgrammeSummary(l10n, venue)}',
            padding: EdgeInsets.zero,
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
            child: SizedBox.square(
              dimension: 48,
              child: Align(
                alignment:
                    lead == null ? Alignment.center : Alignment.centerLeft,
                child: Transform.translate(
                  offset: Offset(lead == null ? 0 : lead - inset, 0),
                  child: const KubusIcon(glyph, size: 24),
                ),
              ),
            ),
          );
          final button = Semantics(button: true, child: menu);
          final after = widget.after;
          if (after == null) return button;
          return Row(
              mainAxisSize: MainAxisSize.min, children: [button, after(true)]);
        },
      );
}
