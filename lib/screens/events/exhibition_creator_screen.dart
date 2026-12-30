import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import 'dart:async';
import 'dart:typed_data';

import '../../utils/kubus_date_format.dart';
import 'package:art_kubus/l10n/app_localizations.dart';

import '../../config/config.dart';
import '../../models/event.dart';
import '../../models/artwork.dart';
import '../../providers/artwork_provider.dart';
import '../../models/exhibition.dart';
import 'exhibition_link_picker.dart';
import 'exhibition_creator_field.dart';
import '../../widgets/collaboration_panel.dart';
import 'exhibition_workspace_heading.dart';
import 'exhibition_workspace_role.dart';
import '../../utils/media_url_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../providers/exhibitions_provider.dart';
import '../../services/account_identity.dart';
import '../../utils/design_tokens.dart';
import '../../utils/creator_shell_navigation.dart';
import '../desktop/desktop_shell.dart';
import '../../widgets/creator/creator_kit.dart';
import '../../widgets/creator/creator_poap_section.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import 'exhibition_detail_screen.dart' show localizedEventRelationTypeLabel;
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/common/kubus_stock_icon.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/profile/family_page_measure.dart';

class ExhibitionCreatorScreen extends StatefulWidget {
  /// When `true` the screen omits its own Scaffold / AppBar because the
  /// surrounding shell (e.g. [DesktopSubScreen]) already provides one.
  final bool embedded;
  final Exhibition? initialExhibition;
  final String? eventId;
  final bool forceDraftOnly;
  final VoidCallback? onCreated;

  const ExhibitionCreatorScreen({
    super.key,
    this.embedded = false,
    this.initialExhibition,
    this.eventId,
    this.forceDraftOnly = false,
    this.onCreated,
  });

  @override
  State<ExhibitionCreatorScreen> createState() =>
      _ExhibitionCreatorScreenState();
}

class _ExhibitionCreatorScreenState extends State<ExhibitionCreatorScreen> {
  _CreatorStep _step = _CreatorStep.basics;
  final _scroll = ScrollController();
  String? _validationError;
  final Map<String, Artwork> _worksToLink = {};
  final Set<String> _worksToUnlink = {};
  final Set<String> _persistedWorkIds = {};
  bool _badgeTouched = false;
  bool get _mayChangeVisibility =>
      !widget.forceDraftOnly &&
      (widget.initialExhibition == null ||
          widget.initialExhibition!.canPublish);
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _locationController = TextEditingController();

  DateTime? _startsAt;
  DateTime? _endsAt;
  bool _published = false;
  bool _submitting = false;
  bool _closing = false;

  /// Close was pressed on a later step: the question stands, not a step back.
  bool _closeAsked = false;

  /// The form as it was last saved; null until a save went through.
  String? _savedSnapshot;
  Exhibition? _createdExhibition;
  String? _eventId;

  Uint8List? _coverBytes;
  String? _coverFileName;
  String? _uploadedCoverUrl;
  bool _seededInitialExhibition = false;

  // Program / linked events state. Selections are persisted through the
  // relation endpoints after the exhibition itself is saved.
  final List<KubusEvent> _linkedEvents = <KubusEvent>[];
  final Map<String, String> _relationTypeByEventId = <String, String>{};
  final Set<String> _removedEventIds = <String>{};
  final Set<String> _initiallyLinkedEventIds = <String>{};

  late final CreatorPoapConfig _poapConfig = CreatorPoapConfig();
  bool _poapPreviouslyConfigured = false;
  bool _remoteStateRequested = false;

  static const List<String> _relationTypeOptions = <String>[
    'program',
    'opening',
    'artist_talk',
    'guided_tour',
    'workshop',
    'performance',
    'lecture',
    'screening',
    'other',
  ];

  bool get _isEditing => widget.initialExhibition != null;

  String _snapshot() => <Object?>[
        _titleController.text,
        _descriptionController.text,
        _locationController.text,
        _startsAt,
        _endsAt,
        _published,
        _coverFileName,
        _worksToLink.keys.join(','),
        _worksToUnlink.join(','),
        for (final event in _linkedEvents)
          '${event.id}:${_relationTypeByEventId[event.id]}',
        _removedEventIds.join(','),
        _poapConfig.enabled,
        _poapConfig.titleController.text,
        _poapConfig.descriptionController.text,
        _poapConfig.rewardController.text,
        _poapConfig.rarity,
        _poapConfig.proofType,
        _poapConfig.iconFileName,
      ].join('\u0000');

  /// There is something here that leaving would lose.
  bool get _dirty {
    final saved = _savedSnapshot;
    if (saved != null) return _snapshot() != saved;
    final initial = widget.initialExhibition;
    return _titleController.text != (initial?.title ?? '') ||
        _descriptionController.text != (initial?.description ?? '') ||
        _locationController.text != (initial?.locationName ?? '') ||
        _startsAt != initial?.startsAt ||
        _endsAt != initial?.endsAt ||
        _published != (initial?.isPublished ?? false) ||
        _coverBytes != null ||
        _worksToLink.isNotEmpty ||
        _worksToUnlink.isNotEmpty ||
        _removedEventIds.isNotEmpty ||
        _linkedEvents.any((event) =>
            !_initiallyLinkedEventIds.contains(event.id) ||
            (_relationTypeByEventId[event.id] ?? 'program') !=
                (event.relationType ?? 'program')) ||
        _badgeTouched;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadRemoteCreatorState();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _poapConfig.dispose();
    super.dispose();
  }

