part of 'marker_composer.dart';

class MarkerField extends StatelessWidget {
  const MarkerField(
      {super.key,
      required this.controller,
      required this.label,
      this.validator,
      this.lines = 1,
      this.numeric = false,
      this.onChanged,
      this.hint,
      this.helper,
      this.readOnly = false});
  final TextEditingController controller;
  final String label;
  final String? hint, helper;
  final FormFieldValidator<String>? validator;
  final int lines;
  final bool numeric, readOnly;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    final c = KubusFamilyColors.of(context);
    final border = OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(width: 2, color: c.ink));
    return MarkerFieldFrame(
        label: label,
        child: TextFormField(
            controller: controller,
            validator: validator,
            onChanged: onChanged,
            readOnly: readOnly,
            keyboardType: numeric
                ? const TextInputType.numberWithOptions(
                    decimal: true, signed: true)
                : null,
            style: KubusFamilyType.of(context).body,
            minLines: lines,
            maxLines: lines == 1 ? 1 : null,
            decoration: InputDecoration(
                constraints: BoxConstraints(minHeight: lines == 1 ? 48 : 96),
                visualDensity: VisualDensity.standard,
                isDense: false,
                helperStyle: KubusFamilyType.of(context).small,
                errorStyle: KubusFamilyType.of(context)
                    .small
                    .copyWith(color: c.artMember),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                    borderSide: BorderSide(width: 2, color: c.active)),
                filled: true,
                fillColor: c.ground,
                hintText: hint,
                helperText: helper,
                helperMaxLines: 5,
                errorMaxLines: 5,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 10))));
  }
}

Widget _label(BuildContext context, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(value,
        style: KubusFamilyType.of(context)
            .smallStrong
            .copyWith(color: KubusFamilyColors.of(context).secondary)));

Widget _choice(BuildContext context, bool wide, String label, bool selected,
    VoidCallback press) {
  final t = KubusFamilyType.of(context), c = KubusFamilyColors.of(context);
  return KubusPressable(
      label: label,
      selected: selected,
      onPressed: press,
      child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
              color: !wide && selected ? c.ink : c.ground,
              border: wide
                  ? Border.all(color: selected ? c.ink : c.offset, width: 2)
                  : null),
          child: Text(label,
              style: (selected || wide ? t.control : t.body).copyWith(
                  color: !wide && selected
                      ? c.ground
                      : selected || wide
                          ? c.ink
                          : c.secondary))));
}

class MarkerMiniature extends StatelessWidget {
  const MarkerMiniature(this.type, {super.key, this.width = 38});
  final MarkerSubjectType type;
  final double width;
  @override
  Widget build(BuildContext context) {
    final name =
        type == MarkerSubjectType.group || type == MarkerSubjectType.misc
            ? 'other'
            : type.name;
    final theme = Theme.of(context).brightness.name;
    return Transform.scale(
        scale: width > 40 ? 1.95 : 1.75,
        child: SvgPicture.asset('assets/map_filters/${name}_$theme.svg',
            width: width, height: width * .89, excludeFromSemantics: true));
  }
}

class _SubjectGrid extends StatelessWidget {
  const _SubjectGrid(
      {required this.types,
      required this.subject,
      required this.change,
      required this.wide});
  final Set<MarkerSubjectType> types;
  final MarkerSubjectType subject;
  final ValueChanged<MarkerSubjectType> change;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final c = KubusFamilyColors.of(context), l = AppLocalizations.of(context)!;
    const other = {MarkerSubjectType.group, MarkerSubjectType.misc};
    final group = other.intersection(types);
    final items = [
      MarkerSubjectType.artwork,
      MarkerSubjectType.streetArt,
      MarkerSubjectType.institution,
      MarkerSubjectType.event,
      MarkerSubjectType.exhibition,
      if (group.isNotEmpty) group.first
    ].where(types.contains);
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth >= 320 &&
              MediaQuery.textScalerOf(context).scale(15) <= 17
          ? 3
          : box.maxWidth >= 240
              ? 2
              : 1;
      final gap = wide ? 13.0 : 10.0;
      return Wrap(spacing: gap, runSpacing: wide ? 13 : 12, children: [
        for (final item in items)
          Builder(builder: (context) {
            final combined = other.contains(item) && group.length > 1;
            final selected =
                combined ? other.contains(subject) : subject == item;
            final label =
                combined ? l.mapMarkerGroupOther : markerSubjectLabel(l, item);
            return KubusPressable(
                label: label,
                selected: selected,
                onPressed: () async {
                  if (!combined) {
                    if (!selected) change(item);
                    return;
                  }
                  final choice = await showModalBottomSheet<MarkerSubjectType>(
                      context: context,
                      backgroundColor: c.ground,
                      shape: const RoundedRectangleBorder(),
                      builder: (context) => SafeArea(
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                for (final type in group)
                                  ListTile(
                                      title: Text(markerSubjectLabel(l, type),
                                          style: KubusFamilyType.of(context)
                                              .control),
                                      onTap: () => Navigator.pop(context, type))
                              ])));
                  if (context.mounted && choice != null && choice != subject) {
                    change(choice);
                  }
                },
                child: Container(
                    width: !wide && cols == 3
                        ? (box.maxWidth - 30) / cols
                        : (box.maxWidth - (cols - 1) * gap) / cols,
                    constraints: BoxConstraints(minHeight: wide ? 98 : 92),
                    padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
                    decoration: BoxDecoration(
                        color: selected ? c.ground : c.panel,
                        border: selected
                            ? Border.all(color: c.ink, width: 3)
                            : null),
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          MarkerMiniature(item),
                          Text(label,
                              textAlign: TextAlign.center,
                              style: KubusFamilyType.of(context).smallStrong)
                        ])));
          })
      ]);
    });
  }
}

