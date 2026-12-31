import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/art_marker.dart';
import '../../../models/map_marker_subject.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../common/kubus_account_watch.dart';
import '../../common/kubus_icon.dart';
import '../../common/kubus_pressable.dart';
import '../../common/kubus_square_title.dart';
import '../../creator/creator_kit.dart';
import '../../creator/flat/creator_fields.dart';
import '../map_family_chrome.dart';
import '../../common/kubus_ground.dart';

part 'marker_composer_controls.dart';

/// Links switch to a supported subject and its real records. Street art
/// itself is created with attribution, never attached to a phantom record.
class MarkerLinkOptions extends StatelessWidget {
  const MarkerLinkOptions(
      {super.key, required this.types, required this.select});
  final Set<MarkerSubjectType> types;
  final ValueChanged<MarkerSubjectType> select;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final choices = [
      for (final type in types)
        if (type != MarkerSubjectType.streetArt &&
            type != MarkerSubjectType.misc)
          _choice(context, true, markerSubjectLabel(l, type), false,
              () => select(type))
    ];
    if (choices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: KubusSpace.s13),
      child: Wrap(spacing: 8, runSpacing: 8, children: choices),
    );
  }
}

/// Labels and error text use the same readable size as the map.
class MarkerFieldFrame extends StatelessWidget {
  const MarkerFieldFrame({super.key, required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (child is CreatorTextBox) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: CreatorLabel(label)),
        const SizedBox(height: KubusSpace.s8),
        Semantics(label: label, child: child),
      ],
    );
  }
}

/// Both entry points keep their own draft, persistence and subject rules.
/// Only the field order and the controls are shared.
class MarkerComposer extends StatelessWidget {
  const MarkerComposer(
      {super.key,
      required this.formKey,
      required this.subject,
      required this.types,
      required this.changeSubject,
      required this.layer,
      required this.layers,
      required this.changeLayer,
      required this.title,
      required this.description,
      required this.category,
      required this.link,
      required this.placement,
      required this.coordinates,
      required this.radius,
      required this.flags,
      required this.submit,
      required this.submitLabel,
      this.close,
      this.onDelete,
      this.cover,
      this.variant,
      this.extra,
      this.manual,
      this.nearbyRecordTitle,
      this.onOpenNearbyRecord,
      this.showHeader = true,
      this.pinnedHere = false,
      this.draggable = false,
      this.scrollable = true,
      this.gutter = true});
  final GlobalKey<FormState> formKey;
  final MarkerSubjectType subject;
  final Set<MarkerSubjectType> types;
  final ValueChanged<MarkerSubjectType> changeSubject;
  final ArtMarkerType layer;
  final Set<ArtMarkerType> layers;
  final ValueChanged<ArtMarkerType> changeLayer;
  final TextEditingController title, description, category, radius;
  final Widget link, placement;
  final String coordinates, submitLabel;
  final List<MarkerFlag> flags;
  final VoidCallback? submit;
  final VoidCallback? close, onDelete;
  final Widget? cover, extra, manual;
  final Widget? variant;
  final String? nearbyRecordTitle;
  final VoidCallback? onOpenNearbyRecord;
  final bool showHeader, pinnedHere, draggable;
  final bool scrollable;

