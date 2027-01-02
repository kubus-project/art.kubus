import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/prepared_scan/prepared_scan_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../models/kubus_node_models.dart';
import '../../models/prepared_scan.dart';
import '../../providers/profile_provider.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/artwork_navigation.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/common/kubus_check_square.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_icon.dart';
import '../../widgets/common/kubus_pressable.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/creator/flat/unsaved_guard.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/legal_document_link_action.dart';
import '../../widgets/navigation/kubus_family_header.dart';
import '../../widgets/profile/family_page_measure.dart';
import '../../widgets/public_entity_not_found_body.dart';
import '../../widgets/spatial/walk/walk_stage.dart';
import '../../widgets/spatial/walk/walk_viewport.dart';
import '../desktop/desktop_shell.dart';
import '../../widgets/navigation/kubus_island.dart';

const double _stageWidth = 560;
const int _noteLength = 500;

/// Where the artist looks at the 3D view the team prepared and says yes or not
/// yet. Private: nothing here is kept on the device or counted.
class PreparedScanScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const PreparedScanScreen({
    required this.artworkId,
    this.api = const BackendPreparedScanApi(),
    super.key,
  });

  final String artworkId;
  final PreparedScanApi api;

  /// The in-app address; no public page or sitemap names it.
  static String pathFor(String artworkId) =>
      '/prepared-scan/${Uri.encodeComponent(artworkId)}';

  @override
  bool get ownsDesktopBack => true;

  @override
  State<PreparedScanScreen> createState() => _PreparedScanScreenState();
}

class _PreparedScanScreenState extends State<PreparedScanScreen> {
  late PreparedScanController _scan;
  final TextEditingController _note = TextEditingController();
  final FocusNode _noteFocus = FocusNode();
  bool _writing = false;
  String? _account;

