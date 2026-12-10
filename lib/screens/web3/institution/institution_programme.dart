import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../l10n/app_localizations.dart';
import '../../../models/event.dart';
import '../../../services/backend_api_service.dart';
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
  final _events = <String, KubusEvent>{};
  bool _available = true;
  bool _loading = true;
  bool _failed = false;
  int? _nextOffset;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int offset) async {
    try {
      final page = await BackendApiService().listInstitutionProgramme(
        widget.institutionId,
        offset: offset,
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (page == null) {
          _available = false;
          _events.clear();
          return;
        }
        for (final event in page.events) {
          _events[event.id] = event;
        }
        _nextOffset = page.nextOffset;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _requestNext() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _load(_nextOffset ?? 0);
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();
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
          for (final event in _events.values)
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
                              if ((event.status ?? '').trim().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: KubusSpacing.xs,
                                  ),
                                  child: Text(
                                    _statusLabel(l10n, event.status),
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
          if (_loading)
            const InlineLoading(expand: false)
          else if (_failed)
            TextButton(onPressed: _requestNext, child: Text(l10n.commonRetry))
          else if (_nextOffset != null)
            TextButton(
              onPressed: _requestNext,
              child: Text(l10n.savedItemsLoadMoreButton),
            )
          else if (_events.isEmpty)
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

  String _statusLabel(AppLocalizations l10n, String? status) {
    switch ((status ?? '').trim().toLowerCase()) {
      case 'published':
        return l10n.commonPublished;
      case 'draft':
        return l10n.commonDraft;
      default:
        return status!.trim();
    }
  }
}
