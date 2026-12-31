import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:file_picker/file_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../models/art_marker.dart';
import '../../../models/artwork.dart';
import '../../../models/map_marker_subject.dart';
import '../../../config/config.dart';
import '../../../providers/profile_provider.dart';
import '../../../utils/authored_by_self.dart';
import '../../../utils/marker_subject_utils.dart';
import '../../../utils/map_marker_subject_loader.dart';
import '../../creator/flat/unsaved_guard.dart';
import '../../home/home_parts.dart';
import '../../map_marker_dialog.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import 'kubus_marker_form_content_parts.dart';
import 'marker_composer.dart';

/// Reusable stateful form body for creating a map marker.
///
/// Used by both [MapMarkerDialog] (mobile dialog/sheet) and
/// [KubusCreateMarkerPanel] (desktop sidebar).
/// Lets whoever holds the form ask it before taking it away: false when the
/// person stays with what they wrote.
class MarkerFormLeave {
  Future<bool> Function()? _ask;

  Future<bool> mayLeave() => _ask?.call() ?? Future<bool>.value(true);

  /// A form stands open.
  bool get isOpen => _ask != null;
}

class KubusMarkerFormContent extends StatefulWidget {
  final MarkerSubjectData subjectData;
  final Future<MarkerSubjectData?> Function({bool force}) onRefreshSubjects;
  final LatLng initialPosition;
  final bool allowManualPosition;
  final LatLng? mapCenter;
  final VoidCallback? onUseMapCenter;
  final MarkerSubjectType initialSubjectType;
  final Set<MarkerSubjectType>? allowedSubjectTypes;
  final Set<String> blockedArtworkIds;
  final String? nearbyRecordTitle;
  final VoidCallback? onOpenNearbyRecord;
  final Future<void> Function(MapMarkerFormResult) onSubmit;
  final VoidCallback onCancel;

  /// When true, the header row (title, refresh, close) is rendered by this
  /// widget. Set to false when the parent already provides its own header.
  final bool showHeader;

  /// For a holder with a Back of its own, such as the desktop map.
  final MarkerFormLeave? leave;

  /// The form is all its route shows, so it answers that route's own Back.
  final bool ownsRoute;

  const KubusMarkerFormContent({
    super.key,
    required this.subjectData,
    required this.onRefreshSubjects,
    required this.initialPosition,
    this.allowManualPosition = false,
    this.mapCenter,
    this.onUseMapCenter,
    this.initialSubjectType = MarkerSubjectType.artwork,
    this.allowedSubjectTypes,
    this.blockedArtworkIds = const {},
    this.nearbyRecordTitle,
    this.onOpenNearbyRecord,
    required this.onSubmit,
    required this.onCancel,
    this.showHeader = true,
    this.leave,
    this.ownsRoute = false,
  });

  @override
  State<KubusMarkerFormContent> createState() => _KubusMarkerFormContentState();
}

class _KubusMarkerFormContentState extends State<KubusMarkerFormContent> {
  late MarkerSubjectData _subjectData;
  late Map<MarkerSubjectType, List<MarkerSubjectOption>> _subjectOptionsByType;
  String? _optionsLocale;
  late List<Artwork> _arEnabledArtworks;

  late final Set<MarkerSubjectType> _allowedTypes;
  late final Set<ArtMarkerType> _allowedMarkerTypes;

  late MarkerSubjectType _selectedSubjectType;
  MarkerSubjectOption? _selectedSubject;
  Artwork? _selectedArAsset;
  late ArtMarkerType _selectedMarkerType;
  bool _isPublic = true;
  bool _isCommunity = false;
  bool _active = true;
  bool _nearby = true;
  bool _submitting = false;
  static const _initialRadius = '50';
  final _radius = TextEditingController(text: _initialRadius);
  Uint8List? _coverImageBytes;
  String? _coverImageFileName;
  String? _coverImageFileType;

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  final _artistNameController = TextEditingController();
  final _imageAuthorController = TextEditingController();
  final _imageLicenseController = TextEditingController();
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final String _initialLat;
  late final String _initialLng;
  bool _subjectPicked = false;
  final _formKey = GlobalKey<FormState>();
  bool _authoredBySelf = false;

