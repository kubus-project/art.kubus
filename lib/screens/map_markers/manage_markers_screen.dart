import 'dart:async';

import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/art_marker.dart';
import '../../providers/marker_management_provider.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/creator/flat/creator_fields.dart';
import '../../widgets/creator/flat/creator_list_row.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/map/map_record_drawing.dart';
import '../../services/backend_api_service.dart';
import '../../widgets/map/marker_model.dart';
import '../../widgets/spatial/spatial_account_rebuild.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/common/kubus_title_ramp.dart';
import '../desktop/desktop_shell_scope.dart';
import 'marker_editor_screen.dart';
import 'marker_editor_view.dart';

class ManageMarkersScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  /// When `true` the screen omits its own island because the desktop shell
  /// already provides the upright navigation and its one Back.
  final bool embedded;

  const ManageMarkersScreen({super.key, this.embedded = false});

  @override
  KubusPlace? get desktopPlace => KubusPlace.profile;

  @override
  State<ManageMarkersScreen> createState() => _ManageMarkersScreenState();
}

class _ManageMarkersScreenState extends State<ManageMarkersScreen>
    with SpatialAccountRebuild<ManageMarkersScreen> {
  String _account = BackendApiService().authAccountKey;
  final TextEditingController _searchController = TextEditingController();
  String? _selectedMarkerId;
  bool _creatingNew = false;
  bool _switching = false;

  /// Counts account changes: a choice made before one is not carried out
  /// after it.
  int _identityChanges = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Whether the open editor may go, for the account that asked.
  Future<bool> _mayLeaveEditor() async {
    if (_switching) return false;
    _switching = true;
    final change = _identityChanges;
    final leave = await CreatorUnsavedGuard.confirmLeave(
      ModalRoute.of(context),
    );
    if (!mounted || change != _identityChanges) return false;
    _switching = false;
    return leave != false;
  }

  Future<void> _selectMarker(ArtMarker marker) async {
    if (!_creatingNew && _selectedMarkerId == marker.id) return;
    if (!await _mayLeaveEditor()) return;
    setState(() {
      _creatingNew = false;
      _selectedMarkerId = marker.id;
    });
  }

  /// What stood open belongs to the account that opened it.
  @override
  void onAccountIdentityChanged() {
    final api = BackendApiService();
    // The provider dropped the previous account's list. The page still stands
    // here, so it asks for the new account's as soon as that session is held.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || api.hasPendingAccountSwitch) return;
      unawaited(context.read<MarkerManagementProvider>().initialize());
    });
    if (api.isSessionOfAccount(_account)) return;
    _identityChanges++;
    _switching = false;
    // The next account's list is not looked through with the last one's words.
    _searchController.clear();
    setState(() {
      _account = api.pendingAuthAccountKey;
      _creatingNew = false;
      _selectedMarkerId = null;
    });
  }

  Future<void> _startCreate() async {
    if (_creatingNew) return;
    if (!await _mayLeaveEditor()) return;
    setState(() {
      _creatingNew = true;
      _selectedMarkerId = null;
    });
  }

  Future<void> _openMarkerEditorRoute({
    required ArtMarker? marker,
    required bool isNew,
  }) async {
    final provider = context.read<MarkerManagementProvider>();
    final saved = await Navigator.of(context).push<ArtMarker>(
      MaterialPageRoute(
        builder: (_) => MarkerEditorScreen(marker: marker, isNew: isNew),
      ),
    );

    if (!mounted || saved == null) return;
    provider.ingestMarker(saved);
    await provider.refresh(force: true);
    if (!mounted) return;
    setState(() {
      _creatingNew = false;
      _selectedMarkerId = saved.id;
    });
  }

  String _statusLabel(AppLocalizations l10n, ArtMarker marker) {
    if (!marker.isActive) return l10n.manageMarkersStatusDraft;
    return marker.isPublic
        ? l10n.manageMarkersStatusPublic
        : l10n.manageMarkersStatusPrivate;
  }

  String _markerTypeLabel(AppLocalizations l10n, ArtMarkerType type) {
    switch (type) {
      case ArtMarkerType.artwork:
        return l10n.mapMarkerLayerArtwork;
      case ArtMarkerType.institution:
        return l10n.mapMarkerLayerInstitution;
      case ArtMarkerType.event:
        return l10n.mapMarkerLayerEvent;
      case ArtMarkerType.exhibition:
        return l10n.commonExhibition;
      case ArtMarkerType.residency:
        return l10n.mapMarkerLayerResidency;
      case ArtMarkerType.drop:
        return l10n.mapMarkerLayerDropReward;
      case ArtMarkerType.experience:
        return l10n.mapMarkerLayerArExperience;
      case ArtMarkerType.other:
        return l10n.mapMarkerLayerOther;
      case ArtMarkerType.streetArt:
        return l10n.mapMarkerLayerStreetArt;
    }
  }

  bool _matchesQuery(ArtMarker marker, String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    final subject =
        (marker.resolvedExhibitionSummary?.title ?? marker.subjectTitle ?? '')
            .toLowerCase();
    return marker.name.toLowerCase().contains(q) ||
        marker.description.toLowerCase().contains(q) ||
        subject.contains(q);
  }

  Widget _markerDrawing(ArtMarker marker) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final model = MarkerModel.forMarker(marker);
    final selected = marker.id == _selectedMarkerId && !_creatingNew;
    final modelKey = model.image(selected: selected);
    final cached = MarkerModelSheet.cached(dark);
    if (cached != null) {
      return ExcludeSemantics(child: cached.drawing(modelKey));
    }

    return FutureBuilder<MarkerModelSheet>(
      future: MarkerModelSheet.load(dark),
      builder: (context, snapshot) {
        final sheet = snapshot.data ?? MarkerModelSheet.cached(dark);
        if (sheet != null) {
          return ExcludeSemantics(child: sheet.drawing(modelKey));
        }
        return ExcludeSemantics(
          child: MapRecordDrawing(
            type: marker.type,
            recordId: marker.subjectId ?? marker.id,
          ),
        );
      },
    );
  }

  Widget _markerThumbnail(ArtMarker marker) {
    final fallback = _markerDrawing(marker);
    final imageUrl = MediaUrlResolver.resolveDisplayUrl(
      marker.coverImageUrl,
      maxWidth: 256,
    );
    if (imageUrl == null || imageUrl.isEmpty) return fallback;

    return KubusCachedImage(
      imageUrl: imageUrl,
      width: 55,
      height: 55,
      fit: BoxFit.cover,
      cacheVersion: KubusCachedImage.versionTokenFromDate(marker.updatedAt),
      placeholderBuilder: (_) => fallback,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<MarkerManagementProvider>();
    final isWide = widget.embedded || MediaQuery.of(context).size.width >= 980;
    final query = _searchController.text.trim();
    final markers = provider.markers
        .where((marker) => _matchesQuery(marker, query))
        .toList(growable: false);

    final selectedMarker = (!_creatingNew && _selectedMarkerId != null)
        ? provider.markers
                .where((marker) => marker.id == _selectedMarkerId)
                .cast<ArtMarker?>()
                .firstOrNull ??
            provider.markerBeingDeleted(_selectedMarkerId)
        : null;

    void startNewMarker() {
      if (isWide) {
        unawaited(_startCreate());
      } else {
        unawaited(_openMarkerEditorRoute(marker: null, isNew: true));
      }
    }

    Widget buildMarkerRow(ArtMarker marker) {
      final updated = marker.updatedAt ?? marker.createdAt;
      final updatedLabel =
          MaterialLocalizations.of(context).formatShortDate(updated);
      final selected = marker.id == _selectedMarkerId && !_creatingNew;
      final subjectLabel =
          (marker.resolvedExhibitionSummary?.title ?? marker.subjectTitle ?? '')
              .trim();
      final largeText = MediaQuery.textScalerOf(context).scale(15) >= 30;
      final row = CreatorListRow(
        key: ValueKey<String>('manage-marker-row-${marker.id}'),
        title: marker.name,
        titleStyle: selected
            ? KubusFamilyType.of(context)
                .rowTitle
                .copyWith(fontWeight: FontWeight.w800)
            : null,
        wrapText: true,
        underTitle: largeText
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _statusLabel(l10n, marker),
                    style: KubusFamilyType.of(context).smallStrong,
                  ),
                  Text(updatedLabel, style: KubusFamilyType.of(context).small),
                ],
              )
            : null,
        meta: [
          _markerTypeLabel(l10n, marker.type),
          if (subjectLabel.isNotEmpty) subjectLabel,
        ].join(' · '),
        thumb: _markerThumbnail(marker),
        trailing: largeText
            ? const <Widget>[]
            : <Widget>[
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: KubusSpace.s8,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 144),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _statusLabel(l10n, marker),
                          style: KubusFamilyType.of(context).smallStrong,
                        ),
                        Text(
                          updatedLabel,
                          style: KubusFamilyType.of(context).small,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
        onTap: () {
          if (isWide) {
            unawaited(_selectMarker(marker));
          } else {
            unawaited(_openMarkerEditorRoute(marker: marker, isNew: false));
          }
        },
      );

      return Semantics(
        selected: selected,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s13),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              row,
              if (selected)
                PositionedDirectional(
                  start: -KubusSpace.s13,
                  top: KubusSpace.s8,
                  child: SizedBox(
                    width: 4,
                    height: 55,
                    child: ColoredBox(
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final hasOpenEditor = _creatingNew || selectedMarker != null;

    Widget buildListBody() {
      if (provider.isLoading &&
          provider.markers.isEmpty &&
          !provider.hasLoaded) {
        return const Align(
          alignment: AlignmentDirectional.topStart,
          child: InlineLoading(width: 40, height: 40),
        );
      }

      if (provider.readFailed && provider.markers.isEmpty) {
        return HomeMessage(
          l10n.commonDidNotLoad,
          retry: () => unawaited(provider.refresh(force: true)),
        );
      }

      if (provider.markers.isEmpty && !provider.hasLoaded) {
        return const Align(
          alignment: AlignmentDirectional.topStart,
          child: InlineLoading(width: 40, height: 40),
        );
      }

      if (provider.markers.isEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.manageMarkersEmptyTitle,
              style: KubusFamilyType.of(context).heading,
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(
              l10n.manageMarkersEmptySubtitle,
              style: KubusFamilyType.of(context).body,
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (provider.readFailed) ...[
            HomeMessage(
              l10n.commonDidNotLoad,
              retry: () => unawaited(provider.refresh(force: true)),
            ),
            const SizedBox(height: KubusSpace.s21),
          ],
          CreatorTextBox(
            label: l10n.manageMarkersSearchHint,
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            suffix: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.commonClear,
                    onPressed: () => setState(_searchController.clear),
                    icon: const KubusIcon(KubusGlyph.close),
                  ),
          ),
          const SizedBox(height: KubusSpace.s13),
          if (markers.isEmpty)
            Text(
              l10n.commonNoResultsFound,
              style: KubusFamilyType.of(context).body,
            )
          else
            for (final marker in markers) buildMarkerRow(marker),
        ],
      );
    }

    // While the first read failed, its own Retry is the only way to ask again.
    final canRefresh = !provider.readFailed || provider.markers.isNotEmpty;

    Widget buildListColumn() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isWide && hasOpenEditor) ...[
            Text(
              l10n.manageMarkersTitle,
              style: KubusFamilyType.of(context).heading,
            ),
            const SizedBox(height: KubusSpace.s13),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (!isWide) ...[
                if (canRefresh) ...[
                  HomeSquare(
                    KubusGlyph.refresh,
                    l10n.manageMarkersRefreshTooltip,
                    () => unawaited(provider.refresh(force: true)),
                  ),
                  const SizedBox(width: KubusSpace.s8),
                ],
                Expanded(
                  child: CreatorButton(
                    label: l10n.manageMarkersNewButton,
                    icon: KubusGlyph.add,
                    onPressed: startNewMarker,
                  ),
                ),
              ] else ...[
                Expanded(
                  child: CreatorButton(
                    label: l10n.manageMarkersNewButton,
                    icon: KubusGlyph.add,
                    onPressed: startNewMarker,
                  ),
                ),
                const SizedBox(width: KubusSpace.s8),
                if (canRefresh)
                  HomeSquare(
                    KubusGlyph.refresh,
                    l10n.manageMarkersRefreshTooltip,
                    () => unawaited(provider.refresh(force: true)),
                  )
                else
                  // The button keeps its measure when the read comes back.
                  const SizedBox(width: 48),
              ],
            ],
          ),
          const SizedBox(height: KubusSpace.s21),
          buildListBody(),
        ],
      );
    }

    Widget buildEditorPane() {
      if (_creatingNew) {
        return MarkerEditorView(
          key: const ValueKey<String>('new-marker-editor'),
          marker: null,
          isNew: true,
          hosted: true,
          onClose: () => setState(() => _creatingNew = false),
          onSaved: (saved) => setState(() {
            _creatingNew = false;
            _selectedMarkerId = saved.id;
          }),
        );
      }

      if (selectedMarker == null) {
        if (provider.markers.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.manageMarkersSelectTitle,
              style: KubusFamilyType.of(context).heading,
            ),
            const SizedBox(height: KubusSpace.s8),
            Text(
              l10n.manageMarkersSelectSubtitle,
              style: KubusFamilyType.of(context).body,
            ),
          ],
        );
      }

      return MarkerEditorView(
        key: ValueKey<String>(selectedMarker.id),
        marker: selectedMarker,
        isNew: false,
        hosted: true,
        onClose: () => setState(() => _selectedMarkerId = null),
        onSaved: (_) => setState(() {}),
        onDeleted: () => setState(() => _selectedMarkerId = null),
      );
    }

    return KubusPage(
      title: l10n.manageMarkersTitle,
      slant: KubusSlant.rising,
      place: KubusPlace.profile,
      embedded: widget.embedded,
      shellMenu: widget.embedded,
      island: !widget.embedded,
      showTitle: !hasOpenEditor,
      holdSide: isWide,
      side: isWide ? <Widget>[buildListColumn()] : const <Widget>[],
      slivers: <Widget>[
        if (isWide)
          SliverFillRemaining(
            hasScrollBody: true,
            child: buildEditorPane(),
          )
        else
          SliverToBoxAdapter(child: buildListColumn()),
      ],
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
