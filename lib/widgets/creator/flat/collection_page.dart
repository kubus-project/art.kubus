import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../screens/desktop/desktop_shell_scope.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/artwork_cover_fallback.dart';
import '../../common/kubus_cached_image.dart';
import '../../common/kubus_check_square.dart';
import '../../common/kubus_family_brand.dart';
import '../../common/kubus_icon.dart';
import '../../navigation/kubus_island.dart';
import '../../navigation/kubus_page.dart';
import '../../navigation/kubus_place.dart';
import 'collection_works.dart';
import 'creator_fields.dart';

/// The one page of a collection, for making one and for changing it: the
/// cover under the word, the fields and the works in the reading column, and
/// one ink action after the form on desktop and at the end on a phone.
class CollectionPage extends StatefulWidget {
  const CollectionPage({
    super.key,
    this.lede,
    required this.cover,
    required this.nameController,
    required this.aboutController,
    this.nameKey,
    this.nameProblem,
    this.aboutProblem,
    this.aboutMaxLength,
    required this.enabled,
    required this.isPublic,
    required this.onPublicChanged,
    required this.works,
    this.action,
    this.foot = const <Widget>[],
  });

  /// Said under the word, above the cover.
  final String? lede;
  final Widget cover;
  final TextEditingController nameController;
  final TextEditingController aboutController;

  /// Brings the name into view when it is what is missing.
  final Key? nameKey;
  final String? nameProblem;
  final String? aboutProblem;
  final int? aboutMaxLength;
  final bool enabled;
  final bool isPublic;
  final ValueChanged<bool> onPublicChanged;
  final CollectionWorksData works;

  /// The form action, kept with the fields on desktop and after the works on
  /// phones.
  final Widget? action;

  /// What follows the form and works, such as collaboration and removal.
  final List<Widget> foot;

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  /// The order of the works from the first choice on.
  List<String>? _kept;

  @override
  void initState() {
    super.initState();
    widget.works.search.addListener(_searched);
  }

  @override
  void didUpdateWidget(CollectionPage old) {
    super.didUpdateWidget(old);
    if (old.works.search == widget.works.search) return;
    old.works.search.removeListener(_searched);
    widget.works.search.addListener(_searched);
  }

  @override
  void dispose() {
    widget.works.search.removeListener(_searched);
    super.dispose();
  }