  bool _refreshScheduled = false;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    widget.leave?._ask = _mayLeave;
    final defaultTypes = Set<MarkerSubjectType>.from(MarkerSubjectType.values);
    _allowedMarkerTypes = Set<ArtMarkerType>.from(ArtMarkerType.values);
    if (!AppConfig.isFeatureEnabled('streetArtMarkers')) {
      defaultTypes.remove(MarkerSubjectType.streetArt);
      _allowedMarkerTypes.remove(ArtMarkerType.streetArt);
    }
    _allowedTypes = widget.allowedSubjectTypes ?? defaultTypes;
    _subjectData = widget.subjectData;
    _arEnabledArtworks = _subjectData.artworks
        .where(artworkSupportsAR)
        .where((art) => !widget.blockedArtworkIds.contains(art.id))
        .toList();

    _selectedSubjectType =
        _resolveInitialSubjectType(widget.initialSubjectType);
    _selectedMarkerType = _selectedSubjectType.defaultMarkerType;
    _isCommunity = _isStreetArtSelection();
    _fill(_categoryController, _selectedSubjectType.defaultCategory);
    _latController = TextEditingController(
        text: _initialLat = widget.initialPosition.latitude.toStringAsFixed(6));
    _lngController = TextEditingController(
        text: _initialLng =
            widget.initialPosition.longitude.toStringAsFixed(6));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduleRefresh(force: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toLanguageTag();
    if (_optionsLocale == locale) return;
    final firstLoad = _optionsLocale == null;
    _optionsLocale = locale;
    _subjectOptionsByType = _buildOptions(_subjectData, locale);
    final options = _subjectOptionsByType[_selectedSubjectType];
    if (firstLoad) {
      _selectedSubject = options?.firstOrNull;
      _selectedArAsset =
          _resolveDefaultAsset(_selectedSubjectType, _selectedSubject);
      _fillFromSubject();
    } else {
      // Rebind translated options without replacing the user's draft or AR choice.
      final selectedId = _selectedSubject?.id;
      if (selectedId != null) {
        _selectedSubject =
            options?.where((option) => option.id == selectedId).firstOrNull;
      }
    }
  }

  /// Whether the person has put something in that the form did not fill itself.
  bool get _hasOwnInput {
    return _coverImageBytes != null ||
        _isEdited(_titleController) ||
        _isEdited(_descriptionController) ||
        _isEdited(_categoryController) ||
        _radius.text.trim() != _initialRadius ||
        _latController.text.trim() != _initialLat ||
        _lngController.text.trim() != _initialLng ||
        _subjectPicked ||
        _selectedSubjectType !=
            _resolveInitialSubjectType(widget.initialSubjectType) ||
        _selectedMarkerType != _selectedSubjectType.defaultMarkerType ||
        _selectedArAsset?.id !=
            _resolveDefaultAsset(_selectedSubjectType, _selectedSubject)?.id ||
        _isCommunity != _isStreetArtSelection() ||
        !_isPublic ||
        !_active ||
        !_nearby ||
        _artistNameController.text.trim().isNotEmpty ||
        _imageAuthorController.text.trim().isNotEmpty ||
        _imageLicenseController.text.trim().isNotEmpty;
  }

  // What the form itself put into a field; anything else is the person's.
  final Map<TextEditingController, String> _filled = {};

  bool _isEdited(TextEditingController field) =>
      field.text.trim() != (_filled[field] ?? '').trim();

  void _fill(TextEditingController field, String value) {
    if (_isEdited(field)) return;
    field.text = value;
    _filled[field] = value;
  }

  void _fillFromSubject() {
    final subject = _selectedSubject;
    _fill(_titleController, subject?.title ?? '');
    _fill(
        _descriptionController,
        subject == null || subject.subtitle.isNotEmpty
            ? subject?.subtitle ?? ''
            : AppLocalizations.of(context)!
                .mapMarkerDialogMarkerForTitle(subject.title));
  }