  /// Keeps the board's own side margins. Off on a page that brings its own.
  final bool gutter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final c = KubusFamilyColors.of(context);
    final t = KubusFamilyType.of(context);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 1050 &&
          MediaQuery.textScalerOf(context).scale(17) <= 22;
      final stackedNote = !wide &&
          (box.maxWidth < 350 ||
              l.spatialLibraryMarkerLabel.length > 7 ||
              MediaQuery.textScalerOf(context).scale(15) > 18);
      // At small widths the square title can fall back to horizontal type.
      // Keep that text clear of both the back and the edit actions.
      final reserveActions = wide
          ? box.maxWidth < 1204 && l.spatialLibraryMarkerLabel.length > 7
          : stackedNote || onDelete != null;
      final note = Text(pinnedHere ? l.mapMarkerPinned : l.mapMarkerPinPosition,
          textAlign: wide ? TextAlign.start : TextAlign.end, style: t.small);
      final head = Stack(children: [
        Padding(
            padding: EdgeInsets.only(
                top: wide
                    ? (reserveActions ? 91 : 26)
                    : (reserveActions ? 56 : 8),
                left: wide ? 0 : 21,
                right: wide ? 0 : 21),
            child: KubusSquareTitle(
                title: l.spatialLibraryMarkerLabel,
                maxWidth: wide || stackedNote ? 301 : 241,
                square: wide ? 10 : 8,
                contentGap: wide ? 0 : 11.5)),
        if (close != null && !wide)
          Positioned(
              left: 8,
              top: 8,
              child: MapSquare(l.commonBack, KubusGlyph.back, close)),
        Positioned(
            top: wide ? 39 : 8,
            right: wide ? null : 8,
            left: wide ? 0 : null,
            child: Row(children: [
              if (onDelete != null)
                MapSquare(
                    l.manageMarkersDeleteButton, KubusGlyph.trash, onDelete),
              if (close != null)
                MapSquare(l.manageMarkersCloseTooltip, KubusGlyph.close, close)
            ])),
        if (!stackedNote)
          Padding(
              padding: EdgeInsets.only(
                  top: wide ? 225 : 114,
                  left: wide ? 104 : box.maxWidth * .518,
                  right: wide ? 0 : 21,
                  bottom: 13),
              child: note)
      ]);
      final left =
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l.mapMarkerHere,
            style: t.heading.copyWith(fontSize: wide ? 23 : 21, height: 1.24)),
        const SizedBox(height: 13),
        _SubjectGrid(
            types: types, subject: subject, change: changeSubject, wide: wide),
        if (variant != null) ...[
          const SizedBox(height: 13),
          variant!,
        ],
        SizedBox(height: wide ? 26 : 33),
        link,
        const SizedBox(height: 34),
        MarkerFieldFrame(
            label: l.commonTitle,
            child: CreatorTextBox(
                controller: title,
                label: l.commonTitle,
                fieldHeight: 48,
                validator: (value) {
                  final v = (value ?? '').trim();
                  if (v.isEmpty) return l.mapMarkerDialogEnterTitleError;
                  return v.length < 3
                      ? l.mapMarkerDialogTitleMinLengthError(3)
                      : null;
                })),
        const SizedBox(height: 21),
        MarkerFieldFrame(
            label: l.communityArtFeedAboutButton,
            child: CreatorTextBox(
                controller: description,
                label: l.communityArtFeedAboutButton,
                fieldHeight: 96,
                maxLines: 3,
                maxLength: CreatorDescriptionTextField.maxDescriptionLength,
                validator: (value) {
                  final v = (value ?? '').trim();
                  if (v.isEmpty) return l.mapMarkerDialogEnterDescriptionError;
                  if (v.length >
                      CreatorDescriptionTextField.maxDescriptionLength) {
                    return l.creatorDescriptionTooLongError;
                  }
                  return v.length < 10
                      ? l.mapMarkerDialogDescriptionMinLengthError(10)
                      : null;
                })),
        if (cover != null) ...[const SizedBox(height: 21), cover!],
        if (extra != null) ...[const SizedBox(height: 21), extra!],
      ]);
      final primary = <ArtMarkerType>{
        layer,
        ArtMarkerType.streetArt,
        ArtMarkerType.artwork,
        ArtMarkerType.other
      }.where(layers.contains).take(3).toList();
      final right =
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CreatorChoice<ArtMarkerType>(
          label: l.mapMarkerLayer,
          options: [for (final type in primary) (type, _layerLabel(l, type))],
          selected: layer,
          onSelected: changeLayer,
          style: CreatorChoiceStyle.markerLayer,
          wide: wide,
          trailing: layers.length > primary.length
              ? PopupMenuButton<ArtMarkerType>(
                  tooltip: l.mapMarkerDialogMarkerLayerLabel,
                  icon: const KubusIcon(KubusGlyph.more),
                  onSelected: changeLayer,
                  itemBuilder: (_) => [
                    for (final type in layers.difference(primary.toSet()))
                      PopupMenuItem(
                        value: type,
                        child: Text(_layerLabel(l, type), style: t.body),
                      )
                  ],
                )
              : null,
        ),
        const SizedBox(height: 30),
        Text(l.mapMarkerPlace,
            style: t.heading.copyWith(fontSize: wide ? 23 : 21, height: 1.24)),
        const SizedBox(height: 13),
        SizedBox(height: wide ? 233 : 144, child: placement),
        const SizedBox(height: 13),
        Text(draggable ? l.mapMarkerDrag(coordinates) : coordinates,
            style: t.small),
        if (nearbyRecordTitle != null && onOpenNearbyRecord != null) ...[
          const SizedBox(height: 5),
          KubusPressable(
              label: l.mapMarkerNearbyExisting(nearbyRecordTitle!),
              onPressed: onOpenNearbyRecord,
              child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l.mapMarkerNearbyExisting(nearbyRecordTitle!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.small.copyWith(
                      color: c.secondary,
                      decoration: TextDecoration.underline,
                      decorationColor: c.secondary,
                    ),
                  ))),
        ],
        const SizedBox(height: 21),
        _label(context, l.mapMarkerRange),
        ValueListenableBuilder(
            valueListenable: radius,
            builder: (context, value, _) {
              final selected = double.tryParse(value.text);
              final selectedChoice = selected == null
                  ? null
                  : selected.roundToDouble() == selected
                      ? selected.toInt()
                      : selected;
              final choices = <num>[10, 30, 100];
              if (selectedChoice != null && !choices.contains(selectedChoice)) {
                choices.add(selectedChoice);
              }
              choices.sort();
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final meters in choices)
                  _choice(context, wide, l.commonDistanceM(meters),
                      selected == meters, () => radius.text = meters.toString())
              ]);
            }),
        const SizedBox(height: 34),
        for (final flag in flags) ...[flag, const SizedBox(height: 8)],
        SizedBox(height: wide ? 13 : 20),
        KubusPressable(
            label: submitLabel,
            onPressed: submit,
            child: Container(
                color: submit == null ? c.secondary : c.ink,
                alignment: Alignment.center,
                constraints: const BoxConstraints(minHeight: 55),
                child: Text(submitLabel,
                    style: t.control.copyWith(color: c.ground)))),
      ]);
      final details =
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CreatorTextBox(
            controller: category,
            label: l.mapMarkerDialogCategoryLabel,
            fieldHeight: 48),
        const SizedBox(height: 13),
        CreatorTextBox(
            controller: radius,
            label: l.manageMarkersActivationRadiusLabel,
            fieldHeight: 48,
            keyboardType: const TextInputType.numberWithOptions(decimal: true)),
        if (manual != null) ...[const SizedBox(height: 13), manual!]
      ]);
      final form = Form(
          key: formKey,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (wide)
              Padding(
                  padding: const EdgeInsets.fromLTRB(21, 0, 40, 0),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showHeader)
                          SizedBox(
                              width: box.maxWidth >= 1240
                                  ? 345
                                  : box.maxWidth * .25,
                              child: head),
                        Expanded(
                            child: Padding(
                                padding: const EdgeInsets.only(top: 40),
                                child: left)),
                        const SizedBox(width: 21),
                        Expanded(
                            child: Padding(
                                padding: const EdgeInsets.only(top: 40),
                                child: right))
                      ]))
            else ...[
              if (showHeader) head,
              if (showHeader && stackedNote)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 21),
                    child: note),
              Padding(
                  padding: gutter
                      ? const EdgeInsets.fromLTRB(21, 21, 21, 34)
                      : const EdgeInsets.only(bottom: 34),
                  child: left),
              Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter ? 21 : 0),
                  child: right)
            ],
            Padding(
                padding: EdgeInsets.fromLTRB(
                    wide
                        ? (box.maxWidth >= 1240 ? 366 : box.maxWidth * .25 + 21)
                        : (gutter ? 21 : 0),
                    13,
                    wide ? 40 : (gutter ? 21 : 0),
                    gutter ? 34 : 0),
                child: MarkerDisclosure(
                    label: l.commonDetails,
                    icon: KubusGlyph.edit,
                    child: details)),
          ]));
      return KubusGround(
        child: scrollable
            ? SingleChildScrollView(
                primary: false,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: form,
              )
            : form,
      );
    });
  }
}

