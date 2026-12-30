import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../../config/config.dart';
import '../../../models/event.dart';
import '../../../models/exhibition.dart';
import '../../../providers/events_provider.dart';
import '../../../providers/exhibitions_provider.dart';
import '../../../providers/account_verification_provider.dart';
import '../../../providers/institution_provider.dart';
import '../../../services/backend_api_service.dart';
import '../../../services/account_identity.dart';
import '../../../utils/creator_shell_navigation.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/collaboration_panel.dart';
import '../../../widgets/common/kubus_family_brand.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/creator/creator_kit.dart'
    show CreatorDescriptionTextField;
import '../../../widgets/creator/creator_poap_section.dart'
    show CreatorPoapConfig, kPoapRarities, localizedPoapRarityLabel;
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/creator/flat/creator_frame.dart';
import '../../../widgets/creator/flat/creator_list_row.dart';
import '../../../widgets/creator/flat/creator_place_map.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/detail/poap_detail_card.dart';
import '../../../widgets/inline_loading.dart';
import '../../../widgets/verification/institution_verification_panel.dart'
    show showInstitutionPresenceRequestSheet;
import 'package:art_kubus/widgets/glass_components.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../desktop/desktop_shell.dart';
import '../../settings/settings_check.dart';

/// The event creator in four steps. After the first save it edits the event it
/// made (R56.3); coordinates are sent only from a chosen place (R56.2).
class EventCreator extends StatefulWidget implements KubusIslandAware {
  final KubusEvent? initialEvent;

  /// Set when the desktop shell hosts the creator.
  final bool embedded;

  /// Set when the creator stands in a tab of another page, which owns Back.
  final bool hosted;

  const EventCreator({
    super.key,
    this.initialEvent,
    this.embedded = false,
    this.hosted = false,
  });

  @override
  State<EventCreator> createState() => _EventCreatorState();
}

class _EventCreatorState extends State<EventCreator> {
  static const _currencies = <String>['EUR', 'USD', 'GBP', 'CHF'];

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();
  final _priceController = TextEditingController();
  final _capacityController = TextEditingController();
  final _linkController = TextEditingController();

  String? _institutionId;

  DateTime? _startDate;
  DateTime? _endDate;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  /// Null means the stored event does not say.
  String? _eventType = 'exhibition';
  String? _category = 'art';
  String _currency = 'EUR';
  bool _isFree = false;
  bool _isPublic = true;

  /// The place chosen on the map; null until the person taps it.
  LatLng? _pin;
  int _currentStep = 0;
  bool _submitting = false;
  KubusEvent? _createdEvent;

  /// The saved page stands instead of the form.
  bool _showSaved = false;
  bool _savedAsNew = false;
  bool _syncFailed = false;
  String? _problem;

  /// Counted up with each problem, so the foot comes into view.
  int _reveal = 0;

  String _formBaseline = '';
  String _relationBaseline = '';

  // Linked exhibitions state, persisted via the relation endpoint after the
  // event itself is saved.
  final List<Exhibition> _linkedExhibitions = <Exhibition>[];
  final Set<String> _removedExhibitionIds = <String>{};
  final Set<String> _initiallyLinkedExhibitionIds = <String>{};

  late final CreatorPoapConfig _poapConfig = CreatorPoapConfig();
  bool _poapPreviouslyConfigured = false;
  bool _remoteStateRequested = false;

  /// The event this form writes to: the one it made, or the one it was opened
  /// with.
  KubusEvent? get _editing => _createdEvent ?? widget.initialEvent;
  bool get _isEditing => _editing != null;

  /// The clock the form shows for a stored time, the same one its page shows.
  static DateTime? _clockOf(KubusEvent event, bool start) =>
      start ? event.startWall : event.endWall;

  /// The instant a clock of this form names, so that its page shows that clock
  /// again. In a zone unknown here the page shows the stored value as written.
  static DateTime? _instantOf(
      EventScheduleTime? clock, KubusEvent? event, bool start) {
    if (clock == null || event == null || !event.hasUnknownZone) {
      return clock?.instantIn(event?.scheduleLocation);
    }
    final written = [event.startsAtRaw, event.endsAtRaw];
    return clock.instantBesideStated(
        (start ? written : written.reversed).nonNulls.firstOrNull);
  }

  bool _isUnchanged(bool start) {
    final initial = _editing;
    if (initial == null) return false;
    final original = _clockOf(initial, start);
    final hasTime = start ? initial.startsAtHasTime : initial.endsAtHasTime;
    final time =
        original != null && hasTime ? TimeOfDay.fromDateTime(original) : null;
    return DateUtils.isSameDay(start ? _startDate : _endDate, original) &&
        (start ? _startTime : _endTime) == time;
  }

  /// The stored side is a day without a time, so a day is all it asks for.
  bool _isCivilDay(bool start) {
    final stored = _editing;
    if (stored == null) return false;
    return (start ? stored.startSchedule : stored.endSchedule) != null &&
        !(start ? stored.startsAtHasTime : stored.endsAtHasTime);
  }

  /// The server takes an event without an end, but cannot remove one.
  bool get _mayHaveNoEnd => _editing?.endSchedule == null;

  /// What still has to be chosen, by name; nothing is filled in unseen.
  String? _missingSchedule(AppLocalizations l10n) {
    for (final start in [true, false]) {
      if (_isUnchanged(start)) continue;
      final date = start ? _startDate : _endDate;
      final time = start ? _startTime : _endTime;
      if (!start && date == null && time == null && _mayHaveNoEnd) continue;
      if (date == null) {
        return start
            ? l10n.eventCreatorStartDateMissing
            : l10n.eventCreatorEndDateMissing;
      }
      if (time == null && !_isCivilDay(start)) {
        return start
            ? l10n.eventCreatorStartTimeMissing
            : l10n.eventCreatorEndTimeMissing;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEvent;
    if (initial != null) _fill(initial);
    _formBaseline = _formSnapshot();
    _relationBaseline = _relationSnapshot();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadRemoteCreatorState();
    });
  }

  void _fill(KubusEvent event) {
    _titleController.text = event.title;
    _descriptionController.text = event.description ?? '';
    _locationController.text = event.locationName ?? '';
    final start = _clockOf(event, true);
    final end = _clockOf(event, false);
    _startDate = start;
    _endDate = end;
    _startTime = start != null && event.startsAtHasTime
        ? TimeOfDay.fromDateTime(start)
        : null;
    _endTime =
        end != null && event.endsAtHasTime ? TimeOfDay.fromDateTime(end) : null;
    _isPublic = event.isPublished;
    _eventType = event.eventType;
    _category = event.category;
    _capacityController.text = event.capacity?.toString() ?? '';
    _priceController.text = _localPrice(_amountText(event.priceAmount));
    _currency = event.priceCurrency ?? 'EUR';
    _isFree = event.isFree == true;
    _linkController.text = event.registrationUrl ?? '';
    _pin = null;
  }

  static String _amountText(double? amount) {
    if (amount == null) return '';
    return amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
  }

  /// The decimal mark of the reader's language; prices are read and typed
  /// with it.
  String _decimalMark = '.';

  String _localPrice(String text) =>
      text.replaceAll(RegExp('[.,]'), _decimalMark);

