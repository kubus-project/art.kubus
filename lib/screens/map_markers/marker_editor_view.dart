import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/map_marker_subject.dart';
import '../../features/map/shared/marker_signer_ready.dart';
import '../../providers/exhibitions_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../providers/wallet_provider.dart';
import '../../widgets/inline_loading.dart';
import '../../services/backend_api_service.dart';
import '../../services/storage_config.dart';
import '../../services/telemetry/telemetry_uuid.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/map_marker_subject_loader.dart';
import '../../utils/marker_subject_utils.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/creator/flat/creator_frame.dart';
import '../../widgets/creator/flat/creator_place_map.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/map/panels/marker_composer.dart';
import '../../widgets/map/panels/kubus_marker_form_content_parts.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/glass_components.dart';
import '../../utils/kubus_color_roles.dart';
import '../../widgets/map/marker_model.dart';

class MarkerEditorView extends StatefulWidget {
  const MarkerEditorView({
    super.key,
    required this.marker,
    required this.isNew,
    this.hosted = false,
    this.onClose,
    this.onSaved,
    this.onDeleted,
  });

  final ArtMarker? marker;
  final bool isNew;

  /// The editor is inside the own-markers list instead of owning a page.
  final bool hosted;
  final VoidCallback? onClose;
  final ValueChanged<ArtMarker>? onSaved;
  final VoidCallback? onDeleted;

  @override
  State<MarkerEditorView> createState() => _MarkerEditorViewState();
}

class _MarkerEditorViewState extends State<MarkerEditorView> {
  static const LatLng _defaultCenter = LatLng(46.056946, 14.505751);

  final _formKey = GlobalKey<FormState>();
  late LatLng _position;

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _categoryController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;
  late final TextEditingController _activationRadiusController;
  late final TextEditingController _artistNameController;
  late final TextEditingController _imageAuthorController;
  late final TextEditingController _imageLicenseController;

  ArtMarkerType _markerType = ArtMarkerType.artwork;
  bool _isPublic = true;
  bool _isActive = true;
  bool _requiresProximity = true;
  bool _isCommunity = false;
  bool _saving = false;
  bool _deleteFailed = false;
  int _reveal = 0;
  bool _subjectsStarted = false;
  bool _markerSignerPrepareStarted = false;
  bool _markerSignerReady = false;
  bool Function()? _markerEditorAccountStillCurrent;
  late final String _draftClientNonce = TelemetryUuid.v4();
  late String _savedSnapshot;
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
  bool _subjectTypeChanged = false;
  bool _subjectSelectionChanged = false;
  bool _linkedArtworkChanged = false;
  bool _refreshingSubjects = false;
  final Map<TextEditingController, String> _subjectFilled = {};
  String? _markerVariantKey;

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
    // The marker reads every spelling its record may have been saved with.
    _artistNameController =
        TextEditingController(text: marker?.artistName ?? '');
    _imageAuthorController =
        TextEditingController(text: marker?.imageAuthor ?? '');
    _imageLicenseController =
        TextEditingController(text: marker?.imageLicense ?? '');

    _markerType = marker?.type ?? ArtMarkerType.artwork;
    _isPublic = marker?.isPublic ?? true;
    _isActive = marker?.isActive ?? true;
    _requiresProximity = marker?.requiresProximity ?? true;
    _isCommunity = _readCommunityFlag(marker?.metadata);
    _existingCoverImageUrl = _readCoverImageUrl(marker?.metadata);
    if (marker?.type == ArtMarkerType.institution) {
      final resolved = MarkerModel.forMarker(marker!).key;
      final dash = resolved.lastIndexOf('-');
      final stem = dash < 0 ? '' : resolved.substring(0, dash);
      if (stem == 'institution' || stem == 'artsCentre') {
        _markerVariantKey = resolved;
      }
    }

