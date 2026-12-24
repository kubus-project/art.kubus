import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:maplibre_gl/maplibre_gl.dart' as ml;
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../features/map/map_view_mode_prefs.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/map_marker_subject.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/tile_providers.dart';
import '../../providers/wallet_provider.dart';
import '../../services/backend_api_service.dart';
import '../../services/storage_config.dart';
import '../../services/telemetry/telemetry_uuid.dart';
import '../../utils/map_marker_subject_loader.dart';
import '../../utils/marker_subject_utils.dart';
import '../../utils/maplibre_style_utils.dart';
import '../../widgets/art_map_view.dart';
import '../../widgets/map/panels/marker_composer.dart';
import '../../widgets/map/panels/kubus_marker_form_content_parts.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';
import '../../utils/kubus_color_roles.dart';

class MarkerEditorView extends StatefulWidget {
  const MarkerEditorView({
    super.key,
    required this.marker,
    required this.isNew,
    this.showHeader = false,
    this.onClose,
    this.onSaved,
    this.onDeleted,
  });

  final ArtMarker? marker;
  final bool isNew;
  final bool showHeader;
  final VoidCallback? onClose;
  final ValueChanged<ArtMarker>? onSaved;
  final VoidCallback? onDeleted;

  @override
  State<MarkerEditorView> createState() => _MarkerEditorViewState();
}

class _MarkerEditorViewState extends State<MarkerEditorView> {
  static const LatLng _defaultCenter = LatLng(46.056946, 14.505751);
  static const String _editorSourceId = 'kubus_marker_editor_position';
  static const String _editorLayerId = 'kubus_marker_editor_position_layer';

  final _formKey = GlobalKey<FormState>();
  ml.MapLibreMapController? _mapController;
  bool _styleReady = false;
  bool _styleInitializationInProgress = false;
  late LatLng _position;

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _categoryController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final TextEditingController _activationRadiusController;

  ArtMarkerType _markerType = ArtMarkerType.artwork;
  bool _isPublic = true;
  bool _isActive = true;
  bool _requiresProximity = true;
  bool _isCommunity = false;
  bool _saving = false;
  late final String _draftClientNonce = TelemetryUuid.v4();
  final Set<String> _deleteDialogOpenMarkerIds = <String>{};
  final Set<String> _deleteInFlightMarkerIds = <String>{};
  Uint8List? _coverImageBytes;
  String? _coverImageFileName;
  String? _coverImageFileType;
  String? _existingCoverImageUrl;

  MarkerSubjectData? _subjectData;
  Map<MarkerSubjectType, List<MarkerSubjectOption>> _subjectOptionsByType =
      const <MarkerSubjectType, List<MarkerSubjectOption>>{};
  List<Artwork> _arEnabledArtworks = const <Artwork>[];
  late final Set<MarkerSubjectType> _allowedSubjectTypes;
  late final Set<ArtMarkerType> _allowedMarkerTypes;
  MarkerSubjectType _subjectType = MarkerSubjectType.artwork;
  MarkerSubjectOption? _subject;
  Artwork? _linkedArtwork;
  String? _linkedArtworkId;
  bool _linkedArtworkCleared = false;
  bool _refreshingSubjects = false;