  @override
  void initState() {
    super.initState();
    _scan = PreparedScanController(artworkId: widget.artworkId, api: widget.api)
      ..addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = context.watch<ProfileProvider>().accountKey;
    if (account != _account) {
      // What was typed belongs to the account that typed it.
      _note.clear();
      _writing = false;
      _account = account;
    }
    // After the frame: the controller tells its listeners to build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scan.setAccount(_account);
    });
  }

  @override
  void dispose() {
    _scan.dispose();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Opens or closes the note field. The keyboard goes to it: autofocus would
  /// not, while the action that opened it still holds the focus.
  void _toggleNote() {
    setState(() => _writing = !_writing);
    if (!_writing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _writing) _noteFocus.requestFocus();
    });
  }

  void _signIn(String label) {
    const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: label,
      returnRoute: PreparedScanScreen.pathFor(widget.artworkId),
      sourceScreen: 'prepared_scan',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final grid = KubusGrid.of(context);
    final colors = KubusFamilyColors.of(context);
    // Between a change of account and the next frame the controller still
    // holds the account before; none of it is drawn.
    final stale = context.read<ProfileProvider>().accountKey != _account;
    final head = _Head(
      word: l.scanAnswerWord,
      celebrate: _scan.celebrate && !stale,
      gutter: grid.isDesktop ? 0 : grid.gutter,
    );
    if (!stale && _scan.status == PreparedScanStatus.unavailable) {
      return Scaffold(
        backgroundColor: colors.ground,
        body: const SafeArea(
          child: PublicEntityNotFoundBody(reserveCompactRail: true),
        ),
      );
    }
    final body = stale ? const SizedBox.shrink() : _body(context, l);
    return CreatorUnsavedGuard(
      dirty: _writing && _note.text.isNotEmpty && _scan.scan?.offered == true,
      child: Scaffold(
        backgroundColor: colors.ground,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 21, bottom: 89),
            child: FamilyPageMeasure(
              child: grid.isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(width: grid.titleX),
                        SizedBox(width: grid.span(3), child: head),
                        SizedBox(width: grid.gap),
                        // The grid counts the window; beside the rail there is less.
                        Flexible(
                          child: SizedBox(width: grid.span(8), child: body),
                        ),
                      ],
                    )
                  : Padding(
                      padding: EdgeInsets.only(
                        left: KubusIslandScope.maybeOf(context)?.uprightInset ??
                            0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          head,
                          Padding(
                            padding:
                                EdgeInsets.symmetric(horizontal: grid.gutter),
                            child: body,
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppLocalizations l) {
    final type = KubusFamilyType.of(context);
    final scan = _scan.scan;
    final profile = context.watch<ProfileProvider>();
    final loading = Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        label: l.commonLoading,
        child: const InlineLoading(width: 24, height: 24, tileSize: 6),
      ),
    );
    switch (_scan.status) {
      case PreparedScanStatus.loading:
        return loading;
      case PreparedScanStatus.signedOut:
        // Signed in, and only the profile is missing: no sign-in helps then.
        if (profile.isAccountArriving) return loading;
        if (profile.isAccountUnread) {
          return _Note(
            text: l.commonDidNotLoad,
            action: l.commonRetry,
            onPressed: profile.readAccountAgain,
          );
        }
        return _Note(
          text: l.scanAnswerSignIn,
          action: l.commonSignIn,
          onPressed: () => _signIn(l.scanAnswerSignIn),
        );
      case PreparedScanStatus.unavailable:
        return const SizedBox.shrink();
      case PreparedScanStatus.failed:
        return _Note(
          text: l.scanAnswerLost,
          action: l.commonRetry,
          onPressed: _scan.load,
        );
      case PreparedScanStatus.loaded:
        break;
    }
    if (scan == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (_scan.changed)
          Padding(
            padding: const EdgeInsets.only(bottom: 13),
            child: Semantics(
              liveRegion: true,
              child: Text(l.scanAnswerChanged, style: type.control),
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _stageWidth),
          child: Column(
            key: const Key('scan-answer-stage'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (scan.files.isNotEmpty) _stage(context, l, scan),
              if (_scan.needsComputer)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l.scanAnswerComputer, style: type.body),
                ),
              const SizedBox(height: 13),
              Text(scan.artworkTitle,
                  style: type.subheading.copyWith(height: 28 / 21)),
            ],
          ),
        ),
        const SizedBox(height: 34),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _stageWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _words(context, l, scan),
          ),
        ),
      ],
    );
  }

  Widget _stage(BuildContext context, AppLocalizations l, PreparedScan scan) {
    final ground = KubusFamilyColors.of(context).ground;
    final digest = scan.candidateDigest;
    final taken = scan.capturedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return WalkStageFrame(
      picture: AspectRatio(
        aspectRatio: 4 / 5,
        child: ColoredBox(color: ground),
      ),
      history: ArtworkSpatialHistory(history: <ArtworkSpatialCapture>[
        ArtworkSpatialCapture(
          // A changed offer is another capture, so it is loaded anew.
          id: digest ?? scan.artworkId,
          artworkId: scan.artworkId,
          capturedAt: taken,
          publishedAt: taken,
          version: 1,
          variants: <SpatialVariant>[for (final f in scan.files) f.variant],
          isCurrent: true,
        ),
      ]),
      title: scan.artworkTitle,
      closable: false,
      showDate: false,
      onClose: () {},
      source: WalkSource(
        url: (variant) => scan.files
            .where((f) => f.cid == variant.cid)
            .map(widget.api.fileUrl)
            .firstOrNull,
        headers: widget.api.fileHeaders,
        transform: scan.transform,
        // The bytes go past the security gate. A read goes through it, so an
        // expired session is renewed before the file is asked for again.
        restore: () async {
          await widget.api.restoreSession();
          await widget.api.read(widget.artworkId);
        },
      ),
      finestLabel: l.scanAnswerFinest,
      onShown: (variant) => _scan.shown(
        scan.files.firstWhere((f) => f.cid == variant.cid).slot,
        digest,
      ),
      onFinerFailed: (_, arrived) => _scan.finerFailed(arrived: arrived),
      onFailed: _scan.stageFailed,
    );
  }

  List<Widget> _words(
      BuildContext context, AppLocalizations l, PreparedScan scan) {
    final type = KubusFamilyType.of(context);
    final permission = scan.permission;
    final captured = scan.capturedAt?.toLocal();
    final means = <String>[
      if (permission?.display == true && scan.publicView) l.scanAnswerMeansSee,
      if (permission?.downloads == true && scan.publicDownload)
        l.scanAnswerMeansDownload,
      if (permission?.ipfs == true && scan.copiesMayRemain)
        l.scanAnswerMeansCopies,
    ];
    return <Widget>[
      if (scan.offered) ...<Widget>[
        Text(
          scan.capturedByArtist ? l.scanAnswerIntroOwn : l.scanAnswerIntroOther,
          style: type.body,
        ),
        const SizedBox(height: 21),
      ],
      if (captured != null)
        _Fact(l.scanAnswerScannedOn,
            KubusDateFormat.long(captured, locale: l.localeName)),
      if (scan.capturedBy != null) _Fact(l.scanAnswerBy, scan.capturedBy!),
      if (scan.files.isNotEmpty)
        _Fact(
          l.scanAnswerFiles(scan.files.length),
          scan.files.map((f) => _size(f.sizeBytes)).join(' · '),
        ),
      const SizedBox(height: 34),
      if (scan.offered) ...<Widget>[
        Semantics(
          header: true,
          child: Text(l.scanAnswerMeansTitle, style: type.subheading),
        ),
        const SizedBox(height: 13),
        for (final line in <String>[...means, l.scanAnswerMeansCheck])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: KubusFamilyBrandText(line, style: type.body),
          ),
        _TextAction(
          key: const Key('scan-answer-terms'),
          text: l.scanAnswerTerms,
          onPressed: () => launchUrl(
            LegalLinks.of(LegalDocument.termsOfUse, l.localeName),
            mode: LaunchMode.externalApplication,
          ),
        ),
        const SizedBox(height: 21),
      ],
      if (_scan.lost)
        Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: Semantics(
            liveRegion: true,
            child: Text(l.scanAnswerLost, style: type.control),
          ),
        ),
      ..._answer(context, l, scan),
    ];
  }

  List<Widget> _answer(
      BuildContext context, AppLocalizations l, PreparedScan scan) {
    final type = KubusFamilyType.of(context);
    Widget said(String text) => Semantics(
          liveRegion: true,
          child: KubusFamilyBrandText(text, style: type.control),
        );
    switch (scan.state) {
      case 'confirmed' || 'publishing':
        return <Widget>[said(l.scanAnswerThanksYes)];
      case 'declined':
        return <Widget>[said(l.scanAnswerThanksNo)];
      case 'public':
        return <Widget>[
          said(l.scanAnswerLive),
          _TextAction(
            text: l.scanAnswerSeeWork,
            onPressed: () => openArtwork(context, widget.artworkId),
          ),
        ];
    }
    if (!scan.offered) return <Widget>[said(l.scanAnswerUnavailable)];
    // A "not yet" that got no reply is sent again with Send itself.
    if (_scan.unsure && !_scan.lost && _writing) {
      return _noteForm(context, l);
    }
    if (_scan.unsure) {
      return <Widget>[
        _TextAction(
          key: const Key('scan-answer-retry'),
          text: l.commonRetry,
          onPressed: _scan.pending ? null : _scan.recheck,
        ),
      ];
    }
    if (!scan.canConfirm) return <Widget>[said(l.scanAnswerCannot)];
    final missing = _scan.missing;
    return <Widget>[
      if (scan.capturedByArtist)
        _Tick(
          text: l.scanAnswerTick,
          value: _scan.ownCapture,
          onChanged: _scan.pending ? null : _scan.setOwnCapture,
        ),
      const SizedBox(height: 13),
      if (_scan.refused)
        Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: said(_scan.tooMany ? l.scanAnswerTooMany : l.scanAnswerCannot),
        ),
      _InkButton(
        key: const Key('scan-answer-yes'),
        text: l.scanAnswerYes,
        onPressed: missing == null && !_scan.pending ? _scan.confirm : null,
      ),
      // A file that failed to load is already said under the stage, with
      // Retry; one that no device here shows is said here.
      if (missing != null &&
          (missing != PreparedScanMissing.failed || _scan.lightUnshowable))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text(
              switch (missing) {
                PreparedScanMissing.view => l.scanAnswerNeedView,
                PreparedScanMissing.finest => l.scanAnswerNeedFinest,
                PreparedScanMissing.tick => l.scanAnswerNeedTick,
                PreparedScanMissing.failed => l.walkFailed,
              },
              style: type.small,
            ),
          ),
        ),
      const SizedBox(height: 13),
      _TextAction(
        key: const Key('scan-answer-not-yet'),
        text: l.scanAnswerNotYet,
        onPressed: _toggleNote,
      ),
      if (_writing) ..._noteForm(context, l),
    ];
  }

  List<Widget> _noteForm(BuildContext context, AppLocalizations l) {
    final type = KubusFamilyType.of(context);
    final length = _note.text.length;
    return <Widget>[
      Text(l.scanAnswerNoteLabel, style: type.control),
      const SizedBox(height: 8),
      TextField(
        key: const Key('scan-answer-note'),
        controller: _note,
        focusNode: _noteFocus,
        minLines: 3,
        maxLines: 8,
        inputFormatters: <TextInputFormatter>[_ServerLength()],
        style: type.body,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          border: const OutlineInputBorder(),
          counterText: '$length/$_noteLength',
          semanticCounterText: MaterialLocalizations.of(context)
              .remainingTextFieldCharacterCount(_noteLength - length),
        ),
      ),
      _TextAction(
        key: const Key('scan-answer-send'),
        text: l.commonSend,
        onPressed: _scan.pending || _note.text.trim().isEmpty
            ? null
            : () => _scan.decline(_note.text),
      ),
      if (_scan.noteUnsent)
        Semantics(
          liveRegion: true,
          child: Text(
            _scan.tooMany ? l.scanAnswerTooMany : l.scanAnswerNotSent,
            style: type.body,
          ),
        ),
    ];
  }

  static String _size(int bytes) =>
      '${math.max(1, (bytes / (1024 * 1024)).round())} MB';
}