  // The leave question while it stands; whoever asks meanwhile gets its answer.
  Future<bool>? _leaving;

  Future<bool> _mayLeave() =>
      _leaving ??= _askToLeave().whenComplete(() => _leaving = null);

  Future<bool> _askToLeave() async {
    if (_submitting) {
      ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(SnackBar(
          content: Text(AppLocalizations.of(context)!.creatorStillSaving)));
      return false;
    }
    return !_hasOwnInput || await CreatorUnsavedGuard.askToLeave(context);
  }

  // Every field a person types in: what they hold decides on the question.
  late final Listenable _typed = Listenable.merge([
    _titleController,
    _descriptionController,
    _categoryController,
    _radius,
    _artistNameController,
    _imageAuthorController,
    _imageLicenseController,
    _latController,
    _lngController,
  ]);

  Future<void> _openNearbyRecord() async {
    if (_submitting) return;
    if (await _mayLeave() && mounted) widget.onOpenNearbyRecord?.call();
  }

  Future<void> _cancel() async {
    if (await _mayLeave() && mounted) widget.onCancel();
  }

  @override
  void dispose() {
    if (widget.leave?._ask == _mayLeave) widget.leave?._ask = null;
    _radius.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _artistNameController.dispose();
    _imageAuthorController.dispose();
    _imageLicenseController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  Map<MarkerSubjectType, List<MarkerSubjectOption>> _buildOptions(
    MarkerSubjectData data,
    String locale,
  ) {
    return {
      for (final type in MarkerSubjectType.values)
        if (_allowedTypes.contains(type))
          type: buildSubjectOptions(
            type: type,
            artworks: type == MarkerSubjectType.artwork
                ? data.artworks
                    .where((art) => !widget.blockedArtworkIds.contains(art.id))
                    .toList()
                : data.artworks,
            exhibitions: data.exhibitions,
            institutions: data.institutions,
            events: data.events,
            delegates: data.delegates,
            locale: locale,
          ),
    };
  }

  bool _subjectSelectionRequired(MarkerSubjectType type) =>
      type != MarkerSubjectType.misc && type != MarkerSubjectType.streetArt;
  bool _showOptionalArAsset(MarkerSubjectType type) =>
      type != MarkerSubjectType.artwork &&
      type != MarkerSubjectType.misc &&
      type != MarkerSubjectType.streetArt;

  MarkerSubjectType _resolveInitialSubjectType(MarkerSubjectType requested) {
    if (_allowedTypes.contains(requested)) {
      return requested;
    }
    for (final type in MarkerSubjectType.values) {
      if (_allowedTypes.contains(type)) return type;
    }
    return MarkerSubjectType.artwork;
  }

  Artwork? _resolveDefaultAsset(
    MarkerSubjectType type,
    MarkerSubjectOption? option,
  ) {
    if (type == MarkerSubjectType.artwork) {
      return findArtworkById(_subjectData.artworks, option?.id);
    }
    return null;
  }

  bool _isStreetArtSelection({
    MarkerSubjectType? subjectType,
    ArtMarkerType? markerType,
  }) {
    final resolvedSubject = subjectType ?? _selectedSubjectType;
    final resolvedMarker = markerType ?? _selectedMarkerType;
    return resolvedSubject == MarkerSubjectType.streetArt ||
        resolvedMarker == ArtMarkerType.streetArt;
  }

  Future<void> _scheduleRefresh({bool force = false}) async {
    if (_refreshScheduled && !force) return;
    _refreshScheduled = true;
    setState(() => _refreshing = true);
    try {
      final fresh = await widget.onRefreshSubjects(force: true);
      if (!mounted) return;
      if (fresh != null) {
        _subjectData = fresh;
        _subjectOptionsByType = _buildOptions(
            _subjectData, Localizations.localeOf(context).toLanguageTag());
        _arEnabledArtworks = _subjectData.artworks
            .where(artworkSupportsAR)
            .where((art) => !widget.blockedArtworkIds.contains(art.id))
            .toList();

        final currentOptions =
            _subjectOptionsByType[_selectedSubjectType] ?? [];
        if (_selectedSubject != null &&
            !currentOptions
                .any((option) => option.id == _selectedSubject!.id)) {
          _selectedSubject =
              currentOptions.isNotEmpty ? currentOptions.first : null;
          _fillFromSubject();
        }

        if (_selectedSubjectType == MarkerSubjectType.artwork) {
          _selectedArAsset =
              _resolveDefaultAsset(_selectedSubjectType, _selectedSubject);
        } else {
          if (_selectedArAsset != null &&
              !_arEnabledArtworks
                  .any((art) => art.id == _selectedArAsset!.id)) {
            _selectedArAsset = null;
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _refreshScheduled = false;
        });
      }
    }
  }

  void _applySubjectType(MarkerSubjectType type) {
    setState(() {
      _selectedSubjectType = type;
      _selectedMarkerType = type.defaultMarkerType;
      if (_isStreetArtSelection(
        subjectType: type,
        markerType: _selectedMarkerType,
      )) {
        _isCommunity = true;
      }
      _fill(_categoryController, type.defaultCategory);

      final options = _subjectOptionsByType[_selectedSubjectType] ?? [];
      _selectedSubject = options.isNotEmpty ? options.first : null;
      _fillFromSubject();
      _selectedArAsset =
          _resolveDefaultAsset(_selectedSubjectType, _selectedSubject);
    });
  }

  Future<void> _pickCoverImage() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (!mounted || picked == null) return;

    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final fallbackFileName = 'street-art-cover.png';
    final fileName =
        file.name.trim().isNotEmpty ? file.name.trim() : fallbackFileName;

    setState(() {
      _coverImageBytes = bytes;
      _coverImageFileName = fileName;
      _coverImageFileType = _resolveImageMimeType(fileName);
    });
  }

