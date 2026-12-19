import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../providers/events_provider.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/inline_loading.dart';
import '../../desktop/desktop_shell_scope.dart';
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
    if (programme?.state == ProgrammeLoadState.ready &&
        events.isEmpty &&
        programme?.nextOffset == null) {
      return const SizedBox.shrink();
    }
    void requestNext() => provider.loadInstitutionProgramme(institutionId,
        offset: programme?.nextOffset ?? 0);
    final l10n = AppLocalizations.of(context)!;
    final localeName = Localizations.localeOf(context).toString();
    final weekday = DateFormat.E(localeName);
    final monthDay = DateFormat.MMMd(localeName);
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.profileUpcomingEventsTitle,
            style: type.heading,
          ),
          const SizedBox(height: KubusSpace.s8),
          for (final event in events)
            Padding(
              padding: const EdgeInsets.only(bottom: KubusSpace.s8),
              child: Semantics(
                button: true,
                label: event.title,
                child: InkWell(
                  key: ValueKey('institution-programme-event-${event.id}'),
                  onTap: () {
                    final detail = EventDetailScreen(
                      eventId: event.id,
                      initialEvent: event,
                      programmePresentation: true,
                    );
                    if (!openInDesktopShell(context,
                        title: l10n.commonEvent, child: detail)) {
                      Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => detail));
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: KubusSpace.s8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 68,
                          child: switch (event.startSchedule
                              ?.forDisplay(event.scheduleLocation)) {
                            final date? => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    weekday.format(date),
                                    style: type.small,
                                  ),
                                  Text(
                                    monthDay.format(date),
                                    style: type.smallStrong,
                                  ),
                                ],
                              ),
                            null => const KubusIcon(KubusGlyph.event),
                          },
                        ),
                        const SizedBox(width: KubusSpace.s13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event.title,
                                style: type.rowTitle,
                              ),
                              if ((event.venue?.name ??
                                      event.locationName?.trim())
                                  case final location? when location.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: KubusSpace.s8,
                                  ),
                                  child: Text(
                                    location,
                                    style: type.small,
                                  ),
                                ),
                              if (l10n.eventScheduleStatus(
                                      event.scheduleStatus ?? '')
                                  case final label when label.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: KubusSpace.s8,
                                  ),
                                  child: Text(
                                    label,
                                    style: type.small,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const KubusIcon.arrow(AxisDirection.right, size: 20),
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
        ],
      ),
    );
  }
}
