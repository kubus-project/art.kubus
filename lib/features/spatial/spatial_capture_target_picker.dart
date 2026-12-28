import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../models/spatial_capture_target.dart';
import '../../providers/artwork_provider.dart';
import '../../providers/marker_management_provider.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/artwork_cover_fallback.dart';
import '../../widgets/common/kubus_account_watch.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_sheet.dart';
import '../../widgets/common/kubus_whole_words.dart';
import '../../widgets/disk_cached_artwork_image.dart';
import '../../widgets/home/home_parts.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/search/kubus_search_bar.dart';
import 'spatial_marker_directory.dart';

/// Asks the user which artwork a spatial capture belongs to.
///
/// This exists because there is no defensible fallback. A capture filed under
/// "whichever artwork the provider happened to list first" is worse than no
/// capture: it silently attributes someone's scan to unrelated work, and the
/// mistake only surfaces long after the raw source is gone. So the target is
/// always an explicit answer to an explicit question.
class SpatialCaptureTargetPicker extends StatefulWidget {
  const SpatialCaptureTargetPicker({
    super.key,
    this.artworks,
    this.markerDirectory,
    this.initialArtworkId,
    this.sheetTitle,
  });

  /// The heading of the sheet around this picker: it names the open step.
  final ValueNotifier<String>? sheetTitle;

  /// Injectable for tests. Null reads the live [ArtworkProvider].
  final List<Artwork>? artworks;

  /// Injectable for tests. Null builds one from the live providers.
  final SpatialMarkerDirectory? markerDirectory;

  /// Preselects an artwork when the picker is opened to change an existing
  /// association rather than to start from nothing.
  final String? initialArtworkId;

