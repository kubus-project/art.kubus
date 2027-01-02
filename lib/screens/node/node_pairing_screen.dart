import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../config/config.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../models/kubus_node_models.dart';
import '../../providers/kubus_node_provider.dart';
import '../../services/account_identity.dart';
import '../../utils/keep_awake.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/node_state_presentation.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_offset_block.dart';
import '../../widgets/inline_loading.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../../widgets/node/node_ui.dart';

/// Connecting the app to a kubus Node.
///
/// The flow is scan → confirm → connected. Confirmation exists because pairing
/// grants a device ongoing access to the operator's hardware: the person should
/// see which node they are about to trust, by name and fingerprint, before the
/// credential is exchanged rather than after.
///
/// Typing an endpoint by hand is not part of the normal path. It is available
/// under "Enter code manually" for the case where a camera is unavailable —
/// a desktop browser, a denied permission — and nowhere else.
class NodePairingScreen extends StatefulWidget implements KubusIslandAware {
  const NodePairingScreen({super.key});

  @override
  State<NodePairingScreen> createState() => _NodePairingScreenState();
}

enum _PairingStage { scanning, manual, confirming, connecting, connected }

class _NodePairingScreenState extends State<NodePairingScreen> {
  MobileScannerController? _controller;
  final TextEditingController _manualController = TextEditingController();

  _PairingStage _stage = _PairingStage.scanning;
  KubusNodePairingPayload? _payload;
  String? _message;
  bool _handledCode = false;

  /// Raised when the account changes: a scanned code belongs to who scanned it.
  int _epoch = 0;