/// The server counts a note as JavaScript does, in UTF-16 units, which is what
/// [String.length] counts. A sign is never cut in two.
class _ServerLength extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length <= _noteLength) return newValue;
    if (oldValue.text.length >= _noteLength && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final kept = StringBuffer();
    for (final sign in newValue.text.characters) {
      if (kept.length + sign.length > _noteLength) break;
      kept.write(sign);
    }
    return TextEditingValue(
      text: kept.toString(),
      selection: TextSelection.collapsed(
        offset: newValue.selection.extentOffset.clamp(0, kept.length),
      ),
    );
  }
}

/// The page's one head: Back and the word in squares.
class _Head extends StatefulWidget {
  const _Head({
    required this.word,
    required this.celebrate,
    required this.gutter,
  });

  final String word;
  final bool celebrate;
  final double gutter;

  @override
  State<_Head> createState() => _HeadState();
}

class _HeadState extends State<_Head> with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(covariant _Head oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The one small moment, at yes. With reduced motion nothing moves.
    if (widget.celebrate &&
        !oldWidget.celebrate &&
        !MediaQuery.disableAnimationsOf(context)) {
      _hop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  /// Up fast, down with one small bounce, then still.
  static double _raise(double t) {
    if (t <= 0 || t >= 1) return 0;
    if (t < 0.6) return 13 * math.sin(math.pi * t / 0.6);
    return 3 * math.sin(math.pi * (t - 0.6) / 0.4);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _hop,
        builder: (context, _) => KubusSquareTitle(
          title: widget.word,
          gutter: widget.gutter,
          stopRaise: _raise(_hop.value),
          overLowEnd: KeyedSubtree(
            key: const Key('scan-answer-back'),
            // The head every page has (KubusPage): the plain arrow on a
            // phone, the square on a desktop.
            // The square draws nothing where the rail has Back.
            child: KubusGrid.of(context).isDesktop ||
                    KubusIslandScope.railHasBackOf(context)
                ? KubusBackSquare(onPressed: _back)
                : IconButton(
                    key: const Key('page_back'),
                    tooltip: AppLocalizations.of(context)!.commonBack,
                    onPressed: _back,
                    icon: KubusIcon(
                      KubusGlyph.back,
                      color: KubusFamilyColors.of(context).ink,
                    ),
                  ),
          ),
        ),
      );

  void _back() {
    final shell = DesktopShellScope.of(context);
    if (shell != null && shell.canPop) return shell.popScreen();
    Navigator.of(context).maybePop();
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        children: <Widget>[
          Text(label,
              style: type.body
                  .copyWith(color: KubusFamilyColors.of(context).secondary)),
          Text(value, style: type.body),
        ],
      ),
    );
  }
}