  String _formSnapshot() => jsonEncode(<Object?>[
        _titleController.text,
        _descriptionController.text,
        _locationController.text,
        // The mark is how the price is written, not a change of it.
        _priceController.text.replaceAll(',', '.'),
        _capacityController.text,
        _linkController.text,
        '$_startDate',
        '$_endDate',
        '$_startTime',
        '$_endTime',
        _eventType,
        _category,
        _currency,
        _isFree,
        _isPublic,
        '$_pin',
      ]);

  String _relationSnapshot() => jsonEncode(<Object?>[
        _linkedExhibitions.map((e) => e.id).toList(),
        _poapConfig.enabled,
        _poapConfig.titleController.text,
        _poapConfig.descriptionController.text,
        _poapConfig.rewardController.text,
        _poapConfig.rarity,
        _poapConfig.proofType,
        _poapConfig.iconUrl,
        _poapConfig.iconBytes?.length,
      ]);

  bool get _dirty =>
      // A badge or exhibition link that did not save lives only here.
      (!_showSaved || _syncFailed) &&
      (_formSnapshot() != _formBaseline ||
          _relationSnapshot() != _relationBaseline);

  /// When editing, hydrate linked exhibitions and the POAP config from the
  /// backend. Failures stay local — the editor remains usable.
  Future<void> _loadRemoteCreatorState() async {
    if (_remoteStateRequested) return;
    _remoteStateRequested = true;
    final initial = widget.initialEvent;
    if (initial == null) return;
    final eventsProvider = context.read<EventsProvider>();

    try {
      final linked =
          await eventsProvider.loadEventExhibitions(initial.id, refresh: true);
      if (!mounted) return;
      final clean = _relationSnapshot() == _relationBaseline;
      setState(() {
        _linkedExhibitions
          ..clear()
          ..addAll(linked);
        _initiallyLinkedExhibitionIds
          ..clear()
          ..addAll(linked.map((e) => e.id));
        if (clean) _relationBaseline = _relationSnapshot();
      });
    } catch (e) {
      debugPrint('EventCreator: linked exhibitions load failed: $e');
    }

    try {
      final poap = await eventsProvider.fetchEventPoap(initial.id, force: true);
      // An answer without a badge (no id, no title) is "none configured".
      if (!mounted ||
          poap == null ||
          (poap.poap.id.isEmpty && poap.poap.title.trim().isEmpty)) {
        return;
      }
      final clean = _relationSnapshot() == _relationBaseline;
      setState(() {
        _poapPreviouslyConfigured = true;
        _poapConfig
          ..enabled = true
          ..rarity = poap.poap.rarity.trim().isNotEmpty
              ? poap.poap.rarity.trim().toLowerCase()
              : 'common'
          ..iconUrl = poap.poap.iconUrl;
        if (!kPoapRarities.contains(_poapConfig.rarity)) {
          _poapConfig.rarity = 'common';
        }
        _poapConfig.titleController.text = poap.poap.title;
        _poapConfig.descriptionController.text = poap.poap.description ?? '';
        _poapConfig.rewardController.text =
            poap.poap.rewardKub8 > 0 ? poap.poap.rewardKub8.toString() : '';
        if ((poap.poap.proofType ?? poap.proofType ?? '') == 'scan_proof') {
          _poapConfig.proofType = 'scan_proof';
        }
        if (clean) _relationBaseline = _relationSnapshot();
      });
    } catch (e) {
      // 404 simply means no POAP is configured yet.
      debugPrint('EventCreator: POAP load failed: $e');
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mark = NumberFormat.decimalPattern(
            Localizations.localeOf(context).toLanguageTag())
        .symbols
        .DECIMAL_SEP;
    if (mark != _decimalMark) {
      _decimalMark = mark;
      _priceController.text = _localPrice(_priceController.text);
    }
    if (_institutionId != null && _institutionId!.isNotEmpty) return;
    // Use the current membership as the location context. The event API does
    // not persist an institution-event relation.
    final membership =
        context.read<AccountVerificationProvider>().selectedMembership;
    if (membership != null) _institutionId = membership.institutionId;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _priceController.dispose();
    _capacityController.dispose();
    _linkController.dispose();
    _poapConfig.dispose();
    super.dispose();
  }

  Future<void> _pickPoapIcon() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = picked?.files.single;
      final bytes = file?.bytes;
      final name = (file?.name ?? '').trim();

      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) return;

      setState(() {
        _poapConfig.iconBytes = bytes;
        _poapConfig.iconFileName = name.isNotEmpty ? name : 'poap_icon.png';
      });
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _showLinkExhibitionDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final exhibitionsProvider = context.read<ExhibitionsProvider>();

    try {
      await exhibitionsProvider.loadExhibitions(mine: true, refresh: true);
    } catch (_) {
      // Provider reports its own errors.
    }
    if (!mounted) return;

    final selectedIds = _linkedExhibitions.map((e) => e.id).toSet();
    final candidates = exhibitionsProvider.myExhibitions
        .where((e) => !selectedIds.contains(e.id))
        .toList();