  void _searched() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final grid = KubusGrid.of(context);
    return KubusPage(
      title: l10n.commonCollection,
      place: KubusPlace.profile,
      // A window narrowed under the phone split while the desktop shell is
      // kept for unsaved input.
      shellMenu:
          context.getInheritedWidgetOfExactType<DesktopShellScope>() != null &&
              MediaQuery.sizeOf(context).width < KubusIslandMetrics.uprightFrom,
      side: [
        if (widget.lede != null) ...[
          KubusFamilyBrandText(widget.lede!, style: type.lede),
          const SizedBox(height: KubusSpace.s21),
        ],
        widget.cover,
        if (!grid.isDesktop) const SizedBox(height: KubusSpace.s34),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyedSubtree(
                key: widget.nameKey,
                child: CreatorTextBox(
                  key: const Key('collection_name'),
                  label: l10n.collectionNameLabel,
                  controller: widget.nameController,
                  enabled: widget.enabled,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
              if (widget.nameProblem != null) ...[
                const SizedBox(height: KubusSpace.s8),
                CreatorProblem(widget.nameProblem!),
              ],
              const SizedBox(height: KubusSpace.s21),
              CreatorTextBox(
                key: const Key('collection_about'),
                label: l10n.collectionAboutLabel,
                controller: widget.aboutController,
                enabled: widget.enabled,
                maxLines: 4,
                maxLength: widget.aboutMaxLength,
                textCapitalization: TextCapitalization.sentences,
              ),
              if (widget.aboutProblem != null) ...[
                const SizedBox(height: KubusSpace.s8),
                CreatorProblem(widget.aboutProblem!),
              ],
              const SizedBox(height: KubusSpace.s13),
              KubusCheckRow(
                key: const Key('collection_public'),
                label: '${l10n.commonPublic}, '
                    '${l10n.collectionSettingsPublicSubtitle}',
                title: Text(l10n.commonPublic),
                subtitle: Text(l10n.collectionSettingsPublicSubtitle),
                value: widget.isPublic,
                onChanged: widget.enabled ? widget.onPublicChanged : null,
              ),
              const SizedBox(height: KubusSpace.s34),
            ],
          ),
        ),
        if (grid.isDesktop && widget.action != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(
                top: KubusSpace.s34,
                bottom: KubusSpace.s55,
              ),
              child: widget.action!,
            ),
          ),
        ...CollectionWorks(
          widget.works,
          kept: _kept,
          onOrderSeen: (order) => _kept ??= order,
        ).slivers(context),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!grid.isDesktop && widget.action != null) ...[
                const SizedBox(height: KubusSpace.s34),
                widget.action!,
              ],
              if (widget.foot.isNotEmpty) ...[
                const SizedBox(height: KubusSpace.s34),
                ...widget.foot,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The cover at 4:3, or the drawn default of a collection, with its links.
class CollectionCover extends StatelessWidget {
  const CollectionCover({
    super.key,
    required this.recordId,
    this.bytes,
    this.url,
    this.onPick,
    this.onRemove,
  });

  /// Chooses which drawing stands where there is no picture.
  final String recordId;
  final Uint8List? bytes;
  final String? url;

  /// Null where the cover cannot be changed; no link is drawn then.
  final VoidCallback? onPick;

  /// Takes back a picture just chosen.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasPicture = bytes != null || (url ?? '').isNotEmpty;
    // The drawing's object, standing on the column's left edge.
    final drawing = Align(
      alignment: AlignmentDirectional.bottomStart,
      child: AspectRatio(
        aspectRatio: 156 / 182,
        child: ArtworkCoverFallback(recordId: recordId, small: true),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          image: hasPicture,
          label: hasPicture ? l10n.commonCoverImage : null,
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: bytes != null
                ? Image.memory(bytes!, fit: BoxFit.cover)
                : hasPicture
                    ? KubusCachedImage(
                        imageUrl: url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => drawing,
                      )
                    : drawing,
          ),
        ),
        if (onPick != null) ...[
          const SizedBox(height: KubusSpace.s8),
          Wrap(
            spacing: KubusSpace.s21,
            runSpacing: KubusSpace.s8,
            children: [
              CreatorLink(
                key: const Key('collection_cover_pick'),
                isInkAction: true,
                icon: KubusGlyph.camera,
                label: hasPicture
                    ? l10n.commonChangeCover
                    : l10n.collectionCoverAdd,
                onPressed: onPick,
              ),
              if (onRemove != null)
                CreatorLink(
                  isInkAction: true,
                  icon: KubusGlyph.trash,
                  label: l10n.commonRemove,
                  onPressed: onRemove,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The one ink action, with the links beside it: on a phone they stack and the
/// action takes the width, on desktop it stands at the column's right edge.
class CollectionActions extends StatelessWidget {
  const CollectionActions({
    super.key,
    this.action,
    this.links = const <Widget>[],
  });

  final Widget? action;
  final List<Widget> links;

  @override
  Widget build(BuildContext context) {
    final linkRow = Wrap(
      spacing: KubusSpace.s21,
      runSpacing: KubusSpace.s8,
      children: links,
    );
    if (!KubusGrid.of(context).isDesktop) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (action != null) action!,
          if (links.isNotEmpty) ...[
            const SizedBox(height: KubusSpace.s13),
            linkRow,
          ],
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: linkRow),
        if (action != null) ...[
          const SizedBox(width: KubusSpace.s21),
          action!,
        ],
      ],
    );
  }
}
