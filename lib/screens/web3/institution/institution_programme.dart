import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../providers/events_provider.dart';
import '../../../utils/design_tokens.dart';
import '../../../widgets/inline_loading.dart';
import '../../events/event_detail_screen.dart';

class InstitutionProgramme extends StatefulWidget {
  const InstitutionProgramme({super.key, required this.institutionId});

  final String institutionId;

  @override
  State<InstitutionProgramme> createState() => _InstitutionProgrammeState();
}

class _InstitutionProgrammeState extends State<InstitutionProgramme> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(InstitutionProgramme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.institutionId != oldWidget.institutionId) _refresh();
  }

  void _refresh() {
    final id = widget.institutionId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.institutionId == id) {
        context.read<EventsProvider>().loadInstitutionProgramme(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final institutionId = widget.institutionId;
    final provider = context.watch<EventsProvider>();
    final programme = provider.institutionProgramme(institutionId);
    if (programme == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.institutionId == institutionId &&
            identical(context.read<EventsProvider>(), provider) &&
            provider.institutionProgramme(institutionId) == null) {
          provider.loadInstitutionProgramme(institutionId);
        }
      });
    }
    if (programme?.state == ProgrammeLoadState.unavailable) {
      return const SizedBox.shrink();
    }
    final events = programme?.events ?? const <KubusEvent>[];
    void requestNext() => provider.loadInstitutionProgramme(institutionId,
        offset: programme?.nextOffset ?? 0);
    final l10n = AppLocalizations.of(context)!;
    final localeName = Localizations.localeOf(context).toString();
    final weekday = DateFormat.E(localeName);
    final monthDay = DateFormat.MMMd(localeName);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.profileUpcomingEventsTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: KubusSpacing.sm),
          for (final event in events)
            Padding(
              padding: const EdgeInsets.only(bottom: KubusSpacing.xs),
              child: Semantics(
                button: true,
                label: event.title,
                child: InkWell(
                  key: ValueKey('institution-programme-event-${event.id}'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EventDetailScreen(
                        eventId: event.id,
                        initialEvent: event,
                        programmePresentation: true,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: KubusSpacing.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 68,
                          child: switch (_programmeDate(event)) {
                            final date? => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    weekday.format(date),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                  Text(
                                    monthDay.format(date),
                                    style:
                                        Theme.of(context).textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            null => Icon(
                                Icons.event_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                          },
                        ),
                        const SizedBox(width: KubusSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if ((event.venue?.name ??
                                      event.locationName?.trim())
                                  case final location? when location.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: KubusSpacing.xs,
                                  ),
                                  child: Text(
                                    location,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                              if (l10n.eventScheduleStatus(
                                      event.scheduleStatus ?? '')
                                  case final label when label.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: KubusSpacing.xs,
                                  ),
                                  child: Text(
                                    label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (programme == null ||
              programme.state == ProgrammeLoadState.loading)
            const InlineLoading(expand: false)
          else if (programme.state == ProgrammeLoadState.failed)
            TextButton(onPressed: requestNext, child: Text(l10n.commonRetry))
          else if (programme.nextOffset != null)
            TextButton(
              onPressed: requestNext,
              child: Text(l10n.savedItemsLoadMoreButton),
            )
          else if (events.isEmpty)
            Text(l10n.desktopInstitutionNoUpcomingEventsLabel),
        ],
      ),
    );
  }

  DateTime? _programmeDate(KubusEvent event) {
    final start = event.startsAt;
    if (start == null) return null;
    final zone = event.scheduleLocation;
    if (zone != null && start.isUtc) return tz.TZDateTime.from(start, zone);
    return start.toLocal();
  }
}