/// A sentence with one thing to do about it.
class _Note extends StatelessWidget {
  const _Note({
    required this.text,
    required this.action,
    required this.onPressed,
  });

  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(text, style: KubusFamilyType.of(context).body),
          const SizedBox(height: 13),
          _TextAction(text: action, onPressed: onPressed),
        ],
      );
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.text, required this.onPressed, super.key});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return KubusPressable(
      label: text,
      onPressed: onPressed,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            text,
            style: onPressed == null
                ? type.link
                    .copyWith(color: KubusFamilyColors.of(context).secondary)
                : type.link.copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: type.link.color,
                  ),
          ),
        ),
      ),
    );
  }
}

/// The page's one ink action. Off, it is an outline, and the line under it
/// says what is missing.
class _InkButton extends StatelessWidget {
  const _InkButton({required this.text, required this.onPressed, super.key});

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final on = onPressed != null;
    return KubusPressable(
      label: text,
      onPressed: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 144),
        padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 8),
        decoration: BoxDecoration(
          color: on ? colors.ink : null,
          border:
              Border.all(color: on ? colors.ink : colors.secondary, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: KubusFamilyType.of(context)
                    .control
                    .copyWith(color: on ? colors.ground : colors.secondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 48 px row with a square that is ticked or not.
class _Tick extends StatelessWidget {
  const _Tick({
    required this.text,
    required this.value,
    required this.onChanged,
  });

  final String text;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final toggle = onChanged == null ? null : () => onChanged!(!value);
    return Semantics(
      key: const Key('scan-answer-tick'),
      container: true,
      checked: value,
      label: text,
      onTap: toggle,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: <Widget>[
                KubusCheckSquare(value: value, enabled: toggle != null),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(text, style: KubusFamilyType.of(context).body),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
