import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/app_localizations.dart';
import '../../models/art_marker.dart';
import '../../models/artwork.dart';
import '../../models/map_marker_subject.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/marker_subject_utils.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/states/kubus_product_states.dart';
import 'ar_sheets.dart';
import '../../widgets/common/kubus_problem_line.dart';

typedef ArMarkerCreateCallback = Future<ArtMarker?> Function({
  required Artwork artwork,
  required Uint8List modelData,
  required String filename,
  required double scale,
  required bool isPublic,
  required Map<String, dynamic> metadata,
  required List<String> tags,
  required String? createdBy,
  required double activationRadiusMeters,
  required Map<String, double> rotation,
});

typedef ArMarkerCreatedCallback = void Function(
  ArtMarker marker,
  Artwork artwork,
  MarkerSubjectOption subject,
);

/// The artworks a marker can stand for, and whether reading them failed.
typedef ArMarkerArtworks = ({
  List<Artwork> artworks,
  List<MarkerSubjectOption> subjects,
  bool failed,
});

/// The location marker editor opened from AR settings.
class ArArtworkLocationMarkerForm extends StatefulWidget {
  const ArArtworkLocationMarkerForm({
    super.key,
    required this.location,
    required this.works,
    required this.reload,
    required this.createMarker,
    required this.walletAddress,
    required this.onCreated,
  });

  final LatLng location;
  final ArMarkerArtworks works;
  final Future<ArMarkerArtworks> Function() reload;
  final ArMarkerCreateCallback createMarker;
  final String? Function() walletAddress;
  final ArMarkerCreatedCallback onCreated;

  @override
  State<ArArtworkLocationMarkerForm> createState() =>
      _ArArtworkLocationMarkerFormState();
}