  AppLocalizations get _l10n => AppLocalizations.of(context)!;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_forget);
    AccountIdentity.addSessionStartListener(_forget);
    // Defensive: this screen never wants an inherited focus (no field here
    // uses autofocus). Clearing explicitly on entry means a stray focus
    // carried over from wherever the visitor came from can never leave the
    // manual-entry field pre-focused with the keyboard — and the clipboard
    // paste suggestion Android shows on it — up before the user has tapped
    // anything themselves.
    FocusManager.instance.primaryFocus?.unfocus();
    // The camera preview is meaningless if the screen dims/locks mid-scan,
    // and the flow is short, so keep the display on for as long as this
    // screen is mounted rather than only during the scanning stage.
    KeepAwake.start();
    // A desktop browser has no useful camera path; start where the user can
    // actually make progress instead of showing a viewfinder that never opens.
    if (kIsWeb) {
      _stage = _PairingStage.manual;
    } else {
      unawaited(_startCamera());
    }
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_forget);
    AccountIdentity.removeSessionStartListener(_forget);
    KeepAwake.stop();
    unawaited(_disposeScanner());
    _manualController.dispose();
    super.dispose();
  }

  void _forget() {
    if (!mounted) return;
    _epoch++;
    final held = _handledCode || _stage != _PairingStage.scanning;
    setState(() {
      _payload = null;
      _handledCode = false;
      _message = null;
      _manualController.clear();
      if (held) _stage = _PairingStage.manual;
    });
  }

  Future<void> _disposeScanner() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    try {
      await controller.dispose();
    } catch (_) {
      // A controller which has already lost its camera is still disposed from
      // Flutter's point of view; there is no useful recovery action here.
    }
  }

  Future<void> _enterManual() async {
    final controller = _controller;
    if (controller != null) {
      try {
        await controller.stop();
      } catch (_) {
        // Manual entry remains available if the camera cannot stop.
      }
    }
    if (!mounted) return;
    setState(() => _stage = _PairingStage.manual);
  }

  Future<void> _startCamera() async {
    try {
      final status = await Permission.camera.request();
      if (!mounted) return;
      if (!status.isGranted && !status.isLimited) {
        setState(() {
          _stage = _PairingStage.manual;
          _message = _l10n.kubusNodeScanPermission;
        });
        return;
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _stage = _PairingStage.manual);
      return;
    }
    if (!mounted) return;
    final existing = _controller;
    if (existing != null) {
      try {
        await existing.start();
        if (!mounted) return;
        setState(() => _stage = _PairingStage.scanning);
        return;
      } catch (_) {
        await _disposeScanner();
      }
    }
    setState(() {
      _controller = MobileScannerController(
        facing: CameraFacing.back,
        detectionSpeed: DetectionSpeed.normal,
        formats: const [BarcodeFormat.qrCode],
      );
      _stage = _PairingStage.scanning;
    });
  }

  /// The camera did not start: the code can still be typed in.
  Widget _cameraFailed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _stage != _PairingStage.scanning) return;
      setState(() {
        _stage = _PairingStage.manual;
        _message = _l10n.arErrorCameraUnavailable;
      });
    });
    return const ColoredBox(color: Colors.black);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handledCode) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null || value.isEmpty) continue;
      _handledCode = true;
      unawaited(_accept(value));
      return;
    }
  }

  Future<void> _accept(String raw) async {
    final epoch = _epoch;
    final controller = _controller;
    if (controller != null) {
      try {
        await controller.stop();
      } catch (_) {
        // The scanned payload is still handled if the camera cannot stop.
      }
    }
    if (!mounted || epoch != _epoch) return;
    try {
      final payload = KubusNodePairingPayload.parse(raw);
      setState(() {
        _payload = payload;
        _message = null;
        _stage = _PairingStage.confirming;
      });
    } on FormatException {
      setState(() {
        _message = _l10n.kubusNodeScanInvalid;
        _handledCode = false;
      });
      if (controller != null) {
        try {
          await controller.start();
        } catch (_) {
          if (mounted) setState(() => _stage = _PairingStage.manual);
        }
      }
    }
  }

  Future<void> _connect() async {
    final payload = _payload;
    if (payload == null) return;
    final epoch = _epoch;
    setState(() {
      _stage = _PairingStage.connecting;
      _message = null;
    });
    try {
      await context.read<KubusNodeProvider>().pair(payload);
      if (!mounted || epoch != _epoch) return;
      setState(() => _stage = _PairingStage.connected);
    } catch (error) {
      // Only the kind of fault is logged: the message can carry the endpoint
      // or the pairing secret.
      AppConfig.debugPrint('NodePairingScreen: pairing failed '
          '(${error.runtimeType})');
      if (!mounted || epoch != _epoch) return;
      setState(() {
        _stage = _PairingStage.confirming;
        _message = _l10n.kubusNodePairRefused;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // The scanner is a full-screen camera surface with floating glass chrome
    // (Part 7 / Finding E) — it must never sit inside an opaque Scaffold
    // AppBar. Every other stage is a normal reading/form surface, so it keeps
    // the conventional app bar shell.
    if (_stage == _PairingStage.scanning) {
      return _buildScannerScreen();
    }
    return KubusPage(
      title: _l10n.kubusNodePairCube,
      place: KubusPlace.node,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
              width: 480,
              child: Builder(
                builder: (context) => switch (_stage) {
                  _PairingStage.manual => _buildManual(context),
                  _PairingStage.confirming ||
                  _PairingStage.connecting =>
                    _buildConfirm(context),
                  _PairingStage.connected => _buildConnected(context),
                  _PairingStage.scanning => const SizedBox.shrink(),
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Camera fills the literal screen root — status bar and all — with a
  /// flat square back control top-left and one instruction + escape hatch
  /// docked at the bottom. `SafeArea` wraps only that floating chrome, never
  /// the camera itself.
  ///
  /// The `Scaffold` carries no `AppBar`, so the camera stays edge-to-edge
  /// (Part 7 / Finding E) — but it is not optional. `Scaffold` supplies the
  /// `Material` ancestor every `Text` here needs: without one, `Text` falls
  /// back to `DefaultTextStyle.fallback()`, which in debug renders as giant
  /// monospace with a yellow double underline. Returning a bare `Stack` from
  /// this method did exactly that on device.
  Widget _buildScannerScreen() {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      // The camera is the ground; nothing here takes keyboard input, so the
      // viewfinder must never be resized out from under itself.
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (controller == null)
            const ColoredBox(
              color: Colors.black,
              child: Center(child: InlineLoading(width: 96, height: 4)),
            )
          else ...[
            MobileScanner(
              controller: controller,
              errorBuilder: (_, __) => _cameraFailed(),
              onDetect: _onDetect,
            ),
            const _ScannerReticle(),
          ],
          NodeScannerChrome(
            message: _message,
            onBack: () => Navigator.of(context).maybePop(),
            onManual: () => unawaited(_enterManual()),
          ),
        ],
      ),
    );
  }

  Widget _buildManual(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final edge = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: colors.ink, width: 2),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_l10n.kubusNodeScanTitle, style: type.subheading),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(_l10n.kubusNodePairBody, style: type.body),
        const SizedBox(height: KubusSpace.s21),
        TextField(
          controller: _manualController,
          minLines: 2,
          maxLines: 4,
          autocorrect: false,
          enableSuggestions: false,
          style: type.machine,
          decoration: InputDecoration(
            labelText: _l10n.kubusNodePairingPayload,
            errorText: _message,
            errorMaxLines: 3,
            filled: false,
            border: edge,
            enabledBorder: edge,
          ),
          onSubmitted: (value) => unawaited(_accept(value)),
        ),
        const SizedBox(height: KubusSpace.s21),
        NodeButton(
          label: _l10n.kubusNodePairAction,
          wide: true,
          onPressed: () => unawaited(_accept(_manualController.text)),
        ),
        if (!kIsWeb)
          NodeButton(
            label: _l10n.kubusNodeScanTitle,
            solid: false,
            onPressed: () {
              setState(() => _message = null);
              unawaited(_startCamera());
            },
          ),
      ],
    );
  }

  /// What the operator is agreeing to, before the credential is exchanged.
  Widget _buildConfirm(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final payload = _payload!;
    final busy = _stage == _PairingStage.connecting;
    final label = (payload.label ?? '').trim();
    final fingerprint = (payload.fingerprint ?? '').trim();

    return Padding(
      padding: const EdgeInsets.only(
        right: KubusOffsetBlock.desktopDepth,
        bottom: KubusOffsetBlock.desktopDepth,
      ),
      child: KubusOffsetBlock(
        child: Padding(
          padding: const EdgeInsets.all(KubusSpace.s21),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_l10n.kubusNodeConfirmTitle, style: type.subheading),
              const SizedBox(height: KubusSpace.s13),
              KubusFamilyBrandText(
                label.isEmpty ? _l10n.kubusNodeEntryTitle : label,
                style: type.rowTitle,
              ),
              const SizedBox(height: KubusSpace.s8),
              Text(_l10n.kubusNodeConfirmBody, style: type.body),
              const SizedBox(height: KubusSpace.s13),
              NodeDetailRow(
                label: _l10n.kubusNodeEntryTitle,
                value: payload.endpoint.host,
              ),
              if (fingerprint.isNotEmpty)
                NodeDetailRow(
                  label: _l10n.kubusNodeFingerprintLabel,
                  value: NodeStatePresentation.shortId(fingerprint,
                      head: 6, tail: 6),
                ),
              if (_message != null) ...[
                const SizedBox(height: KubusSpace.s13),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _message!,
                    style: type.body
                        .copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
              const SizedBox(height: KubusSpace.s21),
              NodeButton(
                label: _l10n.kubusNodeConfirmAction,
                busy: busy,
                onPressed: busy ? null : _connect,
              ),
              NodeButton(
                label: MaterialLocalizations.of(context).cancelButtonLabel,
                solid: false,
                onPressed: busy ? null : () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnected(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final label = (_payload?.label ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NodeStatusLabel(
          label: _l10n.kubusNodeConnectedTitle,
          severity: NodeSeverity.good,
        ),
        const SizedBox(height: KubusSpace.s8),
        KubusFamilyBrandText(
          _l10n.kubusNodeConnectedBody(
            label.isEmpty ? _l10n.kubusNodeEntryTitle : label,
          ),
          style: type.body,
        ),
        const SizedBox(height: KubusSpace.s21),
        NodeButton(
          label: MaterialLocalizations.of(context).okButtonLabel,
          wide: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

/// A single framing guide. One square, no chrome: the camera is the interface.
class _ScannerReticle extends StatelessWidget {
  const _ScannerReticle();

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 240,
          height: 240,
          decoration: BoxDecoration(
            border: KubusBorders.outline(Colors.white),
          ),
        ),
      );
}