    if (candidates.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.eventCreatorNoExhibitionsToLink)),
      );
      return;
    }

    final picked = <String>{};
    final confirmed = await showKubusDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocalState) => KubusAlertDialog(
          title: Text(l10n.selectExhibitionsDialogTitle),
          content: SizedBox(
            width: 520,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: candidates.length,
              itemBuilder: (context, index) {
                final exhibition = candidates[index];
                return SettingsCheck(
                  title: exhibition.title,
                  value: picked.contains(exhibition.id),
                  onChanged: (v) => setLocalState(() {
                    v
                        ? picked.add(exhibition.id)
                        : picked.remove(exhibition.id);
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.commonCancel),
            ),
            TextButton(
              onPressed: picked.isEmpty
                  ? null
                  : () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.commonLink),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || picked.isEmpty || !mounted) return;

    setState(() {
      for (final id in picked) {
        final exhibition = candidates.firstWhere((e) => e.id == id);
        _linkedExhibitions.add(exhibition);
        _removedExhibitionIds.remove(id);
      }
    });
  }

  void _removeLinkedExhibition(Exhibition exhibition) {
    setState(() {
      _linkedExhibitions.removeWhere((e) => e.id == exhibition.id);
      if (_initiallyLinkedExhibitionIds.contains(exhibition.id)) {
        _removedExhibitionIds.add(exhibition.id);
      }
    });
  }

  /// Syncs exhibition links and the POAP badge after the event save
  /// succeeded. Returns true when everything synced; the caller surfaces a
  /// secondary warning otherwise without failing the main save.
  Future<bool> _syncRelationsAndPoap(
    KubusEvent saved,
    int accountEpoch,
  ) async {
    final eventsProvider = context.read<EventsProvider>();
    // Leaving the page stops nothing: what was saved is finished. Only another
    // account does.
    bool accountIsCurrent() => AccountIdentity.accountEpoch == accountEpoch;
    var allSynced = true;

    final toAdd = _linkedExhibitions
        .where((e) => !_initiallyLinkedExhibitionIds.contains(e.id))
        .map((e) => e.id)
        .toList();
    if (toAdd.isNotEmpty) {
      if (!accountIsCurrent()) return true;
      try {
        await eventsProvider.linkEventExhibitions(saved.id, toAdd);
        if (!accountIsCurrent()) return true;
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('EventCreator: link exhibitions sync failed: $e');
        allSynced = false;
      }
    }

    for (final exhibitionId in _removedExhibitionIds) {
      if (!accountIsCurrent()) return true;
      try {
        await eventsProvider.unlinkEventExhibition(saved.id, exhibitionId);
        if (!accountIsCurrent()) return true;
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('EventCreator: unlink exhibition sync failed: $e');
        allSynced = false;
      }
    }

    if (_poapConfig.enabled || _poapPreviouslyConfigured) {
      try {
        String? uploadedIconUrl;
        if (_poapConfig.iconBytes != null) {
          if (!accountIsCurrent()) return true;
          final result = await BackendApiService().uploadFile(
            fileBytes: _poapConfig.iconBytes!,
            fileName: _poapConfig.iconFileName ?? 'poap_icon.png',
            fileType: 'image',
            metadata: const <String, String>{'folder': 'events/poap'},
          );
          if (!accountIsCurrent()) return true;
          final url = result['uploadedUrl']?.toString();
          if (url != null && url.trim().isNotEmpty) {
            uploadedIconUrl = url.trim();
          }
        }
        if (!accountIsCurrent()) return true;
        await eventsProvider.upsertEventPoap(
          saved.id,
          _poapConfig.toPayload(uploadedIconUrl: uploadedIconUrl),
        );
        if (!accountIsCurrent()) return true;
        _poapPreviouslyConfigured = _poapConfig.enabled;
        // The icon is up; a second save does not upload it again.
        if (uploadedIconUrl != null) {
          _poapConfig
            ..iconUrl = uploadedIconUrl
            ..iconBytes = null
            ..iconFileName = null;
        }
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('EventCreator: POAP sync failed: $e');
        allSynced = false;
      }
    }

    // What is stored now is the starting point of the next save.
    if (allSynced) {
      _initiallyLinkedExhibitionIds
        ..clear()
        ..addAll(_linkedExhibitions.map((e) => e.id));
      _removedExhibitionIds.clear();
    }

    return allSynced;
  }

  // ---------------------------------------------------------------------------
  // Steps and saving
  // ---------------------------------------------------------------------------

  /// Shows [step] and says why it could not be passed.
  void _stop(int step, String problem) {
    setState(() {
      _currentStep = step;
      _problem = problem;
      _reveal++;
    });
  }

  void _goTo(int step) => setState(() {
        _currentStep = step;
        _problem = null;
      });

  void _next() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_currentStep == 1) {
      final missing = _missingSchedule(AppLocalizations.of(context)!);
      if (missing != null) {
        _stop(1, missing);
        return;
      }
    }
    _goTo(_currentStep + 1);
  }

  Map<String, String>? _scheduleChanges(AppLocalizations l10n) {
    Map<String, String>? invalid(String message) {
      _stop(1, message);
      return null;
    }

    final missing = _missingSchedule(l10n);
    if (missing != null) return invalid(missing);
    final initial = _editing;
    final updates = <String, String>{};
    final clocks = <DateTime?>[];
    var hasCivilDay = false;
    for (final start in [true, false]) {
      final original = start ? initial?.startSchedule : initial?.endSchedule;
      final date = start ? _startDate : _endDate;
      final time = start ? _startTime : _endTime;
      final key = start ? 'startsAt' : 'endsAt';
      // Leave untouched source fields out of PUT: seconds, offsets, civil
      // dates, unresolved times and missing ends are all meaningful.
      if (_isUnchanged(start)) {
        final civilDay = _isCivilDay(start);
        hasCivilDay |= civilDay;
        clocks.add(
            civilDay ? original?.value : _instantOf(original, initial, start));
        continue;
      }
      // Only an end may be left out, and only where none is stored.
      if (date == null) {
        clocks.add(null);
        continue;
      }
      if (time == null) {
        hasCivilDay = true;
        final day = DateTime.utc(date.year, date.month, date.day);
        updates[key] = day.toIso8601String().split('T').first;
        clocks.add(day);
        continue;
      }
      // What was chosen is a clock; what is sent is the instant it names, so
      // that every page shows that clock again.
      final instant = _instantOf(
          EventScheduleTime.civil(date, hour: time.hour, minute: time.minute),
          initial,
          start);
      if (instant == null) {
        return invalid(l10n.eventCreatorUnresolvedVenueTime);
      }
      clocks.add(instant);
      updates[key] = instant.toIso8601String();
    }
    final start = clocks.first;
    final end = clocks.last;
    if (updates.isNotEmpty && start != null && end != null) {
      if (hasCivilDay) {
        final startDay =
            DateTime.utc(_startDate!.year, _startDate!.month, _startDate!.day);
        final endDay =
            DateTime.utc(_endDate!.year, _endDate!.month, _endDate!.day);
        if (endDay.isBefore(startDay)) {
          return invalid(l10n.eventCreatorEndTimeAfterStartToast);
        }
      } else if (!end.isAfter(start)) {
        return invalid(l10n.eventCreatorEndTimeAfterStartToast);
      }
    }
    return updates;
  }

  num? get _amount {
    final text = _priceController.text.trim().replaceAll(',', '.');
    return text.isEmpty ? null : num.tryParse(text);
  }

  String? _capacityError(AppLocalizations l10n, String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final number = int.tryParse(text);
    return number == null || number < 1 || number > 2147483647
        ? l10n.eventCreatorCapacityInvalid
        : null;
  }

  String? _priceError(AppLocalizations l10n, String? value) {
    final text = (value ?? '').trim().replaceAll(',', '.');
    if (_isFree || text.isEmpty) return null;
    return RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(text)
        ? null
        : l10n.eventCreatorPriceInvalid;
  }

  String? _linkError(AppLocalizations l10n, String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    final uri = Uri.tryParse(text);
    return uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            text.contains(RegExp(r'\s'))
        ? l10n.eventCreatorLinkInvalid
        : null;
  }

  /// The stored facts to write. A new event sends what is known; an edit sends
  /// only what changed, and null clears it.
  Map<String, Object?> _details() {
    final stored = _editing;
    final capacity = int.tryParse(_capacityController.text.trim());
    final link = _linkController.text.trim();
    final amount = _isFree ? null : _amount;
    final details = <String, Object?>{};
    void put(String key, Object? value, Object? before) {
      if (stored == null ? value != null : value != before) {
        details[key] = value;
      }
    }

    put('eventType', _eventType, stored?.eventType);
    put('category', _category, stored?.category);
    put('capacity', capacity, stored?.capacity);
    put('registrationUrl', link.isEmpty ? null : link, stored?.registrationUrl);

    final storedFree = stored?.isFree == true;
    final storedAmount = storedFree ? null : stored?.priceAmount;
    final priceChanged = _isFree != storedFree ||
        amount?.toDouble() != storedAmount ||
        (amount != null && _currency != stored?.priceCurrency);
    if (!priceChanged) return details;
    if (_isFree) {
      details['isFree'] = true;
      if (stored != null) details['priceAmount'] = null;
    } else if (amount != null) {
      details['priceAmount'] = amount;
      details['priceCurrency'] = _currency;
      // An amount of zero is not the same statement as free entry.
      if (amount > 0) {
        details['isFree'] = false;
      } else if (stored != null) {
        details['isFree'] = null;
      }
    } else if (stored != null) {
      details['priceAmount'] = null;
      details['isFree'] = null;
    }
    return details;
  }

  /// The server's refusal in the reader's words; its own text is never shown.
  String _refusal(AppLocalizations l10n, BackendApiRequestException error) {
    String? code;
    try {
      final body = jsonDecode(error.body ?? '');
      if (body is Map) code = body['code']?.toString();
    } catch (_) {}
    return switch (code) {
      'EVENT_REGISTRATION_URL_INVALID' => l10n.eventCreatorLinkInvalid,
      'EVENT_CAPACITY_INVALID' => l10n.eventCreatorCapacityInvalid,
      'EVENT_PRICE_INVALID' => l10n.eventCreatorPriceInvalid,
      _ => switch (error.statusCode) {
          401 => l10n.eventCreatorSaveSignedOut,
          403 => l10n.eventCreatorSaveNotAllowed,
          _ => l10n.eventCreatorSaveFailedToast,
        },
    };
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (_submitting) return;
    // The step list can jump past "Next", so every rule is read again here.
    if (_titleController.text.trim().isEmpty ||
        _descriptionController.text.trim().isEmpty ||
        _descriptionController.text.length >
            CreatorDescriptionTextField.maxDescriptionLength) {
      _goTo(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _formKey.currentState?.validate();
      });
      return;
    }
    final target = _editing;
    for (final (step, problem) in [
      (2, _capacityError(l10n, _capacityController.text)),
      (2, _priceError(l10n, _priceController.text)),
      (2, _linkError(l10n, _linkController.text)),
      (
        2,
        _poapConfig.enabled && !_poapConfig.hasTitle
            ? l10n.creatorPoapTitleRequired
            : null
      ),
    ]) {
      if (problem != null) {
        _stop(step, problem);
        return;
      }
    }

    // A new event takes its place on the map from a chosen place.
    double? lat = _pin?.latitude;
    double? lng = _pin?.longitude;
    if (target == null) {
      final institutionId =
          (_institutionId != null && _institutionId!.isNotEmpty)
              ? _institutionId!
              : context
                  .read<AccountVerificationProvider>()
                  .selectedMembership
                  ?.institutionId;
      if (institutionId == null || institutionId.isEmpty) {
        _stop(
          0,
          context.read<AccountVerificationProvider>().isReady
              ? l10n.eventCreatorNoInstitutionAvailableToast
              : l10n.creatorInstitutionsReadFailed,
        );
        return;
      }
      final institution =
          context.read<InstitutionProvider>().getInstitutionById(institutionId);
      if (institution == null) {
        _stop(0, l10n.eventCreatorSelectedInstitutionNotFoundToast);
        return;
      }
      if (_locationController.text.trim().isEmpty) {
        _stop(1, l10n.eventCreatorLocationRequiredError);
        return;
      }
      lat ??= institution.latitude;
      lng ??= institution.longitude;
    }

    final schedule = _scheduleChanges(l10n);
    if (schedule == null) return;

    final eventsProvider = context.read<EventsProvider>();
    final payload = <String, dynamic>{
      'title': _titleController.text.trim(),
      'description': _descriptionController.text.trim(),
      ...schedule,
      'locationName': _locationController.text.trim(),
      'status': _isPublic ? 'published' : 'draft',
      if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
      ..._details(),
    };

    setState(() {
      _submitting = true;
      _problem = null;
    });
    final accountEpoch = AccountIdentity.accountEpoch;
    try {
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      final saved = target != null
          ? await eventsProvider.updateEvent(target.id, payload)
          : await eventsProvider.createEvent(payload);
      if (AccountIdentity.accountEpoch != accountEpoch) return;

      if (saved == null) {
        throw const BackendApiRequestException(
          statusCode: 500,
          path: '/api/events',
          body: 'Event save returned no event.',
        );
      }

      if (!mounted) return;
      // From here the form edits this event.
      setState(() {
        _createdEvent = saved;
        _savedAsNew = target == null;
        _fill(saved);
        _formBaseline = _formSnapshot();
      });

      // The event itself is saved; linked exhibitions and POAP sync are
      // secondary. A sync failure shows a warning but never turns the save
      // into a failure.
      final relationsSynced = await _syncRelationsAndPoap(saved, accountEpoch);
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (!mounted) return;
      setState(() {
        _syncFailed = !relationsSynced;
        if (relationsSynced) _relationBaseline = _relationSnapshot();
        _showSaved = true;
      });
    } catch (e) {
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (kDebugMode) {
        debugPrint('EventCreator: Failed to save event: $e');
      }
      if (!mounted) return;
      setState(() {
        _problem = e is BackendApiRequestException
            ? _refusal(l10n, e)
            : l10n.eventCreatorSaveFailedToast;
        _reveal++;
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _createAnother() async {
    if (_syncFailed) {
      final leave = CreatorUnsavedGuard.confirmLeave(ModalRoute.of(context));
      if (leave != null && !await leave) return;
    }
    if (mounted) _resetForm();
  }

  void _resetForm() {
    setState(() {
      _currentStep = 0;
      _titleController.clear();
      _descriptionController.clear();
      _locationController.clear();
      _priceController.clear();
      _capacityController.clear();
      _linkController.clear();
      _startDate = null;
      _endDate = null;
      _startTime = null;
      _endTime = null;
      _eventType = 'exhibition';
      _category = 'art';
      _currency = 'EUR';
      _isFree = false;
      _isPublic = true;
      _pin = null;
      _createdEvent = null;
      _showSaved = false;
      _syncFailed = false;
      _problem = null;
      _linkedExhibitions.clear();
      _removedExhibitionIds.clear();
      _initiallyLinkedExhibitionIds.clear();
      _poapConfig
        ..enabled = false
        ..rarity = 'common'
        ..proofType = 'marker_attendance'
        ..iconBytes = null
        ..iconFileName = null
        ..iconUrl = null;
      _poapConfig.titleController.clear();
      _poapConfig.descriptionController.clear();
      _poapConfig.rewardController.clear();
      _poapPreviouslyConfigured = false;
      _formBaseline = _formSnapshot();
      _relationBaseline = _relationSnapshot();
    });
  }

  Future<void> _selectDate(bool isStart) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected =
        DateUtils.dateOnly((isStart ? _startDate : _endDate) ?? today);
    final limit = today.add(const Duration(days: 365));
    final date = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: selected.isBefore(today) ? selected : today,
      lastDate: selected.isAfter(limit) ? selected : limit,
    );
    if (date != null) {
      setState(() {
        if (isStart) {
          _startDate = date;
        } else {
          _endDate = date;
        }
      });
    }
  }

  Future<void> _selectTime(bool isStart) async {
    final time = await showTimePicker(
      context: context,
      initialTime: (isStart ? _startTime : _endTime) ?? TimeOfDay.now(),
    );
    if (time != null) {
      setState(() {
        if (isStart) {
          _startTime = time;
        } else {
          _endTime = time;
        }
      });
    }
  }

  List<String> _eventTypeOptions() => const <String>[
        'exhibition',
        'workshop',
        'talk',
        'performance',
        'conference',
        'gallery_opening',
        'auction',
      ];

  List<String> _categoryOptions() => const <String>[
        'art',
        'digital_art',
        'photography',
        'sculpture',
        'mixed_media',
        'installation',
      ];

  String _eventTypeLabel(String code, AppLocalizations l10n) {
    switch (code) {
      case 'workshop':
        return l10n.eventCreatorEventTypeWorkshop;
      case 'talk':
        return l10n.eventCreatorEventTypeTalk;
      case 'performance':
        return l10n.eventCreatorEventTypePerformance;
      case 'conference':
        return l10n.eventCreatorEventTypeConference;
      case 'gallery_opening':
        return l10n.eventCreatorEventTypeGalleryOpening;
      case 'auction':
        return l10n.eventCreatorEventTypeAuction;
      case 'exhibition':
      default:
        return l10n.eventCreatorEventTypeExhibition;
    }
  }

  String _categoryLabel(String code, AppLocalizations l10n) {
    switch (code) {
      case 'digital_art':
        return l10n.eventCreatorCategoryDigitalArt;
      case 'photography':
        return l10n.eventCreatorCategoryPhotography;
      case 'sculpture':
        return l10n.eventCreatorCategorySculpture;
      case 'mixed_media':
        return l10n.eventCreatorCategoryMixedMedia;
      case 'installation':
        return l10n.eventCreatorCategoryInstallation;
      case 'art':
      default:
        return l10n.eventCreatorCategoryArt;
    }
  }

  void _showHelp() {
    final l10n = AppLocalizations.of(context)!;
    showKubusDialog<void>(
      context: context,
      builder: (dialogContext) => KubusAlertDialog(
        size: KubusDialogSize.compact,
        title: Text(l10n.eventCreatorHelpTitle),
        content: Text(l10n.eventCreatorHelpBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.commonGotIt),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Step 1: basics
  // ---------------------------------------------------------------------------

  List<Widget> _basics(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    final memberIds = context
        .watch<AccountVerificationProvider>()
        .memberships
        .map((membership) => membership.institutionId)
        .toSet();
    final institutions = context
        .watch<InstitutionProvider>()
        .institutions
        .where((institution) => memberIds.contains(institution.id))
        .toList(growable: false);
    final chosen =
        institutions.where((institution) => institution.id == _institutionId);
    final selected = chosen.isNotEmpty
        ? chosen.first
        : (institutions.isNotEmpty ? institutions.first : null);
    if (!_isEditing && selected != null && _institutionId != selected.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _institutionId = selected.id);
      });
    }
    const gap = SizedBox(height: KubusSpace.s21);
    return [
      // Only memberships offer a location context; the event itself is not
      // linked to the institution. A stored event keeps its pin, so an edit
      // offers none of this; the pin is moved on the map in step 2.
      if (_isEditing)
        const SizedBox.shrink()
      else if (selected == null)
        ..._noInstitution(l10n, memberIds.isEmpty)
      else ...[
        CreatorChoice<String>(
          label: l10n.eventCreatorInstitutionLabel,
          options: [for (final i in institutions) (i.id, i.name)],
          selected: selected.id,
          onSelected: _submitting
              ? null
              : (value) => setState(() => _institutionId = value),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.eventCreatorReadyInstitutionComplete(selected.name),
          style: type.small,
        ),
      ],
      if (!_isEditing) gap,
      CreatorTextBox(
        label: l10n.eventCreatorTitleLabel,
        hint: l10n.eventCreatorTitleHint,
        controller: _titleController,
        maxLength: 255,
        enabled: !_submitting,
        onChanged: (_) => setState(() {}),
        validator: (value) => (value ?? '').trim().isEmpty
            ? l10n.eventCreatorTitleRequiredError
            : null,
      ),
      gap,
      CreatorTextBox(
        label: l10n.commonDescription,
        hint: l10n.eventCreatorDescriptionHint,
        controller: _descriptionController,
        maxLines: 4,
        enabled: !_submitting,
        onChanged: (_) => setState(() {}),
        validator: (value) {
          if ((value ?? '').trim().isEmpty) {
            return l10n.eventCreatorDescriptionRequiredError;
          }
          if (value!.length >
              CreatorDescriptionTextField.maxDescriptionLength) {
            return l10n.creatorDescriptionTooLongError;
          }
          return null;
        },
      ),
      gap,
      CreatorChoice<String?>(
        label: l10n.eventCreatorEventTypeLabel,
        options: [
          for (final code in _eventTypeOptions())
            (code, _eventTypeLabel(code, l10n)),
        ],
        selected: _eventType,
        onSelected:
            _submitting ? null : (value) => setState(() => _eventType = value),
      ),
      gap,
      CreatorChoice<String?>(
        label: l10n.eventCreatorCategoryLabel,
        options: [
          for (final code in _categoryOptions())
            (code, _categoryLabel(code, l10n)),
        ],
        selected: _category,
        onSelected:
            _submitting ? null : (value) => setState(() => _category = value),
      ),
    ];
  }

  /// Why no institution stands here. "None" is said only when the account's
  /// standing was read and holds no membership.
  List<Widget> _noInstitution(AppLocalizations l10n, bool noMembership) {
    final verification = context.watch<AccountVerificationProvider>();
    final institutions = context.watch<InstitutionProvider>();
    final type = KubusFamilyType.of(context);
    const loading = Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox.square(dimension: 24, child: InlineLoading(tileSize: 4)),
    );
    List<Widget> failed(VoidCallback retry) => [
          CreatorProblem(l10n.creatorInstitutionsReadFailed),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: CreatorLink(label: l10n.commonRetry, onPressed: retry),
          ),
        ];
    if (verification.isUnavailable) {
      return failed(() => unawaited(verification.refresh()));
    }
    if (verification.isLoading) return const [loading];
    if (!verification.isReady) return const [];
    if (!noMembership) {
      return institutions.isLoading
          ? const [loading]
          : failed(() => unawaited(institutions.refreshData()));
    }
    return [
      KubusFamilyBrandText(
        l10n.eventCreatorNoInstitutionAvailableMessage,
        style: type.body,
      ),
      if (verification.institutionsAvailable)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CreatorLink(
            label: l10n.verificationInstitutionRequestTitle,
            icon: KubusGlyph.add,
            onPressed: () =>
                unawaited(showInstitutionPresenceRequestSheet(context)),
          ),
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Step 2: date, time and place
  // ---------------------------------------------------------------------------

  Widget _scheduleFields(AppLocalizations l10n, bool start) {
    final localizations = MaterialLocalizations.of(context);
    final date = start ? _startDate : _endDate;
    final time = start ? _startTime : _endTime;
    return _pair(
      CreatorPickBox<DateTime>(
        label: start
            ? l10n.eventCreatorStartDateLabel
            : l10n.eventCreatorEndDateLabel,
        value: date,
        text: date == null
            ? l10n.eventCreatorSelectDateLabel
            // Where the date is chosen, its year always stands.
            : localizations.formatShortDate(date),
        onPick: () => unawaited(_selectDate(start)),
        clearLabel: l10n.commonClear,
        onClear: () => setState(() {
          if (start) {
            _startDate = null;
          } else {
            _endDate = null;
          }
        }),
      ),
      CreatorPickBox<TimeOfDay>(
        label: start
            ? l10n.eventCreatorStartTimeLabel
            : l10n.eventCreatorEndTimeLabel,
        value: time,
        text: time?.format(context) ?? l10n.eventCreatorSelectTimeLabel,
        onPick: () => unawaited(_selectTime(start)),
        clearLabel: start || !_mayHaveNoEnd ? null : l10n.commonClear,
        onClear: start || !_mayHaveNoEnd
            ? null
            : () => setState(() => _endTime = null),
      ),
    );
  }

  /// Two short fields side by side, or one under the other when narrow.
  Widget _pair(Widget first, Widget second) => LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(300)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      first,
                      const SizedBox(height: KubusSpace.s21),
                      second,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: KubusSpace.s13),
                      Expanded(child: second),
                    ],
                  ),
      );

  /// Where the pin stands: the chosen place, else the stored one, else (for a
  /// new event) the institution.
  LatLng? _shownPin() {
    if (_pin != null) return _pin;
    final event = _editing;
    if (event != null) {
      return event.lat == null || event.lng == null
          ? null
          : LatLng(event.lat!, event.lng!);
    }
    final id = _institutionId;
    if (id == null) return null;
    final institution =
        context.read<InstitutionProvider>().getInstitutionById(id);
    return institution == null
        ? null
        : LatLng(institution.latitude, institution.longitude);
  }

  List<Widget> _schedule(AppLocalizations l10n) => [
        _scheduleFields(l10n, true),
        const SizedBox(height: KubusSpace.s21),
        _scheduleFields(l10n, false),
        if (_mayHaveNoEnd) ...[
          const SizedBox(height: KubusSpace.s8),
          Text(
            l10n.eventCreatorEndOptional,
            style: KubusFamilyType.of(context).small,
          ),
        ],
        const SizedBox(height: KubusSpace.s21),
        CreatorTextBox(
          label: l10n.eventCreatorWhere,
          hint: l10n.eventCreatorLocationHint,
          controller: _locationController,
          maxLength: 255,
          enabled: !_submitting,
          onChanged: (_) => setState(() {}),
          validator: (value) => !_isEditing && (value ?? '').trim().isEmpty
              ? l10n.eventCreatorLocationRequiredError
              : null,
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorPlaceMap(
          point: _shownPin(),
          onPick: (point) => setState(() => _pin = point),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.artworkCreatorMapHint,
          style: KubusFamilyType.of(context).small,
        ),
      ];

  // ---------------------------------------------------------------------------
  // Step 3: details
  // ---------------------------------------------------------------------------

  List<Widget> _detailsStep(AppLocalizations l10n) {
    const gap = SizedBox(height: KubusSpace.s21);
    return [
      CreatorTextBox(
        key: const Key('event_capacity'),
        label: l10n.eventCreatorCapacityLabel,
        helper: l10n.eventCreatorCapacityHelp,
        controller: _capacityController,
        keyboardType: TextInputType.number,
        enabled: !_submitting,
        onChanged: (_) => setState(() {}),
        validator: (value) => _capacityError(l10n, value),
      ),
      gap,
      CreatorTextBox(
        key: const Key('event_price'),
        label: l10n.eventCreatorPriceLabel,
        helper: l10n.eventCreatorPriceHelp,
        controller: _priceController,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          TextInputFormatter.withFunction(
              (_, value) => value.copyWith(text: _localPrice(value.text))),
        ],
        enabled: !_submitting && !_isFree,
        onChanged: (_) => setState(() {}),
        validator: (value) => _priceError(l10n, value),
      ),
      const SizedBox(height: KubusSpace.s13),
      CreatorChoice<String>(
        label: l10n.eventCreatorCurrency,
        options: [
          for (final code in {..._currencies, _currency}) (code, code),
        ],
        selected: _currency,
        onSelected: _submitting || _isFree
            ? null
            : (value) => setState(() => _currency = value),
      ),
      const SizedBox(height: KubusSpace.s13),
      SettingsCheck(
        key: const Key('event_free'),
        title: l10n.eventCreatorFreeEntry,
        value: _isFree,
        onChanged: _submitting
            ? null
            : (v) => setState(() {
                  _isFree = v;
                  if (v) _priceController.clear();
                }),
      ),
      gap,
      CreatorTextBox(
        key: const Key('event_link'),
        label: l10n.eventCreatorLinkLabel,
        hint: 'https://',
        helper: l10n.eventCreatorLinkHelp,
        controller: _linkController,
        keyboardType: TextInputType.url,
        maxLength: 2048,
        enabled: !_submitting,
        onChanged: (_) => setState(() {}),
        validator: (value) => _linkError(l10n, value),
      ),
      gap,
      SettingsCheck(
        key: const Key('event_public'),
        title: l10n.eventCreatorPublicEventTitle,
        help: l10n.eventCreatorPublicEventSubtitle,
        value: _isPublic,
        onChanged: _submitting ? null : (v) => setState(() => _isPublic = v),
      ),
      if (AppConfig.isFeatureEnabled('exhibitions')) ...[
        const SizedBox(height: KubusSpace.s34),
        ..._linked(l10n),
      ],
      const SizedBox(height: KubusSpace.s34),
      ..._badge(l10n),
    ];
  }

  List<Widget> _linked(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    return [
      Text(l10n.eventCreatorLinkedExhibitionsTitle, style: type.subheading),
      const SizedBox(height: KubusSpace.s8),
      Text(
        _linkedExhibitions.isEmpty
            ? l10n.eventCreatorLinkedExhibitionsEmpty
            : l10n.eventCreatorLinkedExhibitionsSubtitle,
        style: type.small,
      ),
      for (final exhibition in _linkedExhibitions)
        CreatorListRow(
          title: exhibition.title,
          trailing: [
            IconButton(
              tooltip: l10n.commonRemove,
              onPressed: _submitting
                  ? null
                  : () => _removeLinkedExhibition(exhibition),
              icon: const KubusIcon(KubusGlyph.trash),
            ),
          ],
        ),
      Wrap(
        spacing: KubusSpace.s21,
        children: [
          CreatorLink(
            label: l10n.eventCreatorAddExhibition,
            icon: KubusGlyph.link,
            onPressed: _submitting ? null : _showLinkExhibitionDialog,
          ),
          CreatorLink(
            label: l10n.eventDetailCreateExhibition,
            icon: KubusGlyph.add,
            onPressed: _submitting || _editing == null
                ? null
                : () => unawaited(
                      CreatorShellNavigation.openExhibitionCreatorWorkspace(
                        context,
                        eventId: _editing!.id,
                        overShell: true,
                      ),
                    ),
          ),
        ],
      ),
    ];
  }

  /// The attendance badge of the event.
  List<Widget> _badge(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    const gap = SizedBox(height: KubusSpace.s21);
    final config = _poapConfig;
    void changed() => setState(() {});
    return [
      SettingsCheck(
        key: const Key('event_badge'),
        title: l10n.creatorPoapEnableTitle,
        help: l10n.creatorPoapEnableSubtitle,
        value: config.enabled,
        onChanged:
            _submitting ? null : (v) => setState(() => config.enabled = v),
      ),
      if (config.enabled) ...[
        gap,
        CreatorTextBox(
          label: l10n.creatorPoapTitleLabel,
          controller: config.titleController,
          // The badge's name is stored in 100 characters.
          maxLength: 100,
          enabled: !_submitting,
          onChanged: (_) => changed(),
          validator: (v) => config.enabled && (v ?? '').trim().isEmpty
              ? l10n.creatorPoapTitleRequired
              : null,
        ),
        gap,
        CreatorTextBox(
          label: l10n.creatorPoapDescriptionLabel,
          controller: config.descriptionController,
          maxLength: 10000,
          maxLines: 3,
          enabled: !_submitting,
          onChanged: (_) => changed(),
        ),
        gap,
        CreatorChoice<String>(
          label: l10n.creatorPoapRarityLabel,
          options: [
            for (final code in kPoapRarities)
              (code, localizedPoapRarityLabel(l10n, code)),
          ],
          selected: config.rarity,
          onSelected:
              _submitting ? null : (v) => setState(() => config.rarity = v),
        ),
        if (AppConfig.web3Enabled) ...[
          gap,
          CreatorTextBox(
            label: l10n.creatorPoapRewardLabel,
            controller: config.rewardController,
            keyboardType: TextInputType.number,
            inputFormatters: [
              // The server stores whole numbers up to a million.
              TextInputFormatter.withFunction((before, value) =>
                  value.text.isEmpty ||
                          (int.tryParse(value.text) ?? 1000001) <= 1000000
                      ? value
                      : before),
            ],
            enabled: !_submitting,
            onChanged: (_) => changed(),
          ),
        ],
        gap,
        CreatorChoice<String>(
          label: l10n.creatorPoapProofTypeLabel,
          options: [
            ('marker_attendance', l10n.creatorPoapProofMarkerAttendance),
            ('scan_proof', l10n.creatorPoapProofScan),
          ],
          selected: config.proofType,
          onSelected:
              _submitting ? null : (v) => setState(() => config.proofType = v),
        ),
        gap,
        CreatorLabel(l10n.creatorPoapIconLabel),
        Wrap(
          spacing: KubusSpace.s21,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (config.iconBytes != null)
              Image.memory(config.iconBytes!,
                  width: 55, height: 55, fit: BoxFit.cover),
            CreatorLink(
              isInkAction: true,
              label: l10n.commonUpload,
              icon: KubusGlyph.upload,
              onPressed: _submitting ? null : () => unawaited(_pickPoapIcon()),
            ),
            if (config.iconBytes != null || config.iconUrl != null)
              CreatorLink(
                isInkAction: true,
                label: l10n.commonRemove,
                icon: KubusGlyph.trash,
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                          config
                            ..iconBytes = null
                            ..iconFileName = null
                            ..iconUrl = null;
                        }),
              ),
          ],
        ),
        gap,
        Text(l10n.creatorPoapPreviewLabel, style: type.small),
        const SizedBox(height: KubusSpace.s8),
        PoapDetailCard(
          title: config.hasTitle
              ? config.titleController.text.trim()
              : l10n.creatorPoapSectionTitle,
          description: config.descriptionController.text.trim().isNotEmpty
              ? config.descriptionController.text.trim()
              : l10n.creatorPoapSectionSubtitle,
          iconUrl: config.iconUrl,
          rarityLabel: localizedPoapRarityLabel(l10n, config.rarity),
          rewardLabel: AppConfig.web3Enabled && config.rewardKub8 > 0
              ? '+${config.rewardKub8} KUB8'
              : null,
          eligibilityLabel: config.proofType == 'scan_proof'
              ? l10n.creatorPoapProofScan
              : l10n.creatorPoapProofMarkerAttendance,
          claimActionLabel: l10n.exhibitionDetailPoapClaimAction,
          claimingActionLabel: l10n.exhibitionDetailPoapClaimingAction,
        ),
      ],
    ];
  }

  // ---------------------------------------------------------------------------
  // Step 4: review, and what was so far
  // ---------------------------------------------------------------------------

  String _when(AppLocalizations l10n, bool start) {
    final date = start ? _startDate : _endDate;
    if (date == null) return l10n.artworkCreatorNotSet;
    final time = start ? _startTime : _endTime;
    final localizations = MaterialLocalizations.of(context);
    final day = date.year == DateTime.now().year
        ? localizations.formatMediumDate(date)
        : localizations.formatShortDate(date);
    return time == null ? day : '$day \u00b7 ${time.format(context)}';
  }

  Widget _row(String label, String value) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s8),
      child: MergeSemantics(
        child: Wrap(
          spacing: KubusSpace.s13,
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(144),
              child: Text(label, style: type.small),
            ),
            Text(value, style: type.smallStrong),
          ],
        ),
      ),
    );
  }

  List<Widget> _review(AppLocalizations l10n) {
    final type = KubusFamilyType.of(context);
    String or(String value) =>
        value.trim().isEmpty ? l10n.artworkCreatorNotSet : value.trim();
    final price = _isFree
        ? l10n.commonFree
        : _priceController.text.trim().isEmpty
            ? l10n.artworkCreatorNotSet
            : '${_priceController.text.trim()} $_currency';
    return [
      Text(or(_titleController.text), style: type.subheading),
      const SizedBox(height: KubusSpace.s8),
      Text(_descriptionController.text.trim(), style: type.body),
      const SizedBox(height: KubusSpace.s21),
      _row(
        l10n.eventCreatorReviewTypeLabel,
        _eventType == null
            ? l10n.artworkCreatorNotSet
            : _eventTypeLabel(_eventType!, l10n),
      ),
      _row(
        l10n.eventCreatorReviewCategoryLabel,
        _category == null
            ? l10n.artworkCreatorNotSet
            : _categoryLabel(_category!, l10n),
      ),
      _row(l10n.eventCreatorStarts, _when(l10n, true)),
      _row(l10n.eventCreatorEnds, _when(l10n, false)),
      _row(l10n.eventCreatorWhere, or(_locationController.text)),
      _row(l10n.eventCreatorReviewCapacityLabel, or(_capacityController.text)),
      _row(l10n.eventCreatorReviewPriceLabel, price),
      _row(l10n.eventCreatorLinkLabel, or(_linkController.text)),
      _row(
        l10n.eventCreatorReviewPublicLabel,
        _isPublic ? l10n.artworkCreatorOn : l10n.artworkCreatorOff,
      ),
      if (AppConfig.isFeatureEnabled('exhibitions'))
        _row(
          l10n.eventCreatorLinkedExhibitionsTitle,
          _linkedExhibitions.isEmpty
              ? l10n.eventCreatorLinkedExhibitionsEmpty
              : l10n.eventDetailLinkedExhibitionsSummary(
                  _linkedExhibitions.length),
        ),
      _row(
        l10n.creatorPoapSectionTitle,
        !_poapConfig.enabled
            ? l10n.artworkCreatorOff
            : _poapConfig.hasTitle
                ? l10n.artworkCreatorOn
                : l10n.creatorPoapTitleRequired,
      ),
    ];
  }

  Widget? _soFar(AppLocalizations l10n) {
    if (!KubusGrid.of(context).isDesktop ||
        _currentStep == 0 ||
        _currentStep == 3) {
      return null;
    }
    final type = KubusFamilyType.of(context);
    Widget entry(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: KubusSpace.s13),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: type.small),
                Text(value, style: type.smallStrong),
              ],
            ),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.eventCreatorSoFar, style: type.subheading),
        if (_titleController.text.trim().isNotEmpty)
          entry(l10n.eventCreatorTitleLabel, _titleController.text.trim()),
        if (_eventType != null)
          entry(
            l10n.eventCreatorReviewTypeLabel,
            _eventTypeLabel(_eventType!, l10n),
          ),
        if (_category != null)
          entry(
            l10n.eventCreatorReviewCategoryLabel,
            _categoryLabel(_category!, l10n),
          ),
        if (_startDate != null)
          entry(l10n.eventCreatorStarts, _when(l10n, true)),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Saved
  // ---------------------------------------------------------------------------

  List<Widget> _saved(AppLocalizations l10n, KubusEvent event) {
    final type = KubusFamilyType.of(context);
    final collab =
        AppConfig.isFeatureEnabled('collabInvites') && event.id.isNotEmpty;
    Widget action(String label, KubusGlyph icon, VoidCallback onPressed) =>
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: CreatorLink(label: label, icon: icon, onPressed: onPressed),
        );
    return [
      Semantics(
        liveRegion: true,
        child: Text(
          _savedAsNew
              ? l10n.eventCreatorEventCreatedTitle
              : l10n.eventCreatorEventUpdatedTitle,
          style: type.heading,
        ),
      ),
      const SizedBox(height: KubusSpace.s21),
      CreatorListRow(title: event.title, meta: _when(l10n, true)),
      if (_syncFailed) ...[
        const SizedBox(height: KubusSpace.s21),
        CreatorProblem(l10n.creatorRelationSyncFailedWarning),
      ],
      const SizedBox(height: KubusSpace.s21),
      Wrap(
        spacing: KubusSpace.s21,
        runSpacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          CreatorButton(
            label: l10n.eventCreatorQuickActionOpenEvent,
            minWidth: 204,
            onPressed: () => unawaited(
              CreatorShellNavigation.openEventDetailWorkspace(
                context,
                eventId: event.id,
                initialEvent: event,
                overShell: true,
              ),
            ),
          ),
          if (!widget.hosted)
            CreatorLink(label: l10n.commonDone, onPressed: _done),
          if (widget.hosted || widget.initialEvent == null)
            CreatorLink(
              label: l10n.eventCreatorCreateAnotherButton,
              onPressed: () => unawaited(_createAnother()),
            ),
        ],
      ),
      const SizedBox(height: KubusSpace.s21),
      action(
        l10n.eventCreatorShellEditTitle,
        KubusGlyph.edit,
        () => setState(() {
          _showSaved = false;
          _currentStep = 0;
        }),
      ),
      if (AppConfig.isFeatureEnabled('exhibitions'))
        action(
          l10n.eventCreatorCreateExhibitionForEvent,
          KubusGlyph.exhibition,
          () => unawaited(
            CreatorShellNavigation.openExhibitionCreatorWorkspace(
              context,
              eventId: event.id,
              overShell: true,
            ),
          ),
        ),
      if (collab) ...[
        const SizedBox(height: KubusSpace.s34),
        Text(l10n.collectionSettingsCollaboration, style: type.subheading),
        CollaborationPanel(
          entityType: 'events',
          entityId: event.id,
          myRole: event.myRole,
          embedded: true,
        ),
      ],
      const SizedBox(height: KubusSpace.s34),
      Text(
        '${l10n.eventCreatorSummaryEventId} ${event.id}',
        style: type.machine,
      ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  void _done() {
    final shellScope = DesktopShellScope.of(context);
    if (widget.embedded && shellScope != null) {
      shellScope.popScreen();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Widget _footer(AppLocalizations l10n) {
    final Widget primary = _currentStep < 3
        ? CreatorButton(
            key: const Key('creator_next'),
            label: switch (_currentStep) {
              0 => l10n.eventCreatorNextSchedule,
              1 => l10n.eventCreatorNextDetails,
              _ => l10n.eventCreatorNextReview,
            },
            minWidth: 204,
            onPressed: _next,
          )
        : CreatorButton(
            key: const Key('creator_publish'),
            label: _isEditing
                ? l10n.commonSave
                : l10n.eventCreatorQuickActionCreateEvent,
            busy: _submitting,
            minWidth: 204,
            onPressed: () => unawaited(_save()),
          );
    final Widget? secondary = _currentStep == 0
        ? null
        : CreatorLink(
            isInkAction: true,
            label: l10n.commonBack,
            onPressed: _submitting ? null : () => _goTo(_currentStep - 1),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem != null) ...[
          CreatorProblem(_problem!),
          const SizedBox(height: KubusSpace.s13),
        ],
        Wrap(
          alignment: secondary == null
              ? WrapAlignment.end
              : WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: KubusSpace.s13,
          runSpacing: KubusSpace.s13,
          children: [if (secondary != null) secondary, primary],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final saved = _showSaved ? _createdEvent : null;
    return CreatorUnsavedGuard(
      dirty: _dirty,
      busy: _submitting,
      child: Form(
        key: _formKey,
        child: CreatorFrame(
          title: saved == null && _isEditing
              ? l10n.eventCreatorShellEditTitle
              : l10n.eventCreatorWord,
          steps: saved != null
              ? const []
              : [
                  CreatorStep(
                    l10n.eventCreatorBasicsTitle,
                    l10n.eventCreatorStepBasicsHint,
                  ),
                  CreatorStep(
                    l10n.eventCreatorDateTimeTitle,
                    l10n.eventCreatorStepScheduleHint,
                  ),
                  CreatorStep(
                    l10n.eventCreatorDetailsTitle,
                    l10n.eventCreatorStepDetailsHint,
                  ),
                  CreatorStep(
                    l10n.eventCreatorReviewTitle,
                    l10n.eventCreatorStepReviewHint,
                  ),
                ],
          current: _currentStep,
          hosted: widget.hosted,
          reveal: _reveal,
          onHelp: _showHelp,
          helpLabel: l10n.eventCreatorHelpTooltip,
          onStep: (next) {
            if (!_submitting) _goTo(next);
          },
          onBack: () {
            if (saved == null && _currentStep > 0 && !_submitting) {
              _goTo(_currentStep - 1);
            } else {
              Navigator.of(context).maybePop();
            }
          },
          closeLabel: l10n.commonClose,
          aside: saved == null ? _soFar(l10n) : null,
          footer: saved == null ? _footer(l10n) : null,
          children: saved != null
              ? _saved(l10n, saved)
              : switch (_currentStep) {
                  0 => _basics(l10n),
                  1 => _schedule(l10n),
                  2 => _detailsStep(l10n),
                  _ => _review(l10n),
                },
        ),
      ),
    );
  }
}