class _ArArtworkLocationMarkerFormState
    extends State<ArArtworkLocationMarkerForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  // Only a recorded artwork can carry a 3D model.
  static const MarkerSubjectType _subjectType = MarkerSubjectType.artwork;
  late ArMarkerArtworks _works = widget.works;
  bool _reloading = false;
  MarkerSubjectOption? _selectedSubject;
  Uint8List? _selectedModelBytes;
  String? _selectedModelName;
  int? _selectedModelSize;
  bool _isPickingFile = false;
  bool _isSubmitting = false;
  bool _isPublic = true;
  bool _hasInput = false;
  double _selectedScale = 1.0;
  String? _fileError;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _startWithFirst();
  }

  void _startWithFirst() {
    final first = _works.subjects.firstOrNull;
    _selectedSubject = first;
    _titleController.text = first?.title ?? '';
    _descriptionController.text = first?.subtitle ?? '';
  }

  Future<void> _reload() async {
    if (_reloading) return;
    final sameAccount = kubusSameAccount(context);
    setState(() => _reloading = true);
    final works = await widget.reload();
    if (!mounted || !sameAccount()) return;
    setState(() {
      _reloading = false;
      if (works.failed && works.subjects.isEmpty) {
        // What was read before stays; only the message says the read failed.
        _works = (
          artworks: _works.artworks,
          subjects: _works.subjects,
          failed: true,
        );
        return;
      }
      _works = works;
      if (!_hasInput) {
        _startWithFirst();
        return;
      }
      // Something was filled in already: it stays, on the chosen work.
      final chosen = _selectedSubject?.id;
      _selectedSubject =
          works.subjects.where((subject) => subject.id == chosen).firstOrNull;
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String _formatFileSize(int bytes, AppLocalizations l10n) {
    final kb = bytes / 1024;
    if (kb < 1024) {
      return l10n
          .commonFileSizeKb(NumberFormat('0.0', l10n.localeName).format(kb));
    }
    return l10n.commonFileSizeMb(
        NumberFormat('0.00', l10n.localeName).format(kb / 1024));
  }

  Future<void> _pickModelFile(AppLocalizations l10n) async {
    if (_isPickingFile || _isSubmitting) return;
    setState(() {
      _isPickingFile = true;
      _fileError = null;
      _saveError = null;
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['glb', 'gltf', 'usdz', 'zip'],
        withData: true,
      );
      if (!mounted) return;
      if (result == null) {
        setState(() => _isPickingFile = false);
        return;
      }

      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        setState(() {
          _isPickingFile = false;
          _fileError = l10n.arUnableToReadFileError;
        });
        return;
      }
      setState(() {
        _selectedModelBytes = bytes;
        _selectedModelName = file.name;
        _selectedModelSize = bytes.lengthInBytes;
        _isPickingFile = false;
        _hasInput = true;
        _fileError = null;
      });
    } catch (error) {
      if (kDebugMode) {
        debugPrint('ARScreen: File selection failed: $error');
      }
      if (!mounted) return;
      setState(() {
        _isPickingFile = false;
        _fileError = l10n.arFileSelectionFailedError;
      });
    }
  }

  Future<void> _chooseSubject(AppLocalizations l10n) async {
    if (_isSubmitting || _works.subjects.isEmpty) return;
    final sameAccount = kubusSameAccount(context);
    final choice = await showAccountKubusSheet<MarkerSubjectOption>(
      context: context,
      title: l10n.arChooseWorkAction,
      builder: (sheetContext) => CreatorChoice<MarkerSubjectOption>(
        label: l10n.arCreateSubjectLabel(l10n.mapMarkerSubjectTypeArtwork),
        options: <(MarkerSubjectOption, String)>[
          for (final subject in _works.subjects) (subject, subject.title),
        ],
        selected: _selectedSubject ?? _works.subjects.first,
        onSelected: (subject) => closeKubusRoute(sheetContext, subject),
      ),
    );
    if (!mounted || !sameAccount() || choice == null) return;
    setState(() {
      _selectedSubject = choice;
      _titleController.text = choice.title;
      _descriptionController.text = choice.subtitle.isNotEmpty
          ? choice.subtitle
          : l10n.arCreateDefaultDescription(choice.title);
      _saveError = null;
      _hasInput = true;
    });
  }

  Future<void> _submit(AppLocalizations l10n) async {
    if (_isSubmitting || _isPickingFile) return;
    final sameAccount = kubusSameAccount(context);
    if (_saveError != null) {
      setState(() => _saveError = null);
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedSubject == null) {
      setState(() => _saveError = l10n.arSelectSubjectBeforeMarkerToast);
      return;
    }
    final modelBytes = _selectedModelBytes;
    final modelName = _selectedModelName;
    if (modelBytes == null || modelName == null) {
      setState(() => _fileError = l10n.arAttach3dModelError);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _fileError = null;
      _saveError = null;
      _hasInput = true;
    });

    String? saveError;
    var created = false;
    try {
      final subject = _selectedSubject!;
      final artwork = findArtworkById(_works.artworks, subject.id);
      if (artwork == null) {
        saveError = l10n.arSelectedArtworkUnavailableToast;
        return;
      }

      final metadata = <String, dynamic>{
        'createdFrom': 'ar_screen_create_mode',
        'subjectType': _subjectType.name,
        'subjectLabel': _subjectType.label,
        'subjectId': subject.id,
        'subjectTitle': subject.title,
        'subjectSubtitle': subject.subtitle,
        'visibility': _isPublic ? 'public' : 'private',
        'uploadTimestamp': DateTime.now().toIso8601String(),
        if (subject.metadata != null) ...subject.metadata!,
      };

      final marker = await widget.createMarker(
        artwork: artwork,
        modelData: modelBytes,
        filename: modelName,
        scale: _selectedScale,
        isPublic: _isPublic,
        metadata: metadata,
        tags: <String>[_subjectType.label],
        createdBy: widget.walletAddress() ?? artwork.artist,
        activationRadiusMeters: 50,
        rotation: const <String, double>{'x': 0, 'y': 0, 'z': 0},
      );

      if (!mounted || !sameAccount()) return;
      if (marker == null) {
        saveError = l10n.arCreateMarkerFailedToast;
        return;
      }

      created = true;
      closeKubusRoute(context);
      widget.onCreated(marker, artwork, subject);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('ARScreen: Failed to create AR marker: $error');
      }
      if (!mounted || !sameAccount()) return;
      saveError = l10n.arCreateMarkerFailedToast;
    } finally {
      if (mounted && sameAccount() && !created) {
        setState(() {
          _isSubmitting = false;
          _saveError = saveError;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    if (_works.subjects.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
        child: _reloading
            ? const KubusSectionLoading(rows: 1, rowHeight: 55)
            : _works.failed
                ? HomeMessage(
                    l10n.commonDidNotLoad,
                    retry: () => unawaited(_reload()),
                  )
                : Text(
                    l10n.arCreateNoSubjectsAvailable(
                      l10n.mapMarkerSubjectTypeArtwork.toLowerCase(),
                    ),
                    style: type.body,
                  ),
      );
    }
    return CreatorUnsavedGuard(
      dirty: _hasInput,
      busy: _isSubmitting,
      child: Form(
        key: _formKey,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_works.failed) ...[
                HomeMessage(
                  l10n.commonDidNotLoad,
                  retry: () => unawaited(_reload()),
                ),
                const SizedBox(height: KubusSpace.s21),
              ],
              Text(
                l10n.arCreateUploadSubtitle,
                style: type.body.copyWith(color: colors.secondary),
              ),
              const SizedBox(height: KubusSpace.s21),
              IgnorePointer(
                ignoring: _isSubmitting,
                child: CreatorPickBox<MarkerSubjectOption>(
                  label: l10n.arCreateSubjectLabel(
                    l10n.mapMarkerSubjectTypeArtwork,
                  ),
                  value: _selectedSubject,
                  text: _selectedSubject?.title ??
                      l10n.arCreateSubjectLabel(
                          l10n.mapMarkerSubjectTypeArtwork),
                  onPick: () => _chooseSubject(l10n),
                ),
              ),
              const SizedBox(height: KubusSpace.s21),
              CreatorTextBox(
                label: l10n.arCreateMarkerTitleLabel,
                controller: _titleController,
                enabled: !_isSubmitting,
                onChanged: (_) => setState(() {
                  _hasInput = true;
                  _saveError = null;
                }),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.arCreateTitleRequiredError;
                  }
                  if (value.trim().length < 3) {
                    return l10n.arCreateTitleMinLengthError;
                  }
                  return null;
                },
              ),
              const SizedBox(height: KubusSpace.s21),
              CreatorTextBox(
                label: l10n.arCreateDescriptionLabel,
                controller: _descriptionController,
                enabled: !_isSubmitting,
                maxLines: 4,
                onChanged: (_) => setState(() {
                  _hasInput = true;
                  _saveError = null;
                }),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.arCreateDescriptionRequiredError;
                  }
                  if (value.trim().length < 10) {
                    return l10n.arCreateDescriptionMinLengthError;
                  }
                  return null;
                },
              ),
              const SizedBox(height: KubusSpace.s21),
              CreatorLabel(l10n.arCreateAttach3dAssetTitle),
              const SizedBox(height: KubusSpace.s8),
              CreatorButton(
                label: _isPickingFile
                    ? l10n.commonLoading
                    : _selectedModelName == null
                        ? l10n.arCreateSelectModelButton
                        : l10n.arCreateReplaceModelButton,
                onPressed: _isSubmitting || _isPickingFile
                    ? null
                    : () => _pickModelFile(l10n),
                filled: false,
                busy: _isPickingFile,
              ),
              if (_selectedModelName != null) ...[
                const SizedBox(height: KubusSpace.s8),
                Text(_selectedModelName!, style: type.body),
                if (_selectedModelSize != null)
                  Text(
                    _formatFileSize(_selectedModelSize!, l10n),
                    style: type.small,
                  ),
                CreatorLink(
                  label: l10n.commonClear,
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() {
                            _selectedModelBytes = null;
                            _selectedModelName = null;
                            _selectedModelSize = null;
                            _fileError = null;
                            _hasInput = true;
                          }),
                ),
              ],
              if (_fileError != null) ...[
                const SizedBox(height: KubusSpace.s13),
                KubusProblemLine(_fileError!),
              ],
              const SizedBox(height: KubusSpace.s21),
              CreatorLabel(
                l10n.arModelScaleLabel(
                  (_selectedScale * 100).toStringAsFixed(0),
                ),
              ),
              Slider(
                value: _selectedScale,
                min: 0.5,
                max: 2.0,
                divisions: 15,
                label: '${(_selectedScale * 100).toStringAsFixed(0)}%',
                onChanged: _isSubmitting
                    ? null
                    : (value) => setState(() {
                          _selectedScale = value;
                          _hasInput = true;
                          _saveError = null;
                        }),
              ),
              const SizedBox(height: KubusSpace.s13),
              CreatorChoice<bool>(
                label: l10n.arCreatePublicMarkerTitle,
                options: <(bool, String)>[
                  (true, l10n.commonPublic),
                  (false, l10n.commonPrivate),
                ],
                selected: _isPublic,
                help: _isPublic ? l10n.arCreatePublicMarkerSubtitle : null,
                onSelected: _isSubmitting
                    ? null
                    : (value) => setState(() {
                          _isPublic = value;
                          _hasInput = true;
                          _saveError = null;
                        }),
              ),
              const SizedBox(height: KubusSpace.s21),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KubusIcon(
                    KubusGlyph.locate,
                    size: 20,
                    color: colors.ink,
                  ),
                  const SizedBox(width: KubusSpace.s8),
                  Expanded(
                    child: Text(
                      '${widget.location.latitude.toStringAsFixed(6)}, '
                      '${widget.location.longitude.toStringAsFixed(6)}',
                      style: type.body,
                    ),
                  ),
                ],
              ),
              if (_saveError != null) ...[
                const SizedBox(height: KubusSpace.s21),
                KubusProblemLine(_saveError!),
              ],
              const SizedBox(height: KubusSpace.s21),
              SizedBox(
                width: double.infinity,
                child: CreatorButton(
                  label: _isSubmitting
                      ? l10n.arCreateUploadingLabel
                      : l10n.arCreateUploadAndCreateButton,
                  onPressed: _isSubmitting || _isPickingFile
                      ? null
                      : () => _submit(l10n),
                  busy: _isSubmitting,
                  minWidth: 144,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