  /// When editing, hydrate the program list and POAP config from the backend.
  /// Failures stay local — the editor remains usable for the core fields.
  Future<void> _loadRemoteCreatorState() async {
    if (_remoteStateRequested) return;
    _remoteStateRequested = true;
    final initial = widget.initialExhibition;
    if (initial == null) return;
    final provider = context.read<ExhibitionsProvider>();

    try {
      final events =
          await provider.listExhibitionEvents(initial.id, refresh: true);
      if (!mounted) return;
      setState(() {
        final selected = _linkedEvents.map((e) => e.id).toSet();
        _linkedEvents.insertAll(
            0,
            events.where((e) =>
                !selected.contains(e.id) && !_removedEventIds.contains(e.id)));
        _initiallyLinkedEventIds
          ..clear()
          ..addAll(events.map((e) => e.id));
        for (final event in events) {
          _relationTypeByEventId[event.id] = event.relationType ?? 'program';
        }
      });
    } catch (e) {
      debugPrint('ExhibitionCreator: program load failed: $e');
    }

    try {
      final poap = await provider.fetchExhibitionPoap(initial.id, force: true);
      if (!mounted || poap == null || _badgeTouched) return;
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
        if ((poap.proofType ?? '') == 'scan_proof') {
          _poapConfig.proofType = 'scan_proof';
        }
      });
    } catch (e) {
      // 404 simply means no POAP is configured yet.
      debugPrint('ExhibitionCreator: POAP load failed: $e');
    }
  }

  void _seedInitialExhibitionIfNeeded() {
    if (_seededInitialExhibition) return;
    final initial = widget.initialExhibition;
    if (initial == null) return;

    _seededInitialExhibition = true;
    _persistedWorkIds.addAll(initial.artworkIds);
    _titleController.text = initial.title;
    _descriptionController.text = initial.description ?? '';
    _locationController.text = initial.locationName ?? '';
    _eventId = initial.eventId;
    _startsAt = initial.startsAt;
    _endsAt = initial.endsAt;
    _published = initial.isPublished;
  }

  Future<void> _pickCoverImage() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );

      if (picked == null) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      final name = file.name.trim();

      if (!mounted) return;

      if (bytes == null || bytes.isEmpty) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commonActionFailedToast)),
        );
        return;
      }

      setState(() {
        _coverBytes = bytes;
        _uploadedCoverUrl = null;
        _coverFileName = name.isNotEmpty ? name : 'cover.jpg';
      });
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
    }
  }

  Future<void> _pickPoapIcon() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      final name = file.name.trim();

      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) return;

      setState(() {
        _badgeTouched = true;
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

  Future<void> _showAttachEventDialog() async {
    final events = await pickExhibitionEvents(context,
        excluded: _linkedEvents.map((e) => e.id).toSet());
    if (!mounted || events.isEmpty) return;
    setState(() {
      for (final event in events) {
        _linkedEvents.add(event);
        _relationTypeByEventId[event.id] = 'program';
        _removedEventIds.remove(event.id);
      }
    });
  }

  Set<String> get _workIds => {
        ..._persistedWorkIds,
        ..._worksToLink.keys,
      }..removeAll(_worksToUnlink);

  Future<void> _selectWorks() async {
    final works = await pickExhibitionArtworks(context,
        exhibitionId: (_createdExhibition ?? widget.initialExhibition)?.id,
        excluded: _workIds);
    if (!mounted || works.isEmpty) return;
    setState(() {
      for (final work in works) {
        if (!_worksToUnlink.remove(work.id)) _worksToLink[work.id] = work;
      }
    });
  }

  void _removeLinkedEvent(KubusEvent event) {
    setState(() {
      _linkedEvents.removeWhere((e) => e.id == event.id);
      _relationTypeByEventId.remove(event.id);
      if (_initiallyLinkedEventIds.contains(event.id)) {
        _removedEventIds.add(event.id);
      }
    });
  }

  /// Syncs program links and the POAP badge after the exhibition save
  /// succeeded. Returns true when everything synced; the caller surfaces a
  /// secondary warning otherwise without failing the main save.
  Future<bool> _syncRelationsAndPoap(
    Exhibition saved,
    int accountEpoch,
  ) async {
    final provider = context.read<ExhibitionsProvider>();
    // Leaving the page stops nothing: what was saved is finished. Only another
    // account does.
    bool accountIsCurrent() => AccountIdentity.accountEpoch == accountEpoch;
    var allSynced = true;
    if (_worksToLink.isNotEmpty) {
      if (!accountIsCurrent()) return true;
      try {
        await provider.linkExhibitionArtworks(
            saved.id, _worksToLink.keys.toList());
        if (!accountIsCurrent()) return true;
        _persistedWorkIds.addAll(_worksToLink.keys);
        _worksToLink.clear();
      } catch (_) {
        if (!accountIsCurrent()) return true;
        allSynced = false;
      }
    }
    for (final id in _worksToUnlink.toList()) {
      if (!accountIsCurrent()) return true;
      try {
        await provider.unlinkExhibitionArtwork(saved.id, id);
        if (!accountIsCurrent()) return true;
        _persistedWorkIds.remove(id);
        _worksToUnlink.remove(id);
      } catch (_) {
        if (!accountIsCurrent()) return true;
        allSynced = false;
      }
    }

    // Group additions by relation type so one request covers each group.
    final toAdd = _linkedEvents
        .where((e) => !_initiallyLinkedEventIds.contains(e.id))
        .toList();
    final byRelation = <String, List<String>>{};
    for (final event in toAdd) {
      final relation = _relationTypeByEventId[event.id] ?? 'program';
      byRelation.putIfAbsent(relation, () => <String>[]).add(event.id);
    }
    for (final entry in byRelation.entries) {
      if (!accountIsCurrent()) return true;
      try {
        await provider.linkExhibitionEvents(
          saved.id,
          entry.value,
          relationType: entry.key,
        );
        if (!accountIsCurrent()) return true;
        _initiallyLinkedEventIds.addAll(entry.value);
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('ExhibitionCreator: link events sync failed: $e');
        allSynced = false;
      }
    }

    for (final eventId in _removedEventIds.toList()) {
      if (!accountIsCurrent()) return true;
      try {
        await provider.unlinkExhibitionEvent(saved.id, eventId);
        if (!accountIsCurrent()) return true;
        _removedEventIds.remove(eventId);
        _initiallyLinkedEventIds.remove(eventId);
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('ExhibitionCreator: unlink event sync failed: $e');
        allSynced = false;
      }
    }

    if (_poapConfig.enabled || _poapPreviouslyConfigured) {
      try {
        String? uploadedIconUrl;
        if (_poapConfig.iconBytes != null) {
          if (!accountIsCurrent()) return true;
          uploadedIconUrl = await provider.uploadExhibitionCover(
            bytes: _poapConfig.iconBytes!,
            fileName: _poapConfig.iconFileName ?? 'poap_icon.png',
          );
          if (!accountIsCurrent()) return true;
        }
        if (!accountIsCurrent()) return true;
        await provider.upsertExhibitionPoap(
          saved.id,
          _poapConfig.toPayload(uploadedIconUrl: uploadedIconUrl),
        );
        if (!accountIsCurrent()) return true;
        _poapPreviouslyConfigured = _poapConfig.enabled;
      } catch (e) {
        if (!accountIsCurrent()) return true;
        debugPrint('ExhibitionCreator: POAP sync failed: $e');
        allSynced = false;
      }
    }

    return allSynced;
  }

  String? _errorFor(_CreatorStep step) {
    final l10n = AppLocalizations.of(context)!;
    switch (step) {
      case _CreatorStep.basics:
        if (_titleController.text.trim().isEmpty) {
          return l10n.exhibitionCreatorTitleValidation;
        }
        if (_descriptionController.text.length >
            CreatorDescriptionTextField.maxDescriptionLength) {
          return l10n.creatorDescriptionTooLongError;
        }
      case _CreatorStep.schedule:
        if (_startsAt != null &&
            _endsAt != null &&
            _endsAt!.isBefore(_startsAt!)) {
          return l10n.exhibitionCreatorEndDateAfterStartError;
        }
      case _CreatorStep.publish:
        if (_poapConfig.enabled && !_poapConfig.hasTitle) {
          return l10n.creatorPoapTitleRequired;
        }
      case _CreatorStep.works:
        break;
    }
    return null;
  }

  bool _validateThrough(_CreatorStep target) {
    for (final step in _CreatorStep.values.take(target.index + 1)) {
      final error = _errorFor(step);
      if (error == null) continue;
      _changeStep(step, error: error);
      return false;
    }
    return true;
  }

  void _changeStep(_CreatorStep step, {String? error}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      _validationError = error;
      _closeAsked = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _goTo(_CreatorStep target) {
    if (_submitting) return;
    if (target.index > _step.index &&
        !_validateThrough(_CreatorStep.values[target.index - 1])) {
      return;
    }
    _changeStep(target);
  }

  void _clearError(String value) {
    if (_validationError != null) setState(() => _validationError = null);
  }

  Widget _textField(_CreatorField field, AppLocalizations l10n) {
    final (label, controller) = switch (field) {
      _CreatorField.title => (
          l10n.exhibitionCreatorTitleLabel,
          _titleController
        ),
      _CreatorField.place => (
          l10n.exhibitionCreatorLocationLabel,
          _locationController
        ),
      _CreatorField.about => (
          l10n.exhibitionCreatorDescriptionLabel,
          _descriptionController
        ),
    };
    return ExhibitionFormField(
        key: ValueKey('show-field-${field.name}'),
        label: label,
        controller: controller,
        multiline: field == _CreatorField.about,
        enabled: !_submitting,
        onChanged: _clearError);
  }

  Widget _dateField(bool start, AppLocalizations l10n) {
    final date = start ? _startsAt : _endsAt;
    return ExhibitionFormField(
        key: ValueKey(start ? 'show-opens' : 'show-closes'),
        label: start
            ? l10n.exhibitionCreatorStartsLabel
            : l10n.exhibitionCreatorEndsLabel,
        value: date == null
            ? l10n.exhibitionCreatorNotSetLabel
            : DateFormat(
                    Localizations.localeOf(context).languageCode == 'sl'
                        ? 'EEE, d. MMMM'
                        : 'EEE d MMMM',
                    l10n.localeName)
                .format(date),
        semanticValue: date == null
            ? null
            : MaterialLocalizations.of(context).formatFullDate(date),
        clearLabel: l10n.commonClear,
        enabled: !_submitting,
        onTap: () => _pickDate(isStart: start),
        onClear: date == null
            ? null
            : () => setState(() {
                  if (start) {
                    _startsAt = null;
                  } else {
                    _endsAt = null;
                  }
                  _validationError = null;
                }));
  }

  Widget _program(AppLocalizations l10n, bool wide) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(l10n.exhibitionCreatorProgramTitle,
                style: KubusTypography.content(
                    fontSize: wide ? 24 : 21,
                    height: 1.2,
                    fontWeight: FontWeight.w800))),
        Expanded(
            child: Text(l10n.exhibitionCreatorProgramKinds,
                textAlign: TextAlign.end,
                style: KubusTypography.content(
                    fontSize: 15,
                    height: 1.4,
                    color: scheme.onSurfaceVariant))),
      ]),
      if (wide) ...[
        const SizedBox(height: 8),
        Text(l10n.exhibitionCreatorProgramSubtitle)
      ],
      const SizedBox(height: 13),
      if (_linkedEvents.isEmpty) Text(l10n.exhibitionCreatorProgramEmpty),
      for (final event in _linkedEvents)
        Builder(builder: (context) {
          final date = event.startWall;
          final relation = _relationTypeByEventId[event.id] ?? 'program';
          return PopupMenuButton<String>(
              enabled: !_submitting,
              tooltip: l10n.exhibitionCreatorRelationTypeLabel,
              onSelected: (value) {
                if (value == 'remove') {
                  _removeLinkedEvent(event);
                } else {
                  setState(() => _relationTypeByEventId[event.id] = value);
                }
              },
              itemBuilder: (_) => [
                    if (!_initiallyLinkedEventIds.contains(event.id))
                      for (final code in _relationTypeOptions)
                        CheckedPopupMenuItem(
                            value: code,
                            checked: code == relation,
                            child: Text(
                                localizedEventRelationTypeLabel(l10n, code))),
                    PopupMenuItem(
                        value: 'remove', child: Text(l10n.commonRemove)),
                  ],
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(children: [
                    const KubusStockIcon(Icons.event_outlined),
                    const SizedBox(width: 13),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          KubusFamilyBrandText(event.title,
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                          if (relation != 'program')
                            Text(localizedEventRelationTypeLabel(
                                l10n, relation)),
                        ])),
                    if (date != null)
                      Expanded(
                          child: Text(
                              [
                                KubusDateFormat.eDMMM(l10n.localeName)
                                    .format(date),
                                if (event.startsAtHasTime)
                                  KubusDateFormat.wallClock(context, date),
                              ].join(' · '),
                              textAlign: TextAlign.end)),
                    const KubusStockIcon(Icons.chevron_right, size: 18),
                  ])));
        }),
      Wrap(spacing: 8, children: [
        TextButton.icon(
            onPressed: _submitting ? null : _showAttachEventDialog,
            style: TextButton.styleFrom(
                foregroundColor: scheme.secondary,
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft),
            icon: const KubusStockIcon(Icons.add),
            label: Text(l10n.exhibitionCreatorAttachEvent)),
        if (wide)
          TextButton.icon(
              onPressed: _submitting
                  ? null
                  : () => CreatorShellNavigation.openEventCreatorWorkspace(
                      context,
                      overShell: true),
              icon: const KubusStockIcon(Icons.add),
              label: Text(l10n.exhibitionCreatorCreateEventForExhibition))
        else
          PopupMenuButton<int>(
              tooltip: l10n.commonMore,
              icon: const KubusIcon(KubusGlyph.more),
              enabled: !_submitting,
              itemBuilder: (_) => [
                    PopupMenuItem(
                        value: 1,
                        child: Text(
                            l10n.exhibitionCreatorCreateEventForExhibition))
                  ],
              onSelected: (_) =>
                  CreatorShellNavigation.openEventCreatorWorkspace(context,
                      overShell: true)),
      ]),
    ]);
  }

  Widget _visibility(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.exhibitionCreatorPublishTitle,
          style: KubusTypography.content(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w800,
              color: scheme.onSurfaceVariant)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final visible in [false, true])
          Semantics(
              selected: visible == (_published && !widget.forceDraftOnly),
              child: TextButton(
                  onPressed: !_mayChangeVisibility || _submitting
                      ? null
                      : () => setState(() => _published = visible),
                  style: TextButton.styleFrom(
                      textStyle: KubusFamilyType.of(context).smallStrong,
                      shape: const RoundedRectangleBorder(),
                      disabledForegroundColor:
                          visible == (_published && !widget.forceDraftOnly)
                              ? scheme.surface
                              : scheme.onSurfaceVariant,
                      disabledBackgroundColor:
                          visible == (_published && !widget.forceDraftOnly)
                              ? scheme.onSurface
                              : Colors.transparent,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      foregroundColor:
                          visible == (_published && !widget.forceDraftOnly)
                              ? scheme.surface
                              : scheme.onSurface,
                      backgroundColor:
                          visible == (_published && !widget.forceDraftOnly)
                              ? scheme.onSurface
                              : null),
                  child: Text(visible
                      ? l10n.exhibitionCreatorPublishVisible
                      : l10n.exhibitionCreatorPublishDraft))),
      ])
    ]);
  }

  Widget _cover(AppLocalizations l10n) {
    final existing = _createdExhibition ?? widget.initialExhibition;
    final url = MediaUrlResolver.resolveDisplayUrl(existing?.coverUrl);
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.commonCoverImage,
          style: KubusTypography.content(
              fontSize: 15, height: 1.4, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Row(children: [
        SizedBox.square(
            dimension: 133,
            child: _coverBytes != null
                ? Image.memory(_coverBytes!, fit: BoxFit.cover)
                : url != null && url.isNotEmpty
                    ? KubusCachedImage(imageUrl: url, fit: BoxFit.cover)
                    : ColoredBox(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? KubusProductPalette.mediaPlaceholderDark
                            : KubusProductPalette.mediaPlaceholderLight)),
        const SizedBox(width: 8),
        Flexible(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextButton.icon(
              onPressed: _submitting ? null : _pickCoverImage,
              icon: const KubusStockIcon(Icons.image_outlined),
              label: Text(url != null || _coverBytes != null
                  ? l10n.commonChangeCover
                  : l10n.commonUpload)),
          if (_coverBytes != null)
            IconButton(
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                          _coverBytes = null;
                          _uploadedCoverUrl = null;
                          _coverFileName = null;
                        }),
                tooltip: l10n.commonRemove,
                icon: KubusStockIcon(Icons.close, color: scheme.onSurface)),
        ])),
      ]),
    ]);
  }

  Widget _works(AppLocalizations l10n) {
    final ids = _workIds;
    final catalog = context.watch<ArtworkProvider?>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l10n.exhibitionCreatorWorksStep,
          style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 13),
      if (ids.isEmpty) Text(l10n.exhibitionDetailNoArtworksLinkedYet),
      for (final id in ids)
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
                (_worksToLink[id] ?? catalog?.getArtworkById(id))?.title ?? id),
            trailing: IconButton(
                tooltip: l10n.commonRemove,
                onPressed: _submitting
                    ? null
                    : () => setState(() {
                          if (_worksToLink.remove(id) == null) {
                            _worksToUnlink.add(id);
                          }
                        }),
                icon: const KubusStockIcon(Icons.close))),
      TextButton.icon(
          onPressed: _submitting ? null : _selectWorks,
          icon: const KubusStockIcon(Icons.add),
          label: Text(l10n.exhibitionCreatorWorksHint)),
    ]);
  }

  Widget _badge(AppLocalizations l10n) => CreatorPoapSection(
        config: _poapConfig,
        inlineTitle: l10n.exhibitionCreatorAttendanceBadge,
        inlineSubtitle: l10n.exhibitionCreatorAttendanceHint,
        enabled: !_submitting,
        onChanged: () => setState(() {
          _badgeTouched = true;
          _validationError = null;
        }),
        onPickIcon: _pickPoapIcon,
      );

  Widget _collaboration(AppLocalizations l10n) {
    final saved = _createdExhibition ?? widget.initialExhibition;
    if (saved == null) return Text(l10n.exhibitionCreatorCollabHint);
    return CollaborationPanel(
        entityType: 'exhibitions',
        entityId: saved.id,
        myRole: saved.myRole,
        embedded: true);
  }

  Widget _stagedFields(AppLocalizations l10n, bool wide) {
    final fields = <Widget>[];
    void add(Widget field, {double gap = 21}) {
      if (fields.isNotEmpty) fields.add(SizedBox(height: gap));
      fields.add(field);
    }

    Widget pair(Widget left, Widget right) =>
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: left),
          const SizedBox(width: 21),
          Expanded(child: right)
        ]);
    final hasEvents = AppConfig.isFeatureEnabled('events');
    final collab = AppConfig.isFeatureEnabled('collabInvites');

    if (_validationError != null) {
      add(Semantics(
          liveRegion: true,
          child: Text(_validationError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error))));
    }

    switch (_step) {
      case _CreatorStep.basics:
        add(wide
            ? pair(_textField(_CreatorField.title, l10n),
                _textField(_CreatorField.place, l10n))
            : _textField(_CreatorField.title, l10n));
        add(_textField(_CreatorField.about, l10n));
        if (!wide) add(_textField(_CreatorField.place, l10n));
      case _CreatorStep.schedule:
        if (wide) {
          add(pair(_textField(_CreatorField.title, l10n),
              _textField(_CreatorField.place, l10n)));
          add(pair(_dateField(true, l10n), _dateField(false, l10n)));
          add(_textField(_CreatorField.about, l10n));
          add(
              pair(
                  hasEvents ? _program(l10n, wide) : const SizedBox.shrink(),
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _cover(l10n),
                        const SizedBox(height: 34),
                        _visibility(l10n),
                        const SizedBox(height: 21),
                        _badge(l10n),
                        if (collab) ...[
                          const SizedBox(height: 21),
                          if (_createdExhibition == null &&
                              widget.initialExhibition == null)
                            Text(l10n
                                .exhibitionCreatorCollaborationLockedSubtitle)
                          else
                            Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                    onPressed: () =>
                                        _goTo(_CreatorStep.publish),
                                    child: Text(l10n
                                        .exhibitionCreatorCollaborationTitle)))
                        ],
                      ])),
              gap: 34);
        } else {
          add(_textField(_CreatorField.title, l10n));
          add(_dateField(true, l10n));
          add(_dateField(false, l10n));
          if (hasEvents) add(_program(l10n, wide));
          add(_visibility(l10n), gap: 34);
        }
      case _CreatorStep.works:
        add(_works(l10n));
      case _CreatorStep.publish:
        add(_visibility(l10n));
        add(_cover(l10n));
        add(_badge(l10n));
        if (collab) add(_collaboration(l10n));
        final datesComplete = _startsAt != null && _endsAt != null;
        add(ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(l10n.exhibitionCreatorReadinessTitle),
            children: [
              for (final item in [
                (
                  l10n.exhibitionCreatorSummaryScheduleLabel,
                  datesComplete
                      ? l10n.exhibitionCreatorSummaryScheduleReady
                      : l10n.exhibitionCreatorSummaryScheduleIncomplete
                ),
                (
                  l10n.commonCoverImage,
                  _coverBytes != null ||
                          (_createdExhibition ?? widget.initialExhibition)
                                  ?.coverUrl
                                  ?.isNotEmpty ==
                              true
                      ? l10n.exhibitionCreatorReadyCoverComplete
                      : l10n.exhibitionCreatorReadyCoverPending
                ),
                if (hasEvents)
                  (
                    l10n.exhibitionCreatorProgramTitle,
                    l10n.exhibitionCreatorProgramLinkedCount(
                        _linkedEvents.length)
                  ),
                (
                  l10n.exhibitionCreatorSummaryVisibilityLabel,
                  _published && !widget.forceDraftOnly
                      ? l10n.commonPublic
                      : l10n.commonPrivate
                ),
              ])
                ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.$1),
                    subtitle: Text(item.$2)),
            ]));
        final saved = _createdExhibition ?? widget.initialExhibition;
        if (saved != null) {
          add(SelectableText(
              '${l10n.exhibitionCreatorSummaryIdLabel}: ${saved.id}'));
          add(TextButton(
              onPressed: () =>
                  CreatorShellNavigation.openExhibitionDetailWorkspace(context,
                      exhibitionId: saved.id,
                      initialExhibition: saved,
                      titleOverride: saved.title),
              child: Text(l10n.exhibitionCreatorQuickActionOpen)));
        }
    }

    add(_navigation(l10n, wide), gap: 34);
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: fields);
  }

  void _closeAfterSave() {
    setState(() => _closing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  void _close() {
    if (_submitting || _closing) return;
    if (_step == _CreatorStep.basics ||
        (DesktopShellScope.of(context)?.canPop ?? false)) {
      popDesktopShellAware(context);
      return;
    }
    // From a later step the question comes first, and no step is taken back.
    setState(() => _closeAsked = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) popDesktopShellAware(context);
    });
  }

  void _back() {
    if (_submitting) return;
    if (_step.index > 0) {
      _goTo(_CreatorStep.values[_step.index - 1]);
    } else {
      popDesktopShellAware(context);
    }
  }

  Widget _navigation(AppLocalizations l10n, bool wide) {
    final scheme = Theme.of(context).colorScheme;
    final next = _step.index < _CreatorStep.values.length - 1
        ? _CreatorStep.values[_step.index + 1]
        : null;
    // Beside the rail its Back takes this step too (the PopScope below).
    final back = KubusIslandScope.railHasBackOf(context)
        ? const SizedBox.shrink()
        : OutlinedButton(
            onPressed: _submitting ? null : _back,
            style: OutlinedButton.styleFrom(
                shape: const RoundedRectangleBorder(),
                minimumSize: Size(wide ? 160 : 0, 55),
                side: BorderSide(color: scheme.onSurface, width: 2),
                foregroundColor: scheme.onSurface),
            child: Text(l10n.commonBack));
    final forward = FilledButton(
        key: const ValueKey('show-creator-next'),
        onPressed: _submitting
            ? null
            : next == null
                ? _submit
                : () => _goTo(next),
        style: FilledButton.styleFrom(
            shape: const RoundedRectangleBorder(),
            minimumSize: Size(wide ? 260 : 0, 55),
            backgroundColor: scheme.onSurface,
            foregroundColor: scheme.surface),
        child: Text(_submitting
            ? l10n.commonLoading
            : next == null
                ? (_isEditing || _createdExhibition != null
                    ? l10n.exhibitionCreatorQuickActionUpdate
                    : l10n.exhibitionCreatorQuickActionSave)
                : l10n.exhibitionCreatorNextStep(
                    next.label(l10n).toLowerCase())));
    return Row(children: [
      if (wide) back else Expanded(flex: 6, child: back),
      if (wide) const Spacer() else const SizedBox(width: 21),
      if (wide) forward else Expanded(flex: 10, child: forward)
    ]);
  }

  Widget _stepRail(AppLocalizations l10n) {
    final scheme = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final step in _CreatorStep.values)
        Semantics(
            selected: step == _step,
            button: true,
            child: InkWell(
                onTap: _submitting ? null : () => _goTo(step),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 66),
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          KubusStockIcon(
                              step.index < _step.index
                                  ? Icons.check_box
                                  : step == _step
                                      ? Icons.square
                                      : Icons.check_box_outline_blank,
                              color: step == _step
                                  ? scheme.secondary
                                  : scheme.onSurface),
                          const SizedBox(width: 13),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(step.label(l10n),
                                    style: KubusTypography.content(
                                        fontSize: 17,
                                        height: 24 / 17,
                                        fontWeight: FontWeight.w800)),
                                Text(step.hint(l10n),
                                    style: KubusTypography.content(
                                        fontSize: 15,
                                        height: 1.4,
                                        color: scheme.onSurfaceVariant)),
                              ])),
                        ]))))
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    _seedInitialExhibitionIfNeeded();
    final ready = AppConfig.isFeatureEnabled('exhibitions');
    final body = ready
        ? LayoutBuilder(builder: (context, constraints) {
            final wide = constraints.maxWidth >= 850;
            final available = constraints.maxWidth;
            final chrome =
                (math.min(MediaQuery.sizeOf(context).width, KubusGrid.widest) -
                        available)
                    .clamp(0, 155)
                    .toDouble();
            final left = wide ? (155 - chrome).clamp(21, 155).toDouble() : 21.0;
            final innerWidth = available - left - (wide ? 40 : 21);
            final sidebar =
                wide ? (innerWidth * .247).clamp(225, 307).toDouble() : 0.0;
            final progress = l10n.exhibitionCreatorStepCount(
                _step.index + 1, _CreatorStep.values.length, _step.label(l10n));
            final controls = Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (!wide && !KubusIslandScope.railHasBackOf(context))
                    IconButton(
                        tooltip: l10n.commonBack,
                        onPressed: _submitting ? null : _back,
                        icon: const KubusStockIcon(Icons.arrow_back)),
                  IconButton(
                      tooltip: l10n.commonClose,
                      onPressed: _submitting ? null : _close,
                      icon: const KubusStockIcon(Icons.close)),
                ]);
            final heading = ExhibitionWorkspaceHeading(
                caption: progress,
                progress: (_step.index + 1, _CreatorStep.values.length),
                controls: wide
                    ? Padding(
                        padding: const EdgeInsets.only(left: 12, top: 17),
                        child: controls)
                    : controls,
                leadingCaption: wide,
                captionTop: wide ? 212 : 167,
                captionWidth: wide ? 200 : null,
                height: 276);
            return SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                    left, wide ? 16 : 0, wide ? 40 : 21, 55),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            SizedBox(
                                width: sidebar,
                                child: Column(
                                    children: [heading, _stepRail(l10n)])),
                            const SizedBox(width: 38),
                            Expanded(
                                child: Padding(
                                    padding: const EdgeInsets.only(top: 24),
                                    child: _stagedFields(l10n, wide))),
                          ])
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [heading, _stagedFields(l10n, wide)]));
          })
        : Center(child: Text(l10n.exhibitionCreatorDisabledMessage));
    final paper =
        Material(color: Theme.of(context).colorScheme.surface, child: body);
    final view = widget.embedded
        ? SizedBox.expand(child: paper)
        : Scaffold(body: SafeArea(child: SizedBox.expand(child: paper)));
    // On the phone system Back takes a step back, and only the first step can
    // be left. In the desktop shell every way out asks where it stands.
    final inShell = DesktopShellScope.of(context) != null;
    final leavable =
        inShell || _closing || _closeAsked || _step == _CreatorStep.basics;
    return PopScope<Object?>(
        canPop: !_submitting && leavable,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !_submitting && !leavable) _back();
        },
        child: ListenableBuilder(
            listenable: Listenable.merge([
              _titleController,
              _descriptionController,
              _locationController,
            ]),
            builder: (context, _) => CreatorUnsavedGuard(
                dirty: !_closing && _dirty,
                holdsPop: leavable,
                // Kept after Close: the phone's Back takes steps again.
                onKept: () => setState(() => _closeAsked = false),
                busy: _submitting && !_closing,
                child: FamilyPageMeasure(child: view))));
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final current = isStart ? _startsAt : _endsAt;
    final initial = current ?? now;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(DateTime(now.year - 2))
          ? initial
          : DateTime(now.year - 2),
      lastDate: initial.isAfter(DateTime(now.year + 5))
          ? initial
          : DateTime(now.year + 5),
    );

    if (!mounted || picked == null) return;

    setState(() {
      _validationError = null;
      if (isStart) {
        _startsAt = DateTime(picked.year, picked.month, picked.day);
      } else {
        _endsAt = DateTime(picked.year, picked.month, picked.day);
      }
    });
  }

  Future<void> _submit() async {
    if (_submitting || !_validateThrough(_CreatorStep.publish)) return;
    final accountEpoch = AccountIdentity.accountEpoch;

    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<ExhibitionsProvider>();
    final shellScope = DesktopShellScope.of(context);

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final locationName = _locationController.text.trim();
    final eventId = (_eventId ?? widget.eventId ?? '').trim();

    setState(() => _submitting = true);
    try {
      String? coverUrl = _uploadedCoverUrl;
      if (_coverBytes != null && coverUrl == null) {
        if (AccountIdentity.accountEpoch != accountEpoch) return;
        final safeFileName = (_coverFileName ?? 'cover.jpg').trim();
        coverUrl = await provider.uploadExhibitionCover(
          bytes: _coverBytes!,
          fileName: safeFileName.isEmpty ? 'cover.jpg' : safeFileName,
        );
        if (AccountIdentity.accountEpoch != accountEpoch) return;
        if (!mounted) return;
        if (coverUrl == null || coverUrl.isEmpty) {
          messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.commonActionFailedToast)),
          );
          return;
        }
        _uploadedCoverUrl = coverUrl;
      }

      final existing = _createdExhibition ?? widget.initialExhibition;
      final payload = <String, dynamic>{
        'title': title,
        if (description.isNotEmpty ||
            (existing?.description?.isNotEmpty ?? false))
          'description': description,
        if (locationName.isNotEmpty ||
            (existing?.locationName?.isNotEmpty ?? false))
          'locationName': locationName,
        if (_startsAt != null || existing?.startsAt != null)
          'startsAt': _startsAt?.toIso8601String(),
        if (_endsAt != null || existing?.endsAt != null)
          'endsAt': _endsAt?.toIso8601String(),
        if (widget.initialExhibition == null ||
            _mayChangeVisibility ||
            widget.forceDraftOnly)
          'status': widget.forceDraftOnly
              ? 'draft'
              : (_published ? 'published' : 'draft'),
        if (eventId.isNotEmpty) 'eventId': eventId,
        if (coverUrl != null && coverUrl.isNotEmpty) 'coverUrl': coverUrl,
      };

      final Exhibition? saved = existing == null
          ? await provider.createExhibition(payload)
          : await provider.updateExhibition(existing.id, payload);
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (!mounted) return;

      if (saved == null) {
        messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.exhibitionCreatorCreateFailed)));
        return;
      }

      // The exhibition itself is saved; program links and POAP sync are
      // secondary. A sync failure shows a warning but never turns the save
      // into a failure.
      setState(() => _createdExhibition = saved);
      final relationsSynced = await _syncRelationsAndPoap(saved, accountEpoch);
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (!mounted) return;
      if (!relationsSynced) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.creatorRelationSyncFailedWarning)),
          tone: KubusSnackBarTone.warning,
        );
        return;
      }

      // What is on the page is now stored.
      setState(() => _savedSnapshot = _snapshot());

      // Keep the "My exhibitions" list in sync without blocking the save UX.
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      unawaited(provider.loadExhibitions(mine: true, refresh: true));

      if (widget.embedded) {
        setState(() {
          _createdExhibition = provider.exhibitionById(saved.id) ?? saved;
        });
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.commonSavedToast)),
        );

        if (_isEditing) {
          _closeAfterSave();
          return;
        }

        if (shellScope != null) {
          await CreatorShellNavigation.openExhibitionDetailWorkspace(
            context,
            exhibitionId: saved.id,
            initialExhibition: saved,
            titleOverride: saved.title,
            replace: true,
          );
        }
        return;
      }

      if (widget.onCreated != null) {
        // The caller may close the page: let the guard stand down first.
        setState(() {
          _closing = true;
          _submitting = false;
        });
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        widget.onCreated!.call();
        return;
      }

      if (_isEditing) {
        _closeAfterSave();
        return;
      }

      await CreatorShellNavigation.openExhibitionDetailWorkspace(
        context,
        exhibitionId: saved.id,
        initialExhibition: saved,
        titleOverride: saved.title,
        replace: true,
      );
    } catch (e) {
      if (AccountIdentity.accountEpoch != accountEpoch) return;
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.exhibitionCreatorCreateFailedWithError)),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}

enum _CreatorField { title, place, about }

enum _CreatorStep {
  basics,
  schedule,
  works,
  publish;

  String label(AppLocalizations l10n) => switch (this) {
        basics => l10n.exhibitionCreatorBasicsTitle,
        schedule => l10n.exhibitionCreatorScheduleTitle,
        works => l10n.exhibitionCreatorWorksStep,
        publish => l10n.exhibitionCreatorPublishTitle,
      };

  String hint(AppLocalizations l10n) => switch (this) {
        basics => l10n.exhibitionCreatorBasicsHint,
        schedule => l10n.exhibitionCreatorWhenHint,
        works => l10n.exhibitionCreatorWorksHint,
        publish => l10n.exhibitionCreatorPublishHint,
      };
}