  void _removeCoverImage() {
    setState(() {
      _coverImageBytes = null;
      _coverImageFileName = null;
      _coverImageFileType = null;
    });
  }

  String _resolveImageMimeType(String fileName) {
    final lower = fileName.trim().toLowerCase();
    final dot = lower.lastIndexOf('.');
    final ext = dot >= 0 ? lower.substring(dot + 1) : '';
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'svg':
        return 'image/svg+xml';
      case 'jpg':
      case 'jpeg':
      default:
        return 'image/jpeg';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final choices = _subjectOptionsByType[_selectedSubjectType] ?? [];
    final requiredSubject = _subjectSelectionRequired(_selectedSubjectType);
    final subjectsFailed = requiredSubject &&
        !_refreshing &&
        _subjectData.failed.contains(_selectedSubjectType);
    // The works that carry a 3D model come from another read than the record.
    final arFailed = !subjectsFailed &&
        _showOptionalArAsset(_selectedSubjectType) &&
        !_refreshing &&
        _subjectData.failed.contains(MarkerSubjectType.artwork);
    final street = _isStreetArtSelection();
    final position = markerCoordinates(
        _latController, _lngController, widget.initialPosition);
    final composer = MarkerComposer(
        formKey: _formKey,
        showHeader: widget.showHeader,
        close: widget.ownsRoute ? widget.onCancel : _cancel,
        pinnedHere: widget.mapCenter == null &&
            markerCoordinateText(position) ==
                markerCoordinateText(widget.initialPosition),
        subject: _selectedSubjectType,
        types: _allowedTypes,
        changeSubject: _applySubjectType,
        layer: _selectedMarkerType,
        layers: _allowedMarkerTypes,
        changeLayer: (type) => setState(() => _selectedMarkerType = type),
        title: _titleController,
        description: _descriptionController,
        category: _categoryController,
        link: MarkerDisclosure(
            key: ValueKey(_selectedSubjectType),
            label: l.mapMarkerLinkExisting,
            open: requiredSubject,
            // The failed read brings its own Retry.
            trailing: subjectsFailed || arFailed
                ? null
                : MarkerRefresh(
                    refreshing: _refreshing,
                    refresh: () => _scheduleRefresh(force: true)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!requiredSubject)
                    MarkerLinkOptions(
                        types: _allowedTypes, select: _applySubjectType),
                  if (requiredSubject) ...[
                    if (subjectsFailed) ...[
                      HomeMessage(l.commonDidNotLoad,
                          retry: () => _scheduleRefresh(force: true)),
                      if (choices.isNotEmpty)
                        const SizedBox(height: KubusSpace.s13),
                    ],
                    if (choices.isEmpty && !subjectsFailed)
                      Text(
                          l.mapMarkerDialogNoSubjectsAvailable(
                              markerSubjectLabel(l, _selectedSubjectType)),
                          style: KubusFamilyType.of(context).body),
                    // A failed refresh keeps what was read before.
                    if (choices.isNotEmpty)
                      MarkerSelect<MarkerSubjectOption>(
                        label: l.mapMarkerDialogSubjectRequiredLabel(
                            markerSubjectLabel(l, _selectedSubjectType)),
                        values: choices,
                        selected: _selectedSubject,
                        title: (v) => v.title,
                        subtitle: (v) => v.subtitle,
                        change: (value) {
                          setState(() {
                            _subjectPicked = true;
                            _selectedSubject = value;
                            _fillFromSubject();
                            if (_selectedSubjectType ==
                                MarkerSubjectType.artwork) {
                              _selectedArAsset = findArtworkById(
                                  _subjectData.artworks, value.id);
                            }
                          });
                        },
                      )
                  ] else
                    Text(
                        street
                            ? l.mapMarkerDialogStreetArtHint
                            : l.mapMarkerDialogMiscHint,
                        style: KubusFamilyType.of(context).body),
                  if (_showOptionalArAsset(_selectedSubjectType)) ...[
                    const SizedBox(height: KubusSpace.s13),
                    if (arFailed) ...[
                      HomeMessage(l.commonDidNotLoad,
                          retry: () => _scheduleRefresh(force: true)),
                      if (_arEnabledArtworks.isNotEmpty)
                        const SizedBox(height: KubusSpace.s13),
                    ],
                    if (_arEnabledArtworks.isNotEmpty)
                      MarkerSelect<Artwork>(
                          label: l.mapMarkerDialogLinkedArAssetTitle,
                          values: _arEnabledArtworks,
                          selected: _selectedArAsset,
                          title: (v) => v.title,
                          change: (value) =>
                              setState(() => _selectedArAsset = value))
                    else if (!_subjectData.failed
                        .contains(MarkerSubjectType.artwork))
                      Text(l.mapMarkerDialogNoArEnabledArtworksHint,
                          style: KubusFamilyType.of(context).body)
                  ],
                ])),
        cover: street
            ? MarkerCover(
                bytes: _coverImageBytes,
                pick: _pickCoverImage,
                remove: _removeCoverImage)
            : null,
        extra: street
            ? MarkerAttribution(
                artist: _artistNameController,
                author: _imageAuthorController,
                license: _imageLicenseController,
                self: _authoredBySelf && _selfName != null,
                name: _selfName,
                change: _setAuthoredBySelf)
            : null,
        placement: MarkerPlacement(
            position: position,
            type: _selectedSubjectType,
            locked: _submitting,
            move: widget.allowManualPosition
                ? (point) => setState(() {
                      _latController.text = point.latitude.toStringAsFixed(6);
                      _lngController.text = point.longitude.toStringAsFixed(6);
                    })
                : null),
        draggable: widget.allowManualPosition,
        coordinates: markerCoordinateText(position),
        nearbyRecordTitle: widget.nearbyRecordTitle,
        onOpenNearbyRecord:
            widget.onOpenNearbyRecord == null ? null : _openNearbyRecord,
        manual: widget.allowManualPosition
            ? MarkerCoordinates(
                lat: _latController,
                lng: _lngController,
                onChanged: (_) => setState(() {}),
                useCenter:
                    widget.mapCenter == null || widget.onUseMapCenter == null
                        ? null
                        : () {
                            widget.onUseMapCenter!();
                            final center = widget.mapCenter!;
                            setState(() {
                              _latController.text =
                                  center.latitude.toStringAsFixed(6);
                              _lngController.text =
                                  center.longitude.toStringAsFixed(6);
                            });
                          })
            : null,
        radius: _radius,
        flags: markerFlags(l,
            active: _active,
            public: _isPublic,
            community: _isCommunity,
            proximity: _nearby,
            publish: (v) => setState(() => _active = v),
            visibility: (v) => setState(() => _isPublic = v),
            collaborate: (v) => setState(() => _isCommunity = v),
            requireNearby: (v) => setState(() => _nearby = v)),
        submitLabel: l.mapMarkerAdd,
        submit: _submitting ? null : _submit);
    return ListenableBuilder(
      listenable: _typed,
      builder: (context, child) => CreatorUnsavedGuard(
        dirty: _hasOwnInput,
        busy: _submitting,
        holdsRoute: widget.ownsRoute,
        child: child!,
      ),
      // What is being sent no longer changes.
      child: ExcludeFocus(
        excluding: _submitting,
        child: AbsorbPointer(absorbing: _submitting, child: composer),
      ),
    );
  }

  /// Display name of the signed-in profile, or null for a guest or a profile
  /// without one (the checkbox is then disabled).
  String? get _selfName {
    final profile = Provider.of<ProfileProvider?>(context, listen: false);
    return AuthoredBySelf.displayNameFor(
      profile?.currentUser,
    );
  }

  void _setAuthoredBySelf(bool next) {
    final name = _selfName;
    if (next && name == null) return;
    setState(() {
      _authoredBySelf = next;
      if (next) _artistNameController.text = name!;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate()) return;
    if (_isStreetArtSelection() && _coverImageBytes == null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(l10n.mapMarkerDialogStreetArtCoverRequiredError),
        ),
      );
      return;
    }
    if (_subjectSelectionRequired(_selectedSubjectType) &&
        _selectedSubject == null) {
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerDialogSelectSubjectToast)),
      );
      return;
    }

    LatLng? manualPosition;
    if (widget.allowManualPosition) {
      final lat = double.tryParse(_latController.text.trim());
      final lng = double.tryParse(_lngController.text.trim());
      if (lat != null && lng != null) {
        manualPosition = LatLng(lat, lng);
      }
    }

    // A stale tick (signed out or name removed since) is never sent, and only
    // the street-art form carries the declaration.
    final selfName = _selfName;
    final authoredBySelf =
        _authoredBySelf && selfName != null && _isStreetArtSelection();

    setState(() => _submitting = true);
    try {
      await widget.onSubmit(
        MapMarkerFormResult(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _categoryController.text.trim(),
          markerType: _selectedMarkerType,
          subjectType: _selectedSubjectType,
          subject: _selectedSubject,
          linkedArtwork: _selectedArAsset,
          isPublic: _isPublic,
          isCommunity: _isCommunity,
          isActive: _active,
          requiresProximity: _nearby,
          activationRadius: double.tryParse(_radius.text.trim()) ?? 50,
          positionOverride: manualPosition,
          coverImageBytes: _coverImageBytes,
          coverImageFileName: _coverImageFileName,
          coverImageFileType: _coverImageFileType,
          artistName: authoredBySelf
              ? selfName
              : _artistNameController.text.trim().isNotEmpty
                  ? _artistNameController.text.trim()
                  : null,
          authoredBySelf: authoredBySelf,
          imageAuthor: _imageAuthorController.text.trim().isNotEmpty
              ? _imageAuthorController.text.trim()
              : null,
          imageLicense: _imageLicenseController.text.trim().isNotEmpty
              ? _imageLicenseController.text.trim()
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }
}