  @override
  void initState() {
    super.initState();

    final marker = widget.marker;
    final position =
        marker?.hasValidPosition == true ? marker!.position : _defaultCenter;
    _position = position;

    _nameController = TextEditingController(text: marker?.name ?? '');
    _descriptionController =
        TextEditingController(text: marker?.description ?? '');
    _categoryController = TextEditingController(text: marker?.category ?? '');
    _latController =
        TextEditingController(text: position.latitude.toStringAsFixed(6));
    _lngController =
        TextEditingController(text: position.longitude.toStringAsFixed(6));
    _activationRadiusController = TextEditingController(
        text: (marker?.activationRadius ?? 50).toStringAsFixed(0));

    _markerType = marker?.type ?? ArtMarkerType.artwork;
    _isPublic = marker?.isPublic ?? true;
    _isActive = marker?.isActive ?? true;
    _requiresProximity = marker?.requiresProximity ?? true;
    _isCommunity = _readCommunityFlag(marker?.metadata);
    _existingCoverImageUrl = _readCoverImageUrl(marker?.metadata);

    _allowedSubjectTypes =
        Set<MarkerSubjectType>.from(MarkerSubjectType.values);
    _allowedMarkerTypes = Set<ArtMarkerType>.from(ArtMarkerType.values);
    if (!AppConfig.isFeatureEnabled('streetArtMarkers')) {
      _allowedSubjectTypes.remove(MarkerSubjectType.streetArt);
      _allowedMarkerTypes.remove(ArtMarkerType.streetArt);
    }

    _bootstrapSubjects(marker);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshSubjects(force: true));
    });
  }

  @override
  void dispose() {
    _mapController = null;
    _styleReady = false;
    _nameController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _activationRadiusController.dispose();
    super.dispose();
  }

  bool _validateLatLng(double lat, double lng) =>
      lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;

  bool _readCommunityFlag(Map<String, dynamic>? metadata) {
    final raw = metadata?['isCommunity'] ?? metadata?['community'];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      return normalized == 'true' ||
          normalized == '1' ||
          normalized == 'yes' ||
          normalized == 'community';
    }
    return false;
  }

  String? _readCoverImageUrl(Map<String, dynamic>? metadata) {
    final raw = metadata?['coverImageUrl'] ?? metadata?['cover_image_url'];
    if (raw == null) return null;
    final value = raw.toString().trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _pickCoverImage() async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;

    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (!mounted) return;

    final file = picked?.files.single;
    final bytes = file?.bytes;
    if (bytes == null || bytes.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final fileName = (file?.name ?? '').trim().isEmpty
        ? 'street-art-cover.png'
        : file!.name.trim();

    setState(() {
      _coverImageBytes = bytes;
      _coverImageFileName = fileName;
      _coverImageFileType = _resolveImageMimeType(fileName);
    });
  }

  void _clearCoverImageSelection() {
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

  bool get _isStreetArtSelection =>
      _subjectType == MarkerSubjectType.streetArt ||
      _markerType == ArtMarkerType.streetArt;

  void _updatePositionFromFields() {
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    if (lat == null || lng == null) return;
    if (!_validateLatLng(lat, lng)) return;
    setState(() => _position = LatLng(lat, lng));
    unawaited(_syncEditorPositionOnMap());
    unawaited(_moveCameraTo(_position));
  }

  String _hexRgb(Color color) {
    return MapLibreStyleUtils.hexRgb(color);
  }

  Future<void> _handleMapStyleLoaded({
    required ColorScheme scheme,
  }) async {
    final controller = _mapController;
    if (controller == null) return;

    if (_styleInitializationInProgress) return;
    _styleInitializationInProgress = true;
    _styleReady = false;

    try {
      final Set<String> existingLayerIds = <String>{};
      try {
        final raw = await controller.getLayerIds();
        for (final id in raw) {
          if (id is String) existingLayerIds.add(id);
        }
      } catch (_) {}

      Future<void> safeRemoveLayer(String id) async {
        if (!existingLayerIds.contains(id)) return;
        try {
          await controller.removeLayer(id);
        } catch (_) {}
        existingLayerIds.remove(id);
      }

      await safeRemoveLayer(_editorLayerId);
      try {
        await controller.removeSource(_editorSourceId);
      } catch (_) {}

      await controller.addGeoJsonSource(
        _editorSourceId,
        _editorPositionCollection(_position),
        promoteId: 'id',
      );

      await controller.addCircleLayer(
        _editorSourceId,
        _editorLayerId,
        ml.CircleLayerProperties(
          circleRadius: 7,
          circleColor: _hexRgb(scheme.primary),
          circleOpacity: 1.0,
          circleStrokeWidth: 2,
          circleStrokeColor: _hexRgb(scheme.surface),
        ),
      );

      if (!mounted) return;
      _styleReady = true;
    } finally {
      _styleInitializationInProgress = false;
    }
  }

  Map<String, dynamic> _editorPositionCollection(LatLng position) {
    return <String, dynamic>{
      'type': 'FeatureCollection',
      'features': <dynamic>[
        <String, dynamic>{
          'type': 'Feature',
          'id': 'editor',
          'properties': const <String, dynamic>{'id': 'editor'},
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <double>[position.longitude, position.latitude],
          },
        },
      ],
    };
  }

  Future<void> _syncEditorPositionOnMap() async {
    final controller = _mapController;
    if (controller == null || !_styleReady) return;

    await controller.setGeoJsonSource(
      _editorSourceId,
      _editorPositionCollection(_position),
    );
  }

  Future<void> _moveCameraTo(LatLng target) async {
    final controller = _mapController;
    if (controller == null || !_styleReady) return;

    await controller.animateCamera(
      ml.CameraUpdate.newCameraPosition(
        ml.CameraPosition(
          target: ml.LatLng(target.latitude, target.longitude),
          zoom: 15,
          tilt:
              controller.cameraPosition?.tilt ?? MapViewModePrefs.initialPitch,
          bearing: controller.cameraPosition?.bearing ??
              MapViewModePrefs.initialBearing,
        ),
      ),
      duration: const Duration(milliseconds: 240),
    );
  }

  MarkerSubjectType _parseSubjectType(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final type in _allowedSubjectTypes) {
      if (type.name == normalized) return type;
    }
    if (normalized.contains('exhibition')) return MarkerSubjectType.exhibition;
    if (normalized.contains('institution')) {
      return MarkerSubjectType.institution;
    }
    if (normalized.contains('event')) return MarkerSubjectType.event;
    if (normalized.contains('group') ||
        normalized.contains('dao') ||
        normalized.contains('residency')) {
      return MarkerSubjectType.group;
    }
    if (normalized.contains('art')) return MarkerSubjectType.artwork;
    return MarkerSubjectType.misc;
  }

  bool _subjectSelectionRequired(MarkerSubjectType type) =>
      type != MarkerSubjectType.misc && type != MarkerSubjectType.streetArt;

  bool _showOptionalArAsset(MarkerSubjectType type) =>
      type != MarkerSubjectType.artwork &&
      type != MarkerSubjectType.misc &&
      type != MarkerSubjectType.streetArt;

  static const int _subjectSubtitleMetadataMaxLength = 600;

  String _truncateMetadataText(String input, int maxLength) {
    if (input.length <= maxLength) return input;
    return input.substring(0, maxLength).trimRight();
  }

  Map<MarkerSubjectType, List<MarkerSubjectOption>> _buildOptions(
      MarkerSubjectData data) {
    return {
      for (final type in _allowedSubjectTypes)
        type: buildSubjectOptions(
          type: type,
          artworks: data.artworks,
          exhibitions: data.exhibitions,
          institutions: data.institutions,
          events: data.events,
          delegates: data.delegates,
          locale: Localizations.localeOf(context).toLanguageTag(),
        ),
    };
  }

  void _bootstrapSubjects(ArtMarker? marker) {
    try {
      final loader = MarkerSubjectLoader(context);
      final snapshot = loader.snapshot();
      _subjectData = snapshot;
      _subjectOptionsByType = _buildOptions(snapshot);
      _arEnabledArtworks =
          snapshot.artworks.where(artworkSupportsAR).toList(growable: false);

      final requestedType = _parseSubjectType(marker?.subjectType);
      final resolvedType = requestedType == MarkerSubjectType.misc &&
              (marker?.artworkId ?? '').trim().isNotEmpty
          ? MarkerSubjectType.artwork
          : requestedType;
      final MarkerSubjectType preferredNewType =
          _allowedSubjectTypes.contains(MarkerSubjectType.streetArt)
              ? MarkerSubjectType.streetArt
              : MarkerSubjectType.artwork;
      final initialType = widget.isNew ? preferredNewType : resolvedType;
      _subjectType = _allowedSubjectTypes.contains(initialType)
          ? initialType
          : (_allowedSubjectTypes.contains(MarkerSubjectType.artwork)
              ? MarkerSubjectType.artwork
              : _allowedSubjectTypes.first);
      if (widget.isNew && _subjectType == MarkerSubjectType.streetArt) {
        _isCommunity = true;
      }

      final options =
          _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
      final subjectIdCandidate = (marker?.subjectId ?? '').trim().isNotEmpty
          ? marker!.subjectId!.trim()
          : ((marker?.artworkId ?? '').trim().isNotEmpty &&
                  _subjectType == MarkerSubjectType.artwork)
              ? marker!.artworkId!.trim()
              : null;

      _subject = subjectIdCandidate == null
          ? (options.isNotEmpty ? options.first : null)
          : options
                  .where((o) => o.id == subjectIdCandidate)
                  .cast<MarkerSubjectOption?>()
                  .firstOrNull ??
              (options.isNotEmpty ? options.first : null);

      if (widget.isNew) {
        _markerType = _subjectType.defaultMarkerType;
        if (_categoryController.text.trim().isEmpty) {
          _categoryController.text = _subjectType.defaultCategory;
        }
      }

      if (widget.isNew && _subject != null) {
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = _subject!.title;
        }
        if (_descriptionController.text.trim().isEmpty &&
            _subject!.subtitle.trim().isNotEmpty) {
          _descriptionController.text = _subject!.subtitle;
        }
      }

      if (_subjectType == MarkerSubjectType.artwork) {
        final selectedArtworkId = _subject?.id ?? marker?.artworkId;
        _linkedArtworkId = (selectedArtworkId ?? '').trim().isEmpty
            ? null
            : selectedArtworkId!.trim();
        _linkedArtwork = findArtworkById(snapshot.artworks, _linkedArtworkId);
      } else {
        _linkedArtworkId = (marker?.artworkId ?? '').trim().isEmpty
            ? null
            : marker!.artworkId!.trim();
        _linkedArtwork = findArtworkById(_arEnabledArtworks, _linkedArtworkId);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('MarkerEditorView: bootstrapSubjects failed: $e');
      }
    }
  }

  Future<void> _refreshSubjects({bool force = false}) async {
    if (_refreshingSubjects && !force) return;
    setState(() => _refreshingSubjects = true);
    try {
      final loader = MarkerSubjectLoader(context);
      final fresh = await loader.refresh(force: force);
      if (!mounted) return;
      final next = fresh ?? loader.snapshot();
      _subjectData = next;
      _subjectOptionsByType = _buildOptions(next);
      _arEnabledArtworks =
          next.artworks.where(artworkSupportsAR).toList(growable: false);

      final options =
          _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
      if (_subject != null && !options.any((o) => o.id == _subject!.id)) {
        _subject = options.isNotEmpty ? options.first : null;
      }

      if (_subjectType == MarkerSubjectType.artwork) {
        final selectedArtworkId = _subject?.id ?? _linkedArtworkId;
        _linkedArtworkId = (selectedArtworkId ?? '').trim().isNotEmpty
            ? selectedArtworkId!.trim()
            : null;
        _linkedArtwork = findArtworkById(next.artworks, _linkedArtworkId);
      } else if (!_linkedArtworkCleared) {
        final keepId = _linkedArtwork?.id ?? _linkedArtworkId;
        _linkedArtworkId =
            (keepId ?? '').trim().isNotEmpty ? keepId!.trim() : null;
        _linkedArtwork = findArtworkById(_arEnabledArtworks, _linkedArtworkId);
      } else {
        _linkedArtwork = null;
        _linkedArtworkId = null;
      }

      setState(() {});
    } catch (e) {
      if (kDebugMode) {
        debugPrint('MarkerEditorView: refreshSubjects failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _refreshingSubjects = false);
      }
    }
  }

  void _applySubjectType(MarkerSubjectType type) {
    setState(() {
      _subjectType = type;
      _markerType = type.defaultMarkerType;
      if (type == MarkerSubjectType.streetArt) {
        _isCommunity = true;
      }
      _categoryController.text = type.defaultCategory;

      final options =
          _subjectOptionsByType[type] ?? const <MarkerSubjectOption>[];
      _subject = options.isNotEmpty ? options.first : null;

      if (type == MarkerSubjectType.artwork) {
        _linkedArtworkCleared = false;
        _linkedArtworkId = _subject?.id;
        _linkedArtwork = findArtworkById(
            _subjectData?.artworks ?? const <Artwork>[], _linkedArtworkId);
      } else {
        _linkedArtworkCleared = false;
        _linkedArtwork = null;
        _linkedArtworkId = null;
      }

      if (_subject != null) {
        if (_nameController.text.trim().isEmpty) {
          _nameController.text = _subject!.title;
        }
        if (_descriptionController.text.trim().isEmpty &&
            _subject!.subtitle.trim().isNotEmpty) {
          _descriptionController.text = _subject!.subtitle;
        }
      }
    });
  }

  void _applySubjectSelection(MarkerSubjectOption option) {
    setState(() {
      _subject = option;
      if (_nameController.text.trim().isEmpty || widget.isNew) {
        _nameController.text = option.title;
      }
      if ((_descriptionController.text.trim().isEmpty || widget.isNew) &&
          option.subtitle.trim().isNotEmpty) {
        _descriptionController.text = option.subtitle;
      }

      if (_subjectType == MarkerSubjectType.artwork) {
        _linkedArtworkCleared = false;
        _linkedArtworkId = option.id;
        _linkedArtwork = findArtworkById(
            _subjectData?.artworks ?? const <Artwork>[], option.id);
      }
    });
  }

  Future<MarkerSubjectOption?> _pickOption({
    required AppLocalizations l10n,
    required String title,
    required String hintText,
    required List<MarkerSubjectOption> options,
    MarkerSubjectOption? selected,
  }) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    try {
      return await showAccountDialog<MarkerSubjectOption>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setStateDialog) {
              final query = controller.text.trim().toLowerCase();
              final filtered = query.isEmpty
                  ? options
                  : options
                      .where((o) =>
                          o.title.toLowerCase().contains(query) ||
                          o.subtitle.toLowerCase().contains(query))
                      .toList(growable: false);
              final c = KubusFamilyColors.of(context),
                  t = KubusFamilyType.of(context);
              return AlertDialog(
                shape: const RoundedRectangleBorder(),
                backgroundColor: c.ground,
                surfaceTintColor: c.ground,
                title: KubusWholeWords(child: Text(title, style: t.rowTitle)),
                content: SizedBox(
                  width: 520,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: controller,
                        focusNode: focusNode,
                        style: t.body,
                        decoration: InputDecoration(
                            hintText: hintText,
                            prefixIcon: const KubusIcon(KubusGlyph.search),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                                borderSide: BorderSide(color: c.ink, width: 2)),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.zero,
                                borderSide:
                                    BorderSide(color: c.active, width: 2))),
                        onChanged: (_) => setStateDialog(() {}),
                      ),
                      const SizedBox(height: 13),
                      Flexible(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  l10n.manageMarkersSearchNoResults,
                                  style: t.small,
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, index) {
                                  final option = filtered[index];
                                  final isSelected = selected?.id == option.id;
                                  return ListTile(
                                    selected: isSelected,
                                    title: Text(option.title,
                                        style: t.body,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                    subtitle: option.subtitle.trim().isEmpty
                                        ? null
                                        : Text(option.subtitle,
                                            style: t.small,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis),
                                    onTap: () =>
                                        Navigator.of(dialogContext).pop(option),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child:
                        Text(l10n.manageMarkersCancelButton, style: t.control),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      controller.dispose();
      focusNode.dispose();
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<MarkerManagementProvider>();
    final exhibitionsProvider = AppConfig.isFeatureEnabled('exhibitions')
        ? context.read<ExhibitionsProvider>()
        : null;

    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    if (lat == null || lng == null || !_validateLatLng(lat, lng)) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapMarkerDialogValidLatitudeError)));
      return;
    }

    if (_subjectSelectionRequired(_subjectType) && _subject == null) {
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.mapMarkerDialogSelectSubjectToast)));
      return;
    }

    final isStreetArtMarker = _isStreetArtSelection;
    final walletAddress = context.read<WalletProvider>().currentWalletAddress;
    String? coverImageUrl = _existingCoverImageUrl;
    if (_coverImageBytes != null && _coverImageBytes!.isNotEmpty) {
      coverImageUrl = await BackendApiService().uploadMarkerCoverImage(
        fileBytes: _coverImageBytes!,
        fileName: _coverImageFileName ?? 'street-art-cover.png',
        fileType: _coverImageFileType ?? 'image',
        walletAddress: walletAddress,
        source: widget.isNew ? 'marker_editor_create' : 'marker_editor_update',
      );

      if (!mounted) return;
      if (coverImageUrl == null || coverImageUrl.isEmpty) {
        messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.manageMarkersSaveFailed)),
        );
        return;
      }
    }

    if (isStreetArtMarker &&
        (coverImageUrl == null || coverImageUrl.trim().isEmpty)) {
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.mapMarkerDialogStreetArtCoverRequiredError),
        ),
      );
      return;
    }

    final activationRadius =
        double.tryParse(_activationRadiusController.text.trim()) ?? 50;
    final category = _categoryController.text.trim();
    final markerType = _markerType.name;
    final existingMetadata =
        widget.marker?.metadata ?? const <String, dynamic>{};
    final existingClientNonce =
        existingMetadata['clientNonce']?.toString().trim();
    final existingClientCreatedAtMs = existingMetadata['clientCreatedAtMs'];

    final artworkId = _subjectType == MarkerSubjectType.artwork
        ? _subject?.id
        : (_linkedArtwork?.id ?? _linkedArtworkId);
    final subjectSubtitleRaw = _subject?.subtitle.trim() ?? '';
    final metadata = <String, dynamic>{
      'subjectType': _subjectType.name,
      'subjectLabel': _subjectType.label,
      if (_subject != null) ...{
        'subjectId': _subject!.id,
        'subjectTitle': _subject!.title,
        if (_subjectType == MarkerSubjectType.exhibition) ...{
          'exhibitionId': _subject!.id,
          'exhibitionTitle': _subject!.title,
        },
        if (subjectSubtitleRaw.isNotEmpty)
          'subjectSubtitle': _truncateMetadataText(
            subjectSubtitleRaw,
            _subjectSubtitleMetadataMaxLength,
          ),
      },
      if ((_linkedArtwork?.id ?? _linkedArtworkId)?.trim().isNotEmpty ==
          true) ...{
        'linkedArtworkId': _linkedArtwork?.id ?? _linkedArtworkId,
        if (_linkedArtwork != null) 'linkedArtworkTitle': _linkedArtwork!.title,
      },
      if (coverImageUrl != null && coverImageUrl.trim().isNotEmpty)
        'coverImageUrl': coverImageUrl.trim(),
      if (_isCommunity) ...{
        'isCommunity': true,
        'community': 'community',
      },
      'visibility': _isPublic ? 'public' : 'private',
      'clientNonce': widget.isNew
          ? _draftClientNonce
          : ((existingClientNonce != null && existingClientNonce.isNotEmpty)
              ? existingClientNonce
              : _draftClientNonce),
      'clientCreatedAtMs':
          existingClientCreatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      if (widget.isNew) 'createdFrom': 'manage_markers',
    };

    final payload = <String, dynamic>{
      'name': _nameController.text.trim(),
      'description': _descriptionController.text.trim(),
      'category': category.isEmpty ? _subjectType.defaultCategory : category,
      // Backend DB constraint expects marker_type in {geolocation,image,qr,nfc}.
      // The app-level semantic type (artwork/event/etc.) is stored in markerType.
      'type': 'geolocation',
      'markerType': markerType,
      'latitude': lat,
      'longitude': lng,
      'artworkId': (artworkId ?? '').trim().isEmpty ? null : artworkId,
      'metadata': metadata,
      'activationRadius': activationRadius,
      'requiresProximity': _requiresProximity,
      'isPublic': _isPublic,
      'isActive': _isActive,
    };

    if (_linkedArtworkCleared) {
      payload['modelCID'] = null;
      payload['modelURL'] = null;
    } else if (_linkedArtwork != null) {
      final modelCid = (_linkedArtwork!.model3DCID ?? '').trim();
      final modelUrl = (_linkedArtwork!.model3DURL ?? '').trim();
      if (modelCid.isNotEmpty) {
        final cid = modelCid.toLowerCase();
        final isCidV0 = cid.startsWith('qm') && modelCid.length >= 46;
        // Keep client-side payload compatible with older server validators.
        // CIDv1 is supported in some environments, but CIDv0 is the safest baseline.
        if (isCidV0) payload['modelCID'] = modelCid;
      }
      if (modelUrl.isNotEmpty) {
        payload['modelURL'] = StorageConfig.resolveUrl(modelUrl) ?? modelUrl;
      }
    }

    final hasCid = (payload['modelCID'] ?? '').toString().trim().isNotEmpty;
    final hasUrl = (payload['modelURL'] ?? '').toString().trim().isNotEmpty;
    if (hasCid && hasUrl) {
      payload['storageProvider'] = 'hybrid';
    } else if (hasCid) {
      payload['storageProvider'] = 'ipfs';
    } else if (hasUrl) {
      payload['storageProvider'] = 'http';
    }

    setState(() => _saving = true);
    try {
      ArtMarker? saved;
      if (widget.isNew) {
        saved = await provider.createMarker(payload);
      } else {
        final id = widget.marker?.id;
        if (id == null || id.isEmpty) return;
        saved = await provider.updateMarker(id, payload);
      }

      if (!mounted) return;
      if (saved == null) {
        if (kDebugMode) {
          debugPrint(
            'MarkerEditorView: save returned null for markerId=${widget.marker?.id ?? '(new)'}',
          );
        }
        messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.manageMarkersSaveFailed)));
        return;
      }

      final prevMarker = widget.marker;
      final prevExhibitionId = prevMarker?.isExhibitionSubject == true
          ? (prevMarker?.subjectId ?? prevMarker?.resolvedExhibitionSummary?.id)
          : prevMarker?.resolvedExhibitionSummary?.id;
      final nextExhibitionId =
          _subjectType == MarkerSubjectType.exhibition ? _subject?.id : null;
      final nextLinkedArtworkId =
          (_linkedArtwork?.id ?? _linkedArtworkId ?? '').trim();
      final shouldSyncExhibitionLink = exhibitionsProvider != null &&
          (((prevExhibitionId ?? '').trim().isNotEmpty &&
                  prevExhibitionId != nextExhibitionId) ||
              (nextExhibitionId ?? '').trim().isNotEmpty);

      messenger.showKubusSnackBar(
        SnackBar(
            content: Text(shouldSyncExhibitionLink
                ? l10n.markerEditorSavedLinkSyncingToast
                : (widget.isNew
                    ? l10n.manageMarkersCreatedToast
                    : l10n.manageMarkersUpdatedToast))),
      );
      try {
        widget.onSaved?.call(saved);
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
              'MarkerEditorView: onSaved callback failed after successful save: $e');
        }
      }

      if (shouldSyncExhibitionLink) {
        unawaited(_syncExhibitionMarkerLinks(
          exhibitionsProvider: exhibitionsProvider,
          savedMarkerId: saved.id,
          previousExhibitionId: prevExhibitionId,
          nextExhibitionId: nextExhibitionId,
          nextLinkedArtworkId: nextLinkedArtworkId,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.manageMarkersSaveFailed)));
      if (kDebugMode) {
        debugPrint('MarkerEditorView: save failed: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _syncExhibitionMarkerLinks({
    required ExhibitionsProvider? exhibitionsProvider,
    required String savedMarkerId,
    required String? previousExhibitionId,
    required String? nextExhibitionId,
    required String nextLinkedArtworkId,
  }) async {
    final provider = exhibitionsProvider;
    if (provider == null) return;

    final prevId = (previousExhibitionId ?? '').trim();
    final nextId = (nextExhibitionId ?? '').trim();
    try {
      if (prevId.isNotEmpty && prevId != nextId) {
        await provider.unlinkExhibitionMarker(prevId, savedMarkerId);
      }

      if (nextId.isNotEmpty) {
        await provider.linkExhibitionMarkers(nextId, [savedMarkerId]);
        if (nextLinkedArtworkId.isNotEmpty) {
          await provider.linkExhibitionArtworks(nextId, [nextLinkedArtworkId]);
        }
      }
    } catch (e, stackTrace) {
      if (kDebugMode) {
        debugPrint('MarkerEditorView: exhibition link sync failed: $e');
        debugPrintStack(stackTrace: stackTrace);
      }
      if (!mounted || nextId.isEmpty) return;
      ScaffoldMessenger.of(context).showKubusSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.markerEditorLinkSyncFailedWarning,
          ),
        ),
        tone: KubusSnackBarTone.warning,
      );
    }
  }

  Future<void> _delete() async {
    final marker = widget.marker;
    if (marker == null || marker.id.isEmpty) return;
    if (_deleteDialogOpenMarkerIds.contains(marker.id) ||
        _deleteInFlightMarkerIds.contains(marker.id)) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context), t = KubusFamilyType.of(context);
    _deleteDialogOpenMarkerIds.add(marker.id);
    final confirm = await showAccountDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
          shape: const RoundedRectangleBorder(),
          backgroundColor: c.ground,
          surfaceTintColor: c.ground,
          title: KubusWholeWords(
              child: Text(l10n.manageMarkersDeleteConfirmTitle,
                  style: t.rowTitle)),
          content: Text(l10n.manageMarkersDeleteConfirmBody, style: t.body),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(l10n.manageMarkersCancelButton, style: t.control)),
            FilledButton(
                style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 48),
                        shape: const RoundedRectangleBorder())
                    .merge(kubusDestructiveStyle(dialog)),
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(l10n.manageMarkersDeleteButton,
                    style: t.control.copyWith(
                        color: KubusColorRoles.of(dialog).onDestructive))),
          ]),
    ).whenComplete(() {
      _deleteDialogOpenMarkerIds.remove(marker.id);
    });
    if (!mounted) return;
    if (confirm != true) return;
    if (_deleteInFlightMarkerIds.contains(marker.id)) return;

    _deleteInFlightMarkerIds.add(marker.id);
    setState(() => _saving = true);
    try {
      final markerProvider = context.read<MarkerManagementProvider>();
      final messenger = ScaffoldMessenger.of(context);
      final ok = await markerProvider.deleteMarker(marker.id);
      if (!mounted) return;
      if (!ok) {
        messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.manageMarkersDeleteFailed)));
        return;
      }
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.manageMarkersDeletedToast)));
      widget.onDeleted?.call();
      widget.onClose?.call();
      if (!widget.showHeader) {
        Navigator.of(context).maybePop();
      }
    } finally {
      _deleteInFlightMarkerIds.remove(marker.id);
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Shared InputDecoration matching Creator Design Kit styling
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tileProviders = context.read<TileProviders>();
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    final markerPosition =
        (lat != null && lng != null && _validateLatLng(lat, lng))
            ? LatLng(lat, lng)
            : _position;

    final subjectTypeLabel = markerSubjectLabel(l10n, _subjectType);
    final subjectOptions =
        _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
    final requiredSubject = _subjectSelectionRequired(_subjectType);
    final t = KubusFamilyType.of(context);
    return AbsorbPointer(
        absorbing: _saving,
        child: MarkerComposer(
            formKey: _formKey,
            close: widget.showHeader ? widget.onClose : null,
            onDelete: widget.isNew ? null : _delete,
            subject: _subjectType,
            types: _allowedSubjectTypes,
            changeSubject: _applySubjectType,
            layer: _markerType,
            layers: _allowedMarkerTypes,
            changeLayer: (value) => setState(() => _markerType = value),
            title: _nameController,
            description: _descriptionController,
            category: _categoryController,
            link: MarkerDisclosure(
                key: ValueKey(_subjectType),
                label: l10n.mapMarkerLinkExisting,
                open: requiredSubject,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(l10n.mapMarkerDialogAttachHint,
                                style: t.small)),
                        MarkerRefresh(
                            refreshing: _refreshingSubjects,
                            refresh: () => _refreshSubjects(force: true))
                      ]),
                      if (!requiredSubject)
                        MarkerLinkOptions(
                            types: _allowedSubjectTypes,
                            select: _applySubjectType),
                      if (requiredSubject)
                        if (subjectOptions.isEmpty)
                          Text(
                              l10n.mapMarkerDialogNoSubjectsAvailable(
                                  subjectTypeLabel),
                              style: t.body)
                        else
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                  _subject?.title ??
                                      l10n.mapMarkerDialogSelectSubjectToast,
                                  style: t.control),
                              subtitle: _subject == null
                                  ? null
                                  : Text(_subject!.subtitle, style: t.small),
                              onTap: () async {
                                final picked = await _pickOption(
                                  l10n: l10n,
                                  title: l10n.manageMarkersPickSubjectTitle(
                                      subjectTypeLabel),
                                  hintText:
                                      l10n.manageMarkersSearchSubjectsHint,
                                  options: subjectOptions,
                                  selected: _subject,
                                );
                                if (!mounted || picked == null) return;
                                _applySubjectSelection(picked);
                              })
                      else
                        Text(
                            _isStreetArtSelection
                                ? l10n.mapMarkerDialogStreetArtHint
                                : l10n.mapMarkerDialogMiscHint,
                            style: t.body),
                      if (_showOptionalArAsset(_subjectType))
                        if (_arEnabledArtworks.isEmpty)
                          Text(l10n.mapMarkerDialogNoArEnabledArtworksHint,
                              style: t.body)
                        else
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                  _linkedArtwork?.title ??
                                      l10n.manageMarkersPickArAssetPlaceholder,
                                  style: t.control),
                              subtitle: Text(
                                  l10n.mapMarkerDialogLinkedArAssetTitle,
                                  style: t.small),
                              trailing: (_linkedArtworkId ?? '').isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: l10n
                                          .manageMarkersClearSelectionTooltip,
                                      icon: const KubusIcon(KubusGlyph.close),
                                      onPressed: () => setState(() {
                                            _linkedArtworkCleared = true;
                                            _linkedArtwork = null;
                                            _linkedArtworkId = null;
                                          })),
                              onTap: () async {
                                final options = _arEnabledArtworks
                                    .map(
                                      (a) => MarkerSubjectOption(
                                        type: MarkerSubjectType.artwork,
                                        id: a.id,
                                        title: a.title,
                                        subtitle: a.description,
                                      ),
                                    )
                                    .toList(growable: false);
                                final selected = (_linkedArtworkId ?? '')
                                        .trim()
                                        .isEmpty
                                    ? null
                                    : options
                                        .where((o) => o.id == _linkedArtworkId)
                                        .cast<MarkerSubjectOption?>()
                                        .firstOrNull;

                                final picked = await _pickOption(
                                  l10n: l10n,
                                  title: l10n.manageMarkersPickArAssetTitle,
                                  hintText:
                                      l10n.manageMarkersSearchArAssetsHint,
                                  options: options,
                                  selected: selected,
                                );
                                if (!mounted || picked == null) return;
                                setState(() {
                                  _linkedArtworkCleared = false;
                                  _linkedArtworkId = picked.id;
                                  _linkedArtwork = findArtworkById(
                                      _arEnabledArtworks, picked.id);
                                });
                              }),
                    ])),
            cover: _isStreetArtSelection
                ? MarkerCover(
                    bytes: _coverImageBytes,
                    pick: _pickCoverImage,
                    remove: _clearCoverImageSelection,
                    existing: _existingCoverImageUrl == null
                        ? null
                        : Image.network(
                            StorageConfig.resolveUrl(_existingCoverImageUrl!) ??
                                _existingCoverImageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink()))
                : null,
            placement: ArtMapView(
              initialCenter: markerPosition,
              initialZoom: 15,
              minZoom: 3,
              maxZoom: 24,
              isDarkMode: isDarkMode,
              styleAsset: tileProviders.mapStyleAsset(isDarkMode: isDarkMode),
              onMapCreated: (controller) {
                _mapController = controller;
                _styleReady = false;
              },
              onStyleLoaded: () {
                unawaited(
                  _handleMapStyleLoaded(
                    scheme: scheme,
                  ).then((_) => _syncEditorPositionOnMap()),
                );
              },
              onMapClick: (_, point) {
                setState(() {
                  _position = point;
                  _latController.text = point.latitude.toStringAsFixed(6);
                  _lngController.text = point.longitude.toStringAsFixed(6);
                });
                unawaited(_syncEditorPositionOnMap());
              },
              rotateGesturesEnabled: false,
              compassEnabled: false,
            ),
            coordinates: markerCoordinateText(markerPosition),
            manual: MarkerCoordinates(
                lat: _latController,
                lng: _lngController,
                onChanged: (_) => _updatePositionFromFields()),
            radius: _activationRadiusController,
            flags: markerFlags(l10n,
                active: _isActive,
                public: _isPublic,
                community: _isCommunity,
                proximity: _requiresProximity,
                publish: (v) => setState(() => _isActive = v),
                visibility: (v) => setState(() => _isPublic = v),
                collaborate: (v) => setState(() => _isCommunity = v),
                requireNearby: (v) => setState(() => _requiresProximity = v)),
            submitLabel:
                widget.isNew ? l10n.mapMarkerAdd : l10n.manageMarkersSaveButton,
            submit: _save));
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
