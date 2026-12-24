import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../features/map/nearby/public_programme_flags.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../models/public_venue_projection.dart';
import '../../../services/backend_api_service.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/common/programme_cover_fallback.dart';
import '../../../widgets/common/programme_source_credit.dart';
import '../../../widgets/inline_loading.dart';

/// Public shows at this venue, independent of the paged events list.
class InstitutionExhibitions extends StatefulWidget {
  const InstitutionExhibitions({super.key, required this.institutionId});

  final String institutionId;

  @override
  State<InstitutionExhibitions> createState() => _InstitutionExhibitionsState();
}

class _InstitutionExhibitionsState extends State<InstitutionExhibitions> {
  Future<PublicVenueProjection?>? _venue;

  Future<PublicVenueProjection?> _load() => BackendApiService()
      .getPublicVenueProjection(widget.institutionId, throwOnFailure: true);

  @override
  void didUpdateWidget(InstitutionExhibitions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.institutionId != oldWidget.institutionId) _venue = null;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PublicVenueProjection?>(
        // Subscribe in the same frame the read starts, including on retry.
        future: _venue ??= _load(),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const InlineLoading(expand: false);
          }
          final l10n = AppLocalizations.of(context)!;
          final type = KubusFamilyType.of(context);
          if (snapshot.hasError) {
            return Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: KubusSpace.s8,
              children: [
                Text(l10n.mapExhibitionsUnavailableToast, style: type.small),
                TextButton(
                  onPressed: () => setState(() {
                    _venue = null;
                  }),
                  child: Text(l10n.commonRetry),
                ),
              ],
            );
          }
          final venue = snapshot.data;
          if (venue == null || venue.institutionId != widget.institutionId) {
            return const SizedBox.shrink();
          }
          final now = DateTime.now();
          final shows =
              venue.items.where((item) => _isListed(item, now)).toList();
          if (shows.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(l10n.institutionHubTabExhibitions,
                    style: type.heading),
              ),
              for (final show in shows) ...[
                const SizedBox(height: KubusSpace.s13),
                _ShowRow(show),
                ProgrammeSourceCredit(credit: show.sourceAttribution),
              ],
              const SizedBox(height: KubusSpace.s21),
            ],
          );
        },
      );
}

bool _isListed(PublicVenueItemProjection item, DateTime now) {
  if (item.type != 'exhibition' ||
      !kProgrammeCountableStatuses.contains(item.scheduleStatus)) {
    return false;
  }
  final start = item.startsOn ?? item.startsAt;
  if (start == null) return false;
  final end = item.endsOn ?? item.endsAt ?? start;
  if (end.isBefore(start)) return false;
  // An official closing day includes the whole day in the venue's time zone.
  if (item.endsOn != null || (item.endsAt == null && item.startsOn != null)) {
    final zone = EventScheduleTime.location(item.timeZone);
    final today = zone == null ? now : tz.TZDateTime.from(now, zone);
    return !end.isBefore(DateTime.utc(today.year, today.month, today.day));
  }
  return !end.isBefore(now);
}

class _ShowRow extends StatelessWidget {
  const _ShowRow(this.show);

  final PublicVenueItemProjection show;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final dates = MaterialLocalizations.of(context);
    final start = show.startsOn ??
        EventScheduleTime.wall(show.startsAt, timeZone: show.timeZone)!;
    final end = show.endsOn ??
        EventScheduleTime.wall(show.endsAt, timeZone: show.timeZone);
    final range = [
      dates.formatShortDate(start),
      if (end != null && !DateUtils.isSameDay(start, end))
        dates.formatShortDate(end),
    ].join(' – ');
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => CreatorShellNavigation.openExhibitionDetailWorkspace(
          context,
          exhibitionId: show.id,
          titleOverride: show.title,
        ),
        child: Row(children: [
          SizedBox.square(
            dimension: KubusSpace.s55,
            child: ProgrammeCoverFallback(
              kind: ProgrammeCoverKind.exhibition,
              recordId: show.id,
            ),
          ),
          const SizedBox(width: KubusSpace.s13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(show.title, style: type.rowTitle),
                Text(range, style: type.small),
              ],
            ),
          ),
          const SizedBox(width: KubusSpace.s8),
          const KubusIcon.arrow(AxisDirection.right, size: 20),
        ]),
      ),
    );
  }
}