  /// Opens the family sheet and returns the chosen target, or null if dismissed.
  static Future<SpatialCaptureTarget?> show(
    BuildContext context, {
    List<Artwork>? artworks,
    SpatialMarkerDirectory? markerDirectory,
    String? initialArtworkId,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final sheetTitle = ValueNotifier<String>(l10n.spatialTargetPickerTitle);
    return showKubusSheet<SpatialCaptureTarget>(
      context: context,
      title: l10n.spatialTargetPickerTitle,
      titleContent: ValueListenableBuilder<String>(
        valueListenable: sheetTitle,
        builder: (context, title, __) => KubusWholeWords(
          child: Text(
            title,
            style: KubusFamilyType.of(context).subheading,
          ),
        ),
      ),
      builder: (_) => KubusAccountBound(
        enabled: true,
        child: SpatialCaptureTargetPicker(
          artworks: artworks,
          markerDirectory: markerDirectory,
          initialArtworkId: initialArtworkId,
          sheetTitle: sheetTitle,
        ),
      ),
    );
  }

  @override
  State<SpatialCaptureTargetPicker> createState() =>
      _SpatialCaptureTargetPickerState();
}

class _SpatialCaptureTargetPickerState
    extends State<SpatialCaptureTargetPicker> {
  final TextEditingController _search = TextEditingController();
  Artwork? _artwork;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      final next = _search.text.trim();
      if (next == _query) return;
      setState(() => _query = next);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  SpatialMarkerDirectory get _directory =>
      widget.markerDirectory ??
      SpatialMarkerDirectory(
        management: context.read<MarkerManagementProvider?>(),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final artwork = _artwork;
    return SafeArea(
      child: artwork == null
          ? _buildArtworkStep(context, l10n)
          : _buildMarkerStep(context, l10n, artwork),
    );
  }

  Widget _buildArtworkStep(BuildContext context, AppLocalizations l10n) {
    final provider =
        widget.artworks == null ? context.watch<ArtworkProvider>() : null;
    final artworks = widget.artworks ?? provider!.artworks;
    final query = _query.toLowerCase();
    final matches = artworks.where((artwork) {
      if (query.isEmpty) return true;
      return artwork.title.toLowerCase().contains(query) ||
          artwork.artist.toLowerCase().contains(query);
    }).toList(growable: false);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.spatialTargetPickerSubtitle,
            style: KubusFamilyType.of(context).body),
        const SizedBox(height: KubusSpace.s13),
        KubusSearchBar(
          controller: _search,
          hintText: l10n.spatialTargetSearchHint,
        ),
        const SizedBox(height: KubusSpace.s13),
        if (provider?.artworksReadFailed == true)
          HomeMessage(
            l10n.commonDidNotLoad,
            retry: () => unawaited(provider!.loadArtworks(refresh: true)),
          )
        else if (provider != null && !provider.hasLoadedArtworks)
          const InlineLoading(height: 4)
        else if (artworks.isEmpty)
          _PickerEmptyState(
            title: l10n.spatialTargetNoArtworksTitle,
            description: l10n.spatialTargetNoArtworksBody,
          )
        else if (matches.isEmpty)
          _PickerEmptyState(
            title: l10n.spatialTargetNoResultsTitle,
            description: l10n.spatialTargetNoResultsBody,
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: matches.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: KubusSpace.s8),
              itemBuilder: (context, index) {
                final artwork = matches[index];
                return _ArtworkRow(
                  artwork: artwork,
                  selected: artwork.id == widget.initialArtworkId,
                  onTap: () => _chooseArtwork(context, artwork),
                );
              },
            ),
          ),
      ],
    );
  }

  void _chooseArtwork(BuildContext context, Artwork artwork) {
    final candidates = _directory.candidatesFor(artwork);
    if (candidates.isEmpty) {
      // Nothing to choose between: an extra step that offers one option is
      // friction, not clarity.
      Navigator.of(context).pop(SpatialCaptureTarget.fromArtwork(artwork));
      return;
    }
    _showStep(artwork);
  }

  void _showStep(Artwork? artwork) {
    final l10n = AppLocalizations.of(context)!;
    setState(() => _artwork = artwork);
    widget.sheetTitle?.value = artwork == null
        ? l10n.spatialTargetPickerTitle
        : l10n.spatialTargetMarkerTitle;
  }

  Widget _buildMarkerStep(
    BuildContext context,
    AppLocalizations l10n,
    Artwork artwork,
  ) {
    final candidates = _directory.candidatesFor(artwork);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.spatialTargetMarkerSubtitle,
            style: KubusFamilyType.of(context).body),
        const SizedBox(height: KubusSpace.s8),
        _ArtworkRow(artwork: artwork, selected: true, onTap: null),
        HomeLink(
          l10n.spatialTargetChangeArtwork,
          () => _showStep(null),
          start: true,
        ),
        const SizedBox(height: KubusSpace.s8),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: candidates.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: KubusSpace.s8),
            itemBuilder: (context, index) {
              if (index == candidates.length) {
                return _MarkerRow(
                  label: l10n.spatialTargetNoMarker,
                  icon: KubusGlyph.minus,
                  onTap: () => Navigator.of(context)
                      .pop(SpatialCaptureTarget.fromArtwork(artwork)),
                );
              }
              final marker = candidates[index];
              return _MarkerRow(
                label: marker.name,
                icon: markerHasMapLocation(marker)
                    ? KubusGlyph.map
                    : KubusGlyph.qr,
                detail: markerHasMapLocation(marker)
                    ? l10n.spatialMarkerKindLocation
                    : l10n.spatialMarkerKindConfiguration,
                onTap: () => Navigator.of(context).pop(
                  SpatialCaptureTarget.fromArtwork(artwork, marker: marker),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PickerEmptyState extends StatelessWidget {
  const _PickerEmptyState({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: KubusFamilyType.of(context).subheading),
            const SizedBox(height: KubusSpace.s8),
            Text(description, style: KubusFamilyType.of(context).body),
          ],
        ),
      );
}

class _ArtworkRow extends StatelessWidget {
  const _ArtworkRow({
    required this.artwork,
    required this.selected,
    required this.onTap,
  });

  final Artwork artwork;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final foreground = selected ? colors.ground : colors.ink;
    final cover = ArtworkMediaResolver.resolveCover(artwork: artwork);
    final picture = cover == null || cover.isEmpty
        ? ArtworkCoverFallback(recordId: artwork.id, small: true)
        : DiskCachedArtworkImage(
            url: cover,
            fit: BoxFit.cover,
            showProgress: false,
            semanticLabel: artwork.title,
          );
    return KubusPressable(
      label: '${artwork.title}, ${artwork.artist}',
      selected: selected,
      onPressed: onTap,
      child: ColoredBox(
        color: selected ? colors.ink : colors.ground,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 55),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 55,
                child: ColoredBox(color: colors.photo, child: picture),
              ),
              const SizedBox(width: KubusSpace.s13),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      artwork.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.rowTitle.copyWith(color: foreground),
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    Text(
                      artwork.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type.small.copyWith(color: foreground),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MarkerRow extends StatelessWidget {
  const _MarkerRow({
    required this.label,
    required this.icon,
    required this.onTap,
    this.detail,
  });

  final String label;
  final String? detail;
  final KubusGlyph icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      label: detail == null ? label : '$label, $detail',
      onPressed: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 55),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 55,
              child: ColoredBox(
                color: colors.photo,
                child: Center(child: KubusIcon(icon, color: colors.ink)),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: type.rowTitle),
                  if (detail != null) ...[
                    const SizedBox(height: KubusSpace.s8),
                    Text(detail!, style: type.small),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