    _allowedSubjectTypes =
        Set<MarkerSubjectType>.from(MarkerSubjectType.values);
    _allowedMarkerTypes = Set<ArtMarkerType>.from(ArtMarkerType.values);
    if (!AppConfig.isFeatureEnabled('streetArtMarkers')) {
      _allowedSubjectTypes.remove(MarkerSubjectType.streetArt);
      _allowedMarkerTypes.remove(ArtMarkerType.streetArt);
    }
  }

  /// The subject options are written in the page's language, which cannot be
  /// read before the first dependencies are in place.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.isNew && !_markerSignerPrepareStarted) {
      _markerSignerPrepareStarted = true;
      _markerEditorAccountStillCurrent = kubusSameAccount(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_prepareNewMarkerSigner());
      });
    }
    if (_subjectsStarted) return;
    _subjectsStarted = true;
    _bootstrapSubjects(widget.marker);
    _savedSnapshot = _currentSnapshot();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refreshSubjects(force: true));
    });
  }

  Future<void> _prepareNewMarkerSigner() async {
    final accountStillCurrent = _markerEditorAccountStillCurrent;
    if (accountStillCurrent == null || !accountStillCurrent()) return;
    final ready = await ensureMarkerSignerReady(
      context,
      // Back during the wait ends it: nothing is said on the page left behind.
      isAccountCurrent: () =>
          accountStillCurrent() && kubusRouteIsOpen(context),
    );
    if (!mounted || !accountStillCurrent()) return;
    if (!ready) {
      _closeNewMarkerEditor();
      return;
    }
    setState(() => _markerSignerReady = true);
  }

  /// A place that already stands is changed and deleted by the same signature
  /// that put it there. The words typed so far stay on the page.
  Future<bool> _signerReadyForChange() async {
    final sameAccount = kubusSameAccount(context);
    final ready = await ensureMarkerSignerReady(context, editing: true);
    return ready && mounted && sameAccount();
  }

  void _closeNewMarkerEditor() {
    if (widget.hosted) {
      widget.onClose?.call();
      return;
    }
    closeKubusRoute(context);
  }

  void _handleEditorAccountChange(
      BuildContext changedContext, bool hadAccount) {
    if (!widget.isNew || !hadAccount || !mounted) return;
    _closeNewMarkerEditor();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _activationRadiusController.dispose();
    _artistNameController.dispose();
    _imageAuthorController.dispose();
    _imageLicenseController.dispose();
    super.dispose();
  }

  String _currentSnapshot() => <Object?>[
        _nameController.text,
        _descriptionController.text,
        _categoryController.text,
        _latController.text,
        _lngController.text,
        _activationRadiusController.text,
        _artistNameController.text,
        _imageAuthorController.text,
        _imageLicenseController.text,
        _markerType,
        _isPublic,
        _isActive,
        _requiresProximity,
        _isCommunity,
        _subjectType,
        _subject?.id,
        _linkedArtworkId,
        _linkedArtworkCleared,
        _coverImageFileName,
        _coverImageFileType,
        _coverImageBytes == null ? null : identityHashCode(_coverImageBytes),
        _markerVariantKey,
      ].join('\u001f');

  bool _subjectFieldEdited(TextEditingController field) =>
      field.text.trim() != (_subjectFilled[field] ?? '').trim();

  void _fillSubjectField(TextEditingController field, String value) {
    if (_subjectFieldEdited(field)) return;
    field.text = value;
    _subjectFilled[field] = value;
  }

  void _fillFromSubject(MarkerSubjectOption option) {
    _fillSubjectField(_nameController, option.title);
    _fillSubjectField(
      _descriptionController,
      option.subtitle.trim().isNotEmpty
          ? option.subtitle
          : AppLocalizations.of(context)!
              .mapMarkerDialogMarkerForTitle(option.title),
    );
  }

  bool get _dirty => _currentSnapshot() != _savedSnapshot;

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
    // Closing the picker without a choice is no failure.
    if (!mounted || picked == null) return;

    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.commonActionFailedToast)),
      );
      return;
    }

    final fileName =
        file.name.trim().isEmpty ? 'street-art-cover.png' : file.name.trim();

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

  void _setPosition(LatLng point) {
    setState(() {
      _position = point;
      _latController.text = point.latitude.toStringAsFixed(6);
      _lngController.text = point.longitude.toStringAsFixed(6);
    });
  }

  MarkerSubjectType _parseSubjectType(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    final compact = normalized.replaceAll(RegExp(r'[^a-z0-9]'), '');
    for (final type in _allowedSubjectTypes) {
      if (type.name.toLowerCase() == compact) return type;
    }
    if (normalized.contains('exhibition')) return MarkerSubjectType.exhibition;
    if (normalized.contains('institution')) {
      return MarkerSubjectType.institution;
    }
    if (normalized.contains('event')) return MarkerSubjectType.event;
    if (normalized.contains('street') && normalized.contains('art')) {
      return MarkerSubjectType.streetArt;
    }
    if (normalized.contains('group') ||
        normalized.contains('dao') ||
        normalized.contains('residency')) {
      return MarkerSubjectType.group;
    }
    if (normalized.contains('art')) return MarkerSubjectType.artwork;
    return MarkerSubjectType.misc;
  }

  MarkerSubjectType _subjectTypeForMarkerType(ArtMarkerType? type) {
    switch (type) {
      case ArtMarkerType.artwork:
        return MarkerSubjectType.artwork;
      case ArtMarkerType.streetArt:
        return MarkerSubjectType.streetArt;
      case ArtMarkerType.exhibition:
        return MarkerSubjectType.exhibition;
      case ArtMarkerType.institution:
        return MarkerSubjectType.institution;
      case ArtMarkerType.event:
        return MarkerSubjectType.event;
      case ArtMarkerType.residency:
        return MarkerSubjectType.group;
      case ArtMarkerType.drop:
      case ArtMarkerType.experience:
      case ArtMarkerType.other:
        return MarkerSubjectType.misc;
      case null:
        return MarkerSubjectType.artwork;
    }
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
    // The marker's own kind stands even when the records to link do not load.
    final storedSubjectType = marker?.subjectType?.trim() ?? '';
    _subjectType = widget.isNew
        ? MarkerSubjectType.artwork
        : storedSubjectType.isNotEmpty
            ? _parseSubjectType(storedSubjectType)
            : _subjectTypeForMarkerType(marker?.type);
    if (!widget.isNew) _allowedSubjectTypes.add(_subjectType);
    try {
      final loader = MarkerSubjectLoader(context);
      final snapshot = loader.snapshot();
      _subjectData = snapshot;
      _subjectOptionsByType = _buildOptions(snapshot);
      _arEnabledArtworks =
          snapshot.artworks.where(artworkSupportsAR).toList(growable: false);

      final options =
          _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
      final subjectIdCandidate = (marker?.subjectId ?? '').trim().isNotEmpty
          ? marker!.subjectId!.trim()
          : ((marker?.artworkId ?? '').trim().isNotEmpty &&
                  _subjectType == MarkerSubjectType.artwork)
              ? marker!.artworkId!.trim()
              : null;

      final storedOption = subjectIdCandidate == null
          ? null
          : options
              .where((option) => option.id == subjectIdCandidate)
              .firstOrNull;
      _subject = storedOption ?? (widget.isNew ? options.firstOrNull : null);

      if (widget.isNew) {
        _markerType = _subjectType.defaultMarkerType;
        if (_categoryController.text.trim().isEmpty) {
          _categoryController.text = _subjectType.defaultCategory;
        }
      }

      if (widget.isNew && _subject != null) {
        _fillFromSubject(_subject!);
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

  /// The record this marker was already linked to, by the marker's own word,
  /// while the person has not chosen another.
  String? get _storedSubjectId {
    if (widget.isNew || _subjectTypeChanged || _subjectSelectionChanged) {
      return null;
    }
    final marker = widget.marker;
    final subjectId = (marker?.subjectId ?? '').trim();
    if (subjectId.isNotEmpty) return subjectId;
    final artworkId = (marker?.artworkId ?? '').trim();
    return _subjectType == MarkerSubjectType.artwork && artworkId.isNotEmpty
        ? artworkId
        : null;
  }

  Future<void> _refreshSubjects({bool force = false}) async {
    if (_refreshingSubjects && !force) return;
    setState(() => _refreshingSubjects = true);
    try {
      final loader = MarkerSubjectLoader(context);
      final fresh = await loader.refresh(force: force);
      if (!mounted) return;
      final next = fresh ?? loader.snapshot();
      final untouched = !_dirty;
      _subjectData = next;
      _subjectOptionsByType = _buildOptions(next);
      _arEnabledArtworks =
          next.artworks.where(artworkSupportsAR).toList(growable: false);

      final options =
          _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
      if (_subject != null && !options.any((o) => o.id == _subject!.id)) {
        _subject = widget.isNew ? options.firstOrNull : null;
      }
      final storedId = _storedSubjectId;
      if (_subject == null && storedId != null) {
        _subject = options.where((o) => o.id == storedId).firstOrNull;
      }
      // The first works can arrive after the page: an untouched new marker
      // then starts with the first one, as if they had been there.
      if (_subject == null && widget.isNew && untouched) {
        _subject = options.firstOrNull;
      }
      // A marker that stands already keeps its words when a list is read.
      if (widget.isNew && _subject != null) _fillFromSubject(_subject!);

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

      // What a read filled in is not the person's change.
      if (untouched) _savedSnapshot = _currentSnapshot();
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
      _subjectTypeChanged = _subjectTypeChanged || type != _subjectType;
      _subjectType = type;
      _markerType = type.defaultMarkerType;
      if (type == MarkerSubjectType.institution && _markerVariantKey == null) {
        _markerVariantKey = 'institution-1';
      }
      if (type == MarkerSubjectType.streetArt) {
        _isCommunity = true;
      }
      _categoryController.text = type.defaultCategory;

      final options =
          _subjectOptionsByType[type] ?? const <MarkerSubjectOption>[];
      _subject = widget.isNew ? options.firstOrNull : null;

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

      if (_subject != null) _fillFromSubject(_subject!);
    });
  }

  void _applySubjectSelection(MarkerSubjectOption option) {
    if (_subject?.id == option.id) return;
    setState(() {
      _subjectSelectionChanged = true;
      _subject = option;
      _fillFromSubject(option);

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
      // Only a marker whose link was not touched may be saved without one.
      if (widget.isNew || _subjectTypeChanged || _subjectSelectionChanged) {
        messenger.showKubusSnackBar(
            SnackBar(content: Text(l10n.mapMarkerDialogSelectSubjectToast)));
        return;
      }
    }

    final isStreetArtMarker = _isStreetArtSelection;
    if (isStreetArtMarker && _imageAuthorController.text.trim().isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerDialogImageAuthorRequiredError)),
      );
      return;
    }
    if (isStreetArtMarker && _imageLicenseController.text.trim().isEmpty) {
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.mapMarkerDialogImageLicenseRequiredError)),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      if (widget.isNew) {
        final accountStillCurrent = _markerEditorAccountStillCurrent;
        if (accountStillCurrent == null || !accountStillCurrent()) return;
        final signerReady = await ensureMarkerSignerReady(
          context,
          isAccountCurrent: accountStillCurrent,
        );
        if (!mounted || !accountStillCurrent()) return;
        if (!signerReady) return;
      } else {
        final signerReady = await _signerReadyForChange();
        if (!mounted || !signerReady) return;
      }

      String? coverImageUrl = _existingCoverImageUrl;
      if (_coverImageBytes != null && _coverImageBytes!.isNotEmpty) {
        coverImageUrl = await BackendApiService().uploadMarkerCoverImage(
          fileBytes: _coverImageBytes!,
          fileName: _coverImageFileName ?? 'street-art-cover.png',
          fileType: _coverImageFileType ?? 'image',
          walletAddress: context.read<WalletProvider>().currentWalletAddress,
          source:
              widget.isNew ? 'marker_editor_create' : 'marker_editor_update',
        );

        if (!mounted ||
            (widget.isNew &&
                !(_markerEditorAccountStillCurrent?.call() ?? false))) {
          return;
        }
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

      final keepExistingArtworkId = !widget.isNew &&
          !_subjectTypeChanged &&
          !_subjectSelectionChanged &&
          !_linkedArtworkChanged &&
          !_linkedArtworkCleared;
      final artworkId = keepExistingArtworkId
          ? widget.marker?.artworkId
          : _subjectType == MarkerSubjectType.artwork
              ? (_subject?.id ?? _linkedArtworkId)
              : (_linkedArtwork?.id ?? _linkedArtworkId);
      final subjectSubtitleRaw = _subject?.subtitle.trim() ?? '';
      final metadata = <String, dynamic>{...existingMetadata};
      final updateSubjectMetadata =
          widget.isNew || _subjectTypeChanged || _subjectSelectionChanged;
      if (updateSubjectMetadata) {
        metadata['subjectType'] = _subjectType.name;
        metadata['subjectLabel'] = _subjectType.label;
        if (_subject == null) {
          for (final key in <String>[
            'subjectId',
            'subjectTitle',
            'subjectSubtitle',
            'exhibitionId',
            'exhibitionTitle',
          ]) {
            metadata.remove(key);
          }
        } else {
          metadata['subjectId'] = _subject!.id;
          metadata['subjectTitle'] = _subject!.title;
          if (subjectSubtitleRaw.isEmpty) {
            metadata.remove('subjectSubtitle');
          } else {
            metadata['subjectSubtitle'] = _truncateMetadataText(
              subjectSubtitleRaw,
              _subjectSubtitleMetadataMaxLength,
            );
          }
          if (_subjectType == MarkerSubjectType.exhibition) {
            metadata['exhibitionId'] = _subject!.id;
            metadata['exhibitionTitle'] = _subject!.title;
          } else {
            metadata.remove('exhibitionId');
            metadata.remove('exhibitionTitle');
          }
        }
      }
      final updateLinkedArtworkMetadata = _linkedArtworkChanged ||
          _linkedArtworkCleared ||
          _subjectTypeChanged ||
          _subjectSelectionChanged;
      if (updateLinkedArtworkMetadata) {
        final linkedArtworkId = _linkedArtwork?.id ?? _linkedArtworkId;
        if ((linkedArtworkId ?? '').trim().isEmpty) {
          metadata.remove('linkedArtworkId');
          metadata.remove('linkedArtworkTitle');
        } else {
          metadata['linkedArtworkId'] = linkedArtworkId;
          if (_linkedArtwork != null) {
            metadata['linkedArtworkTitle'] = _linkedArtwork!.title;
          }
        }
      }
      metadata.addAll(<String, dynamic>{
        if (coverImageUrl != null && coverImageUrl.trim().isNotEmpty)
          'coverImageUrl': coverImageUrl.trim(),
        if (_markerVariantKey != null) 'markerVariant': _markerVariantKey,
        if (isStreetArtMarker) ...{
          'artistName': _artistNameController.text.trim(),
          if (_imageAuthorController.text.trim().isNotEmpty)
            'imageAuthor': _imageAuthorController.text.trim(),
          if (_imageLicenseController.text.trim().isNotEmpty)
            'imageLicense': _imageLicenseController.text.trim(),
          if (_imageAuthorController.text.trim().isNotEmpty &&
              _imageLicenseController.text.trim().isNotEmpty)
            'coverImageAttribution':
                '${_imageAuthorController.text.trim()} / ${_imageLicenseController.text.trim()}',
        },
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
      });
      if (!_isCommunity) {
        metadata.remove('isCommunity');
        metadata.remove('community');
      }
      if (isStreetArtMarker && _artistNameController.text.trim().isEmpty) {
        const names = ['artistName', 'artist_name', 'artist'];
        names.forEach(metadata.remove);
        // Older records keep the same names one level down.
        for (final key in const ['metadata', 'meta']) {
          final inner = metadata[key];
          if (inner is Map) {
            metadata[key] = <String, dynamic>{...inner}
              ..removeWhere((name, _) => names.contains(name));
          }
        }
      }
      // The server lays these details over the stored ones: what was taken out
      // here is sent as nothing, or the old value would stay.
      for (final key in existingMetadata.keys) {
        if (!metadata.containsKey(key)) metadata[key] = null;
      }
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

      ArtMarker? saved;
      if (widget.isNew) {
        if (!(_markerEditorAccountStillCurrent?.call() ?? false)) return;
        saved = await provider.createMarker(payload);
      } else {
        final id = widget.marker?.id;
        if (id == null || id.isEmpty) return;
        saved = await provider.updateMarker(id, payload);
      }

      if (!mounted ||
          (widget.isNew &&
              !(_markerEditorAccountStillCurrent?.call() ?? false))) {
        return;
      }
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

      _savedSnapshot = _currentSnapshot();
      _deleteFailed = false;

      final prevMarker = widget.marker;
      final prevExhibitionId = prevMarker?.isExhibitionSubject == true
          ? (prevMarker?.subjectId ?? prevMarker?.resolvedExhibitionSummary?.id)
          : prevMarker?.resolvedExhibitionSummary?.id;
      // A link nobody touched stays, also when its exhibition is not among the
      // records that were read.
      final subjectUntouched =
          !widget.isNew && !_subjectTypeChanged && !_subjectSelectionChanged;
      final nextExhibitionId = subjectUntouched
          ? prevExhibitionId
          : _subjectType == MarkerSubjectType.exhibition
              ? _subject?.id
              : null;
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
          messenger: messenger,
          failedWarning: l10n.markerEditorLinkSyncFailedWarning,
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

  /// Says a refused link through the caller's messenger: the editor's own page
  /// closes with the save.
  Future<void> _syncExhibitionMarkerLinks({
    required ScaffoldMessengerState messenger,
    required String failedWarning,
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
      if (!messenger.mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(failedWarning)),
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
      if (!await _signerReadyForChange()) return;
      final ok = await markerProvider.deleteMarker(marker.id);
      if (!mounted) return;
      if (!ok) {
        // Said once, on the page itself.
        setState(() {
          _deleteFailed = true;
          _reveal++;
        });
        return;
      }
      messenger.showKubusSnackBar(
          SnackBar(content: Text(l10n.manageMarkersDeletedToast)));
      widget.onDeleted?.call();
      widget.onClose?.call();
      if (widget.onClose == null && !widget.hosted) {
        Navigator.of(context).maybePop();
      }
    } finally {
      _deleteInFlightMarkerIds.remove(marker.id);
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _requestClose() async {
    if (_saving) {
      ScaffoldMessenger.maybeOf(context)?.showKubusSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.creatorStillSaving),
        ),
      );
      return;
    }
    if (_dirty && !await CreatorUnsavedGuard.askToLeave(context)) return;
    if (!mounted) return;
    _savedSnapshot = _currentSnapshot();
    final close = widget.onClose;
    if (close != null) {
      close();
    } else {
      await Navigator.of(context).maybePop();
    }
  }

  String? get _institutionVariantStem {
    if (_markerType != ArtMarkerType.institution) return null;
    if (_markerVariantKey != null) {
      final dash = _markerVariantKey!.lastIndexOf('-');
      final stem = dash < 0 ? '' : _markerVariantKey!.substring(0, dash);
      if (stem == 'institution' || stem == 'artsCentre') return stem;
    }
    final marker = widget.marker;
    if (marker?.type == ArtMarkerType.institution) {
      final resolved = MarkerModel.forMarker(marker!).key;
      final dash = resolved.lastIndexOf('-');
      final stem = dash < 0 ? '' : resolved.substring(0, dash);
      return stem == 'institution' || stem == 'artsCentre' ? stem : null;
    }
    return 'institution';
  }

  Widget _variantPicker(AppLocalizations l10n, String stem) {
    final keys = <String>['$stem-1', '$stem-2', '$stem-3'];
    final selected = _markerVariantKey ?? keys.first;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = KubusFamilyColors.of(context).ink;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CreatorLabel(l10n.manageMarkersDrawingOnMap),
        const SizedBox(height: KubusSpace.s8),
        FutureBuilder<MarkerModelSheet>(
          future: MarkerModelSheet.load(dark),
          initialData: MarkerModelSheet.cached(dark),
          builder: (context, snapshot) {
            final sheet = snapshot.data;
            if (sheet == null) return const SizedBox.shrink();
            return Semantics(
              key: const Key('marker_variant_choice'),
              container: true,
              explicitChildNodes: true,
              label: l10n.manageMarkersDrawingOnMap,
              child: Wrap(
                spacing: KubusSpace.s8,
                runSpacing: KubusSpace.s8,
                children: [
                  for (var index = 0; index < keys.length; index++)
                    Builder(
                      builder: (context) {
                        final key = keys[index];
                        final isSelected = selected == key;
                        void choose() =>
                            setState(() => _markerVariantKey = key);
                        return Semantics(
                          key: Key('marker_variant_option_${index + 1}'),
                          label: l10n.manageMarkersDrawingNumber(index + 1),
                          button: true,
                          selected: isSelected,
                          inMutuallyExclusiveGroup: true,
                          onTap: choose,
                          child: ExcludeSemantics(
                            child: InkWell(
                              key: Key('marker_variant_drawing_${index + 1}'),
                              onTap: choose,
                              child: SizedBox.square(
                                dimension: 55,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: isSelected
                                        ? KubusBorders.outline(ink, width: 2)
                                        : null,
                                  ),
                                  child: Padding(
                                    padding: EdgeInsets.all(
                                      isSelected ? 2 : 0,
                                    ),
                                    child: sheet.drawing('$key-mid'),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  String _pickSubjectSentence(AppLocalizations l10n, MarkerSubjectType type) {
    switch (type) {
      case MarkerSubjectType.artwork:
        return l10n.manageMarkersPickArtworkSentence;
      case MarkerSubjectType.streetArt:
        return l10n.manageMarkersPickStreetArtSentence;
      case MarkerSubjectType.exhibition:
        return l10n.manageMarkersPickExhibitionSentence;
      case MarkerSubjectType.institution:
        return l10n.manageMarkersPickInstitutionSentence;
      case MarkerSubjectType.event:
        return l10n.manageMarkersPickEventSentence;
      case MarkerSubjectType.group:
        return l10n.manageMarkersPickGroupSentence;
      case MarkerSubjectType.misc:
        return l10n.manageMarkersPickMiscSentence;
    }
  }

  Widget _subjectLink(AppLocalizations l10n, String typeLabel) {
    final subjectOptions =
        _subjectOptionsByType[_subjectType] ?? const <MarkerSubjectOption>[];
    final required = _subjectSelectionRequired(_subjectType);
    final storedTitle =
        widget.isNew || _subjectTypeChanged || _subjectSelectionChanged
            ? ''
            : (widget.marker?.subjectTitle ??
                    widget.marker?.resolvedExhibitionSummary?.title ??
                    '')
                .trim();
    final title = _subject?.title ??
        (storedTitle.isEmpty ? l10n.manageMarkersNotLinked : storedTitle);
    final failed = _subjectData?.failed ?? const <MarkerSubjectType>{};
    final readFailed =
        required && !_refreshingSubjects && failed.contains(_subjectType);
    // The works that carry a 3D model come from another read than the record.
    final arReadFailed = !readFailed &&
        _showOptionalArAsset(_subjectType) &&
        !_refreshingSubjects &&
        failed.contains(MarkerSubjectType.artwork);
    // The marker's own word for its linked work, while that work is not among
    // those read here and the person has chosen nothing else.
    final storedArTitle = _linkedArtworkId == null ||
            _linkedArtworkChanged ||
            _linkedArtworkCleared
        ? ''
        : (widget.marker?.metadata?['linkedArtworkTitle'] ?? '')
            .toString()
            .trim();
    void clearArAsset() => setState(() {
          _linkedArtworkCleared = true;
          _linkedArtworkChanged = true;
          _linkedArtwork = null;
          _linkedArtworkId = null;
        });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: CreatorLabel(l10n.mapMarkerLinkExisting)),
            if (!readFailed && !arReadFailed)
              HomeSquare(
                KubusGlyph.refresh,
                l10n.mapMarkerDialogRefreshSubjectsTooltip,
                () => unawaited(_refreshSubjects(force: true)),
              ),
          ],
        ),
        const SizedBox(height: KubusSpace.s8),
        if (required)
          if (subjectOptions.isEmpty) ...[
            if (storedTitle.isNotEmpty) Text(storedTitle),
            if (storedTitle.isNotEmpty && readFailed)
              const SizedBox(height: KubusSpace.s13),
            if (readFailed)
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(_refreshSubjects(force: true)),
              )
            else if (storedTitle.isEmpty)
              Text(_refreshingSubjects
                  ? l10n.commonLoading
                  : l10n.mapMarkerDialogNoSubjectsAvailable(typeLabel)),
          ] else ...[
            // A failed refresh keeps what was read before, and says so.
            if (readFailed) ...[
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(_refreshSubjects(force: true)),
              ),
              const SizedBox(height: KubusSpace.s13),
            ],
            CreatorPickBox<MarkerSubjectOption>(
              label: l10n.mapMarkerDialogSubjectRequiredLabel(typeLabel),
              value: _subject,
              text: title,
              onPick: () async {
                final picked = await _pickOption(
                  l10n: l10n,
                  title: _pickSubjectSentence(l10n, _subjectType),
                  hintText: l10n.manageMarkersSearchSubjectsHint,
                  options: subjectOptions,
                  selected: _subject,
                );
                if (!mounted || picked == null) return;
                _applySubjectSelection(picked);
              },
            ),
          ]
        else
          Text(
            _isStreetArtSelection
                ? l10n.mapMarkerDialogStreetArtHint
                : l10n.mapMarkerDialogMiscHint,
          ),
        if (_showOptionalArAsset(_subjectType)) ...[
          const SizedBox(height: KubusSpace.s13),
          if (_arEnabledArtworks.isEmpty) ...[
            if (storedArTitle.isNotEmpty) ...[
              CreatorLabel(l10n.mapMarkerDialogLinkedArAssetTitle),
              const SizedBox(height: KubusSpace.s8),
              Text(storedArTitle),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: CreatorLink(
                  label: l10n.manageMarkersClearSelectionTooltip,
                  onPressed: clearArAsset,
                ),
              ),
            ],
            if (arReadFailed)
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(_refreshSubjects(force: true)),
              )
            else if (storedArTitle.isEmpty &&
                !_refreshingSubjects &&
                !readFailed)
              Text(l10n.mapMarkerDialogNoArEnabledArtworksHint),
          ] else ...[
            if (arReadFailed) ...[
              HomeMessage(
                l10n.commonDidNotLoad,
                retry: () => unawaited(_refreshSubjects(force: true)),
              ),
              const SizedBox(height: KubusSpace.s13),
            ],
            CreatorPickBox<Artwork>(
              label: l10n.mapMarkerDialogLinkedArAssetTitle,
              value: _linkedArtwork,
              named: storedArTitle.isNotEmpty,
              text: _linkedArtwork?.title ??
                  (storedArTitle.isEmpty
                      ? l10n.manageMarkersPickArAssetPlaceholder
                      : storedArTitle),
              clearLabel: l10n.manageMarkersClearSelectionTooltip,
              onClear: _linkedArtworkId == null ? null : clearArAsset,
              onPick: () async {
                final options = _arEnabledArtworks
                    .map((artwork) => MarkerSubjectOption(
                          type: MarkerSubjectType.artwork,
                          id: artwork.id,
                          title: artwork.title,
                          subtitle: artwork.description,
                        ))
                    .toList(growable: false);
                final selected = options
                    .where((option) => option.id == _linkedArtworkId)
                    .firstOrNull;
                final picked = await _pickOption(
                  l10n: l10n,
                  title: l10n.manageMarkersPickArAssetTitle,
                  hintText: l10n.manageMarkersSearchArAssetsHint,
                  options: options,
                  selected: selected,
                );
                if (!mounted || picked == null) return;
                setState(() {
                  _linkedArtworkCleared = false;
                  _linkedArtworkChanged = true;
                  _linkedArtworkId = picked.id;
                  _linkedArtwork =
                      findArtworkById(_arEnabledArtworks, picked.id);
                });
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _coverFields(AppLocalizations l10n) {
    final colors = KubusFamilyColors.of(context);
    Widget? existing;
    if (_coverImageBytes != null) {
      existing = Image.memory(
        _coverImageBytes!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    } else if (_existingCoverImageUrl != null) {
      final url = StorageConfig.resolveUrl(_existingCoverImageUrl!) ??
          _existingCoverImageUrl!;
      existing = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.mapMarkerCoverNeeded,
            style: KubusFamilyType.of(context).rowTitle),
        const SizedBox(height: KubusSpace.s8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: 112,
              child: ColoredBox(
                color: colors.photo,
                child: existing ?? const SizedBox.shrink(),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CreatorLink(
                    label: _coverImageBytes == null &&
                            _existingCoverImageUrl == null
                        ? l10n.mapMarkerDialogUploadCover
                        : l10n.commonChange,
                    isInkAction: true,
                    onPressed: _pickCoverImage,
                    icon: KubusGlyph.camera,
                  ),
                  if (_coverImageFileName != null)
                    Text(_coverImageFileName!,
                        style: KubusFamilyType.of(context).small),
                  if (_coverImageBytes != null)
                    CreatorLink(
                      label: l10n.commonRemove,
                      isInkAction: true,
                      onPressed: _clearCoverImageSelection,
                      icon: KubusGlyph.close,
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          label: l10n.mapMarkerDialogArtistNameLabel,
          hint: l10n.mapMarkerDialogArtistNameHint,
          controller: _artistNameController,
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          label: l10n.mapMarkerDialogImageAuthorLabel,
          hint: l10n.mapMarkerDialogImageAuthorHint,
          controller: _imageAuthorController,
          validator: (value) => value?.trim().isNotEmpty == true
              ? null
              : l10n.mapMarkerDialogImageAuthorRequiredError,
        ),
        const SizedBox(height: KubusSpace.s13),
        CreatorTextBox(
          label: l10n.mapMarkerDialogImageLicenseLabel,
          hint: l10n.mapMarkerDialogImageLicenseHint,
          controller: _imageLicenseController,
          validator: (value) => value?.trim().isNotEmpty == true
              ? null
              : l10n.mapMarkerDialogImageLicenseRequiredError,
        ),
      ],
    );
  }

  Widget _editorForm(AppLocalizations l10n) {
    final subjectTypeLabel = markerSubjectLabel(l10n, _subjectType);
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    final markerPosition =
        lat != null && lng != null && _validateLatLng(lat, lng)
            ? LatLng(lat, lng)
            : _position;
    final stem = _institutionVariantStem;
    final streetArt = _isStreetArtSelection;
    return MarkerComposer(
      formKey: _formKey,
      subject: _subjectType,
      types: _allowedSubjectTypes,
      changeSubject: _applySubjectType,
      variant: stem == null ? null : _variantPicker(l10n, stem),
      layer: _markerType,
      layers: _allowedMarkerTypes,
      changeLayer: (type) => setState(() {
        _markerType = type;
        if (type == ArtMarkerType.institution && _markerVariantKey == null) {
          _markerVariantKey = 'institution-1';
        }
      }),
      title: _nameController,
      description: _descriptionController,
      category: _categoryController,
      link: _subjectLink(l10n, subjectTypeLabel),
      cover: streetArt ? _coverFields(l10n) : null,
      placement: CreatorPlaceMap(point: markerPosition, onPick: _setPosition),
      coordinates:
          '${markerPosition.latitude.toStringAsFixed(4)}, ${markerPosition.longitude.toStringAsFixed(4)}',
      manual: MarkerCoordinates(
        lat: _latController,
        lng: _lngController,
        onChanged: (_) => _syncCoordinateFields(),
      ),
      radius: _activationRadiusController,
      flags: markerFlags(
        l10n,
        active: _isActive,
        public: _isPublic,
        community: _isCommunity,
        proximity: _requiresProximity,
        publish: (value) => setState(() => _isActive = value),
        visibility: (value) => setState(() => _isPublic = value),
        collaborate: (value) => setState(() => _isCommunity = value),
        requireNearby: (value) => setState(() => _requiresProximity = value),
      ),
      submitLabel:
          widget.isNew ? l10n.mapMarkerAdd : l10n.manageMarkersSaveButton,
      submit: _saving ? null : _save,
      showHeader: false,
      scrollable: false,
      gutter: false,
    );
  }

  void _syncCoordinateFields() {
    final lat = double.tryParse(_latController.text.trim());
    final lng = double.tryParse(_lngController.text.trim());
    if (lat == null || lng == null || !_validateLatLng(lat, lng)) return;
    _position = LatLng(lat, lng);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (widget.isNew && !_markerSignerReady) {
      return KubusAccountWatch(
        onChanged: _handleEditorAccountChange,
        child: CreatorFrame(
          title: l10n.manageMarkersNewButton,
          steps: const <CreatorStep>[],
          current: 0,
          onStep: (_) {},
          hosted: widget.hosted,
          closeLabel: l10n.commonClose,
          onBack: _closeNewMarkerEditor,
          children: <Widget>[
            Center(
              child: InlineLoading(
                width: 40,
                height: 40,
                tileSize: 4,
              ),
            ),
          ],
        ),
      );
    }
    final listeners = Listenable.merge(<Listenable>[
      _nameController,
      _descriptionController,
      _categoryController,
      _latController,
      _lngController,
      _activationRadiusController,
      _artistNameController,
      _imageAuthorController,
      _imageLicenseController,
    ]);
    return KubusAccountWatch(
      onChanged: _handleEditorAccountChange,
      child: ListenableBuilder(
        listenable: listeners,
        builder: (context, _) => CreatorUnsavedGuard(
          dirty: _dirty,
          busy: _saving,
          onLeft: () => _savedSnapshot = _currentSnapshot(),
          child: CreatorFrame(
            title: widget.isNew
                ? l10n.manageMarkersNewButton
                : l10n.manageMarkersEditTitle,
            steps: const <CreatorStep>[],
            current: 0,
            onStep: (_) {},
            hosted: widget.hosted,
            closeLabel: l10n.commonClose,
            reveal: _reveal,
            onBack: _requestClose,
            footer: widget.isNew
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_deleteFailed) ...[
                        CreatorProblem(l10n.manageMarkersDeleteFailed),
                        const SizedBox(height: KubusSpace.s13),
                      ],
                      CreatorButton(
                        label: l10n.manageMarkersDeleteButton,
                        onPressed: _saving ? null : _delete,
                        filled: false,
                        destructive: true,
                        icon: KubusGlyph.trash,
                      ),
                    ],
                  ),
            children: <Widget>[
              AbsorbPointer(
                absorbing: _saving,
                child: _editorForm(l10n),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