class MarkerDisclosure extends StatefulWidget {
  const MarkerDisclosure(
      {super.key,
      required this.label,
      required this.child,
      this.icon = KubusGlyph.add,
      this.open = false});
  final String label;
  final Widget child;
  final KubusGlyph icon;
  final bool open;
  @override
  State<MarkerDisclosure> createState() => _MarkerDisclosureState();
}

class _MarkerDisclosureState extends State<MarkerDisclosure> {
  late bool open = widget.open;
  @override
  Widget build(BuildContext context) {
    final c = KubusFamilyColors.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KubusPressable(
          label: widget.label,
          selected: open,
          onPressed: () => setState(() => open = !open),
          child: CustomPaint(
              painter: widget.icon == KubusGlyph.add
                  ? _LinkBorder(c.secondary)
                  : null,
              child: Container(
                  constraints: const BoxConstraints(minHeight: 55),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                  child: Row(children: [
                    KubusIcon(open ? KubusGlyph.minus : widget.icon, size: 21),
                    const SizedBox(width: 13),
                    Expanded(
                        child: Text(widget.label,
                            style: KubusFamilyType.of(context).control))
                  ])))),
      Offstage(
          offstage: !open,
          child: ExcludeFocus(excluding: !open, child: widget.child))
    ]);
  }
}

class _LinkBorder extends CustomPainter {
  const _LinkBorder(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final edge = Path()..addRect((Offset.zero & size).deflate(1));
    for (final m in edge.computeMetrics()) {
      for (double d = 0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, d + 6), p);
      }
    }
  }

  @override
  bool shouldRepaint(_LinkBorder oldDelegate) => oldDelegate.color != color;
}

class MarkerCover extends StatelessWidget {
  const MarkerCover(
      {super.key,
      required this.bytes,
      required this.pick,
      required this.remove,
      this.existing});
  final Uint8List? bytes;
  final VoidCallback pick, remove;
  final Widget? existing;
  @override
  Widget build(BuildContext context) {
    final c = KubusFamilyColors.of(context),
        t = KubusFamilyType.of(context),
        l = AppLocalizations.of(context)!;
    Widget action(String label, KubusGlyph icon, VoidCallback press) =>
        KubusPressable(
            label: label,
            onPressed: press,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(children: [
                  KubusIcon(icon, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(label,
                          style: t.control
                              .copyWith(decoration: TextDecoration.underline)))
                ])));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _label(context, l.mapMarkerCoverNeeded),
      Row(children: [
        Flexible(
            flex: 2,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 134),
                child: AspectRatio(
                    aspectRatio: 1,
                    child: ColoredBox(
                        color: c.photo,
                        child: bytes == null
                            ? existing
                            : Image.memory(bytes!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink()))))),
        const SizedBox(width: 13),
        Expanded(
            flex: 3,
            child: Column(children: [
              action(
                  bytes == null && existing == null
                      ? l.mapMarkerDialogUploadCover
                      : l.commonChange,
                  KubusGlyph.camera,
                  pick),
              if (bytes != null) ...[
                const SizedBox(height: 4),
                action(l.commonRemove, KubusGlyph.close, remove)
              ]
            ]))
      ])
    ]);
  }
}

String markerSubjectLabel(AppLocalizations l10n, MarkerSubjectType type) {
  switch (type) {
    case MarkerSubjectType.artwork:
      return l10n.mapMarkerSubjectTypeArtwork;
    case MarkerSubjectType.streetArt:
      return l10n.analyticsMetricPublicStreetArtAddedLabel;
    case MarkerSubjectType.exhibition:
      return l10n.mapMarkerSubjectTypeExhibition;
    case MarkerSubjectType.institution:
      return l10n.mapMarkerSubjectTypeInstitution;
    case MarkerSubjectType.event:
      return l10n.mapMarkerSubjectTypeEvent;
    case MarkerSubjectType.group:
      return l10n.mapMarkerSubjectTypeGroup;
    case MarkerSubjectType.misc:
      return l10n.mapMarkerSubjectTypeMisc;
  }
}

String _layerLabel(AppLocalizations l10n, ArtMarkerType type) {
  switch (type) {
    case ArtMarkerType.artwork:
      return l10n.mapMarkerLayerArtwork;
    case ArtMarkerType.streetArt:
      return l10n.analyticsMetricPublicStreetArtAddedLabel;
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
  }
}