typedef MarkerFlagData = ({
  String label,
  String? hint,
  bool value,
  ValueChanged<bool> change
});
List<MarkerFlag> markerFlags(AppLocalizations l,
        {required bool active,
        required bool public,
        required bool community,
        required bool proximity,
        required ValueChanged<bool> publish,
        required ValueChanged<bool> visibility,
        required ValueChanged<bool> collaborate,
        required ValueChanged<bool> requireNearby}) =>
    [
      MarkerFlag((
        label: l.manageMarkersPublishedToggleTitle,
        hint: l.mapMarkerPublishedHint,
        value: active,
        change: publish
      )),
      MarkerFlag((
        label: l.commonPublic,
        hint: l.mapMarkerPublicHint,
        value: public,
        change: visibility
      )),
      MarkerFlag((
        label: l.mapMarkerCommunityAdd,
        hint: null,
        value: community,
        change: collaborate
      )),
      MarkerFlag((
        label: l.mapMarkerNeedsYou,
        hint: l.mapMarkerRadiusHint,
        value: proximity,
        change: requireNearby
      )),
    ];

class MarkerFlag extends StatelessWidget {
  const MarkerFlag(this.data, {super.key});
  final MarkerFlagData data;
  @override
  Widget build(BuildContext context) {
    final t = KubusFamilyType.of(context), c = KubusFamilyColors.of(context);
    return KubusPressable(
        label: [data.label, if (data.hint != null) data.hint!].join(', '),
        selected: data.value,
        onPressed: () => data.change(!data.value),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 55),
            child: Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(data.label, style: data.value ? t.control : t.body),
                    if (data.hint != null) Text(data.hint!, style: t.small)
                  ])),
              Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                      color: data.value ? c.ink : c.ground,
                      border: Border.all(
                          width: 2, color: data.value ? c.ink : c.secondary)),
                  child: data.value
                      ? KubusIcon(KubusGlyph.check, color: c.ground, size: 18)
                      : null)
            ])));
  }
}
