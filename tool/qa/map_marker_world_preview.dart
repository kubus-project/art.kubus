part of 'map_board_preview.dart';

class SampleMarker extends StatefulWidget {
  const SampleMarker({super.key});
  @override
  State<SampleMarker> createState() => _SampleMarkerState();
}

class _SampleMarkerState extends State<SampleMarker> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController(text: 'Emonian Man');
  final description =
      TextEditingController(text: 'Painted wall on the river side.');
  final category = TextEditingController();
  final radius = TextEditingController(text: '30');
  @override
  void dispose() {
    for (final c in [title, description, category, radius]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    void toggle(bool _) {}
    return MarkerComposer(
        formKey: form,
        close: noop,
        pinnedHere: true,
        subject: MarkerSubjectType.streetArt,
        types: MarkerSubjectType.values.toSet(),
        changeSubject: (_) {},
        layer: ArtMarkerType.streetArt,
        layers: ArtMarkerType.values.toSet(),
        changeLayer: (_) {},
        title: title,
        description: description,
        category: category,
        radius: radius,
        link: MarkerDisclosure(
            label: l.mapMarkerLinkExisting,
            child: Text(l.mapMarkerDialogAttachHint)),
        cover: MarkerCover(
            bytes: base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNgYAAAAAMAASsJTYQAAAAASUVORK5CYII='),
            pick: noop,
            remove: noop),
        placement: ColoredBox(
            color: KubusFamilyColors.of(context).panel,
            child: const Center(
                child:
                    MarkerMiniature(MarkerSubjectType.streetArt, width: 48))),
        draggable: true,
        coordinates: '46.0511, 14.5051',
        flags: markerFlags(l,
            active: true,
            public: true,
            community: false,
            proximity: true,
            publish: toggle,
            visibility: toggle,
            collaborate: toggle,
            requireNearby: toggle),
        submitLabel: l.mapMarkerAdd,
        submit: noop);
  }
}
