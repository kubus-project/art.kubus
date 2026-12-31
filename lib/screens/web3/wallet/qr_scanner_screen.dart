import 'dart:async';

import 'package:art_kubus/core/app_navigator.dart';
import 'package:art_kubus/models/qr_scan_result.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../widgets/inline_loading.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_problem_line.dart';
import '../../../widgets/glass_components.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import 'package:art_kubus/services/share/share_deep_link_parser.dart';
import 'package:art_kubus/utils/share_deep_link_navigation.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/widgets/kubus_snackbar.dart';

class QRScannerScreen extends StatefulWidget {
  const QRScannerScreen({super.key});

  @override
  State<QRScannerScreen> createState() => _QRScannerScreenState();
}

enum _ScannerState { initializing, scanning, success, error, permissionDenied }

class _QRScannerScreenState extends State<QRScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    facing: CameraFacing.back,
    detectionSpeed: DetectionSpeed.normal,
    formats: const [BarcodeFormat.qrCode],
  );

  PermissionStatus? _permissionStatus;
  _ScannerState _scannerState = _ScannerState.initializing;
  QRScanResult? _scanResult;
  bool _hasCompletedScan = false;
  bool _isProcessingClaimReadyTarget = false;
  String? _lastClaimReadyCode;
  DateTime? _lastClaimReadyCodeAt;
  String? _errorMessage;
  Timer? _statusResetTimer;
  bool _isTorchOn = false;
  CameraFacing _cameraFacing = CameraFacing.back;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initializePermission();
    }
  }

  @override
  void dispose() {
    _statusResetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _initializePermission() async {
    setState(() => _scannerState = _ScannerState.initializing);
    PermissionStatus status;
    try {
      status = await Permission.camera.status;
      if (status.isDenied || status.isRestricted || status.isLimited) {
        status = await Permission.camera.request();
      }
    } catch (_) {
      status = PermissionStatus.denied;
    }

    if (!mounted) return;

    _permissionStatus = status;
    if (status.isGranted || status.isLimited) {
      setState(() => _scannerState = _ScannerState.scanning);
    } else {
      setState(() => _scannerState = _ScannerState.permissionDenied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return KubusPage(
      title: l10n.qrScannerTitle.trim().split(RegExp(r'\s+')).first,
      place: KubusPlace.wallet,
      island: false,
      onBack: () => Navigator.of(context).pop(),
      slivers: <Widget>[
        SliverConstrainedCrossAxis(
          maxExtent: 640,
          sliver: SliverMainAxisGroup(
            slivers: <Widget>[
              if (!kIsWeb)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: KubusSpace.s21),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Wrap(
                        runSpacing: KubusSpace.s8,
                        children: <Widget>[
                          KubusFlatLink(
                            label: _isTorchOn
                                ? l10n.qrScannerTorchOffTooltip
                                : l10n.qrScannerTorchOnTooltip,
                            icon: _isTorchOn ? Icons.flash_on : Icons.flash_off,
                            onPressed: _toggleTorch,
                          ),
                          KubusFlatLink(
                            label: l10n.qrScannerSwitchCameraTooltip,
                            icon: _cameraFacing == CameraFacing.back
                                ? Icons.flip_camera_android
                                : Icons.flip_camera_ios,
                            onPressed: _switchCamera,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: kIsWeb
                    ? _buildWebNotSupported(l10n)
                    : _buildMobileScanner(l10n),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWebNotSupported(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.qrScannerWebUnavailableTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.qrScannerWebUnavailableDescription,
          style: KubusFamilyType.of(context).body,
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          label: l10n.qrScannerGoBackButton,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }

  Widget _buildMobileScanner(AppLocalizations l10n) {
    if (_scannerState == _ScannerState.initializing) {
      return _buildLoadingState(l10n);
    }

    if (_scannerState == _ScannerState.permissionDenied) {
      return _buildPermissionNotice(l10n);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AspectRatio(
          aspectRatio: 4 / 3,
          child: CustomPaint(
            foregroundPainter:
                _ScanCornerMarks(KubusFamilyColors.of(context).ink),
            child: MobileScanner(
              controller: _controller,
              fit: BoxFit.cover,
              onDetect: _onDetect,
              errorBuilder: (context, error) => _buildCameraError(error, l10n),
            ),
          ),
        ),
        const SizedBox(height: KubusSpace.s21),
        _buildStatusPanel(l10n),
      ],
    );
  }

  Widget _buildLoadingState(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const InlineLoading(tileSize: 4),
        const SizedBox(height: KubusSpace.s13),
        Text(
          l10n.qrScannerPreparingCameraLabel,
          style: KubusFamilyType.of(context).body,
        ),
      ],
    );
  }

  Widget _buildPermissionNotice(AppLocalizations l10n) {
    final permanentlyDenied = _permissionStatus?.isPermanentlyDenied ?? false;
    final actionLabel = permanentlyDenied
        ? l10n.qrScannerOpenSettingsButton
        : l10n.qrScannerGrantCameraAccessButton;
    final VoidCallback action = permanentlyDenied
        ? () {
            openAppSettings();
          }
        : () {
            _initializePermission();
          };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          l10n.qrScannerPermissionNeededTitle,
          style: KubusFamilyType.of(context).section,
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.qrScannerPermissionNeededDescription,
          style: KubusFamilyType.of(context).body,
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          form: true,
          label: actionLabel,
          onPressed: action,
        ),
      ],
    );
  }

  Widget _buildCameraError(
      MobileScannerException error, AppLocalizations l10n) {
    if (kDebugMode) {
      debugPrint('QRScannerScreen: camera error: ${error.errorCode.name}');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        KubusProblemLine(l10n.qrScannerCameraErrorTitle),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.qrScannerCameraErrorDescription,
          style: KubusFamilyType.of(context).body,
        ),
      ],
    );
  }

  Widget _buildStatusPanel(AppLocalizations l10n) {
    final isSuccess = _scannerState == _ScannerState.success;
    final isError = _scannerState == _ScannerState.error;

    String title;
    String description;

    if (isSuccess && _scanResult != null) {
      title = l10n.qrScannerStatusAddressCapturedTitle;
      description = _formatAddress(_scanResult!.address);
    } else if (isError) {
      title = l10n.qrScannerStatusUnsupportedQrTitle;
      description =
          _errorMessage ?? l10n.qrScannerStatusUnsupportedQrDescription;
    } else {
      title = l10n.qrScannerStatusReadyTitle;
      description = l10n.qrScannerStatusReadyDescription;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (isError)
          KubusProblemLine(title)
        else
          Text(title, style: KubusFamilyType.of(context).section),
        const SizedBox(height: KubusSpace.s8),
        Text(description, style: KubusFamilyType.of(context).body),
        if (isSuccess && _scanResult != null && _scanResult!.hasAmount) ...[
          const SizedBox(height: KubusSpace.s8),
          _statusMetric(
            l10n.qrScannerMetaAmountLabel,
            _formatAmount(_scanResult!.amount!),
          ),
        ],
        if (isSuccess && _scanResult?.tokenMint != null) ...[
          const SizedBox(height: KubusSpace.s8),
          _statusMetric(
            l10n.qrScannerMetaMintLabel,
            _formatAddress(_scanResult!.tokenMint!),
          ),
        ],
      ],
    );
  }

  Widget _statusMetric(String label, String value) {
    final family = KubusFamilyType.of(context);
    return Row(
      children: <Widget>[
        Expanded(child: Text(label, style: family.small)),
        const SizedBox(width: KubusSpace.s13),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: family.smallStrong,
          ),
        ),
      ],
    );
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasCompletedScan || _scannerState == _ScannerState.success) return;

    Barcode? validBarcode;
    for (final barcode in capture.barcodes) {
      final rawValue = barcode.rawValue;
      if (rawValue != null && rawValue.trim().isNotEmpty) {
        validBarcode = barcode;
        break;
      }
    }

    if (validBarcode == null) {
      return;
    }

    final raw = validBarcode.rawValue!.trim();

    final deepLinkTarget = _tryParseClaimReadyExhibitionTarget(raw);
    if (deepLinkTarget != null) {
      final lastCode = _lastClaimReadyCode;
      final lastAt = _lastClaimReadyCodeAt;
      if (lastCode == raw &&
          lastAt != null &&
          DateTime.now().difference(lastAt) < const Duration(seconds: 2)) {
        return;
      }
      _lastClaimReadyCode = raw;
      _lastClaimReadyCodeAt = DateTime.now();
      unawaited(_handleClaimReadyExhibitionTarget(deepLinkTarget));
      return;
    }

    final parsed = QRScanResult.tryParse(raw);

    if (parsed == null) {
      final l10n = AppLocalizations.of(context)!;
      _showScanError(l10n.qrScannerInvalidQrToast);
      return;
    }

    setState(() {
      _scanResult = parsed;
      _scannerState = _ScannerState.success;
      _hasCompletedScan = true;
    });

    _controller.stop();

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) {
        Navigator.pop(context, parsed);
      }
    });
  }

  void _showScanError(String message) {
    _statusResetTimer?.cancel();
    setState(() {
      _errorMessage = message;
      _scannerState = _ScannerState.error;
    });

    _statusResetTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _scannerState = _ScannerState.scanning;
        _errorMessage = null;
      });
    });
  }

  String _formatAddress(String value) {
    if (value.length <= 12) return value;
    return '${value.substring(0, 6)}...${value.substring(value.length - 4)}';
  }

  String _formatAmount(double amount) {
    final formatted =
        amount >= 1 ? amount.toStringAsFixed(4) : amount.toStringAsFixed(8);
    final trimmed = formatted
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
    return trimmed.isEmpty ? '0' : trimmed;
  }

  ShareDeepLinkTarget? _tryParseClaimReadyExhibitionTarget(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;

    final target = const ShareDeepLinkParser().parse(uri);
    if (target == null || !target.isClaimReadyExhibition) {
      return null;
    }
    return target;
  }

  Future<void> _handleClaimReadyExhibitionTarget(
    ShareDeepLinkTarget target,
  ) async {
    if (_isProcessingClaimReadyTarget || _hasCompletedScan) return;

    setState(() {
      _isProcessingClaimReadyTarget = true;
    });

    try {
      if (!mounted) return;
      final confirm = await showKubusDialog<bool>(
        context: context,
        builder: (dialogContext) {
          final confirmL10n = AppLocalizations.of(dialogContext)!;
          return KubusAlertDialog(
            size: KubusDialogSize.compact,
            title: Text(confirmL10n.exhibitionDetailPoapEligibilityVerified),
            content: Text(
              confirmL10n.exhibitionDetailPoapEligibilityClaimReadyHint,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(confirmL10n.commonCancel),
              ),
              KubusButton(
                form: true,
                label: confirmL10n.commonContinue,
                onPressed: () => Navigator.pop(dialogContext, true),
              ),
            ],
          );
        },
      );

      if (!mounted) return;
      if (confirm != true) {
        return;
      }

      _hasCompletedScan = true;
      _controller.stop();

      if (Navigator.of(context).canPop()) {
        Navigator.pop(context);
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        final shellContext = appNavigatorKey.currentContext;
        if (shellContext == null) return;
        // ignore: discarded_futures
        ShareDeepLinkNavigation.open(shellContext, target);
      });

      if (kDebugMode) {
        debugPrint(
          'QRScannerScreen: claim-ready exhibition handoff confirmed: ${target.id}',
        );
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint(
            'QRScannerScreen: claim-ready exhibition handoff failed: $error');
      }
    } finally {
      if (mounted && !_hasCompletedScan) {
        setState(() {
          _isProcessingClaimReadyTarget = false;
        });
      }
    }
  }

  Future<void> _toggleTorch() async {
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    try {
      await _controller.toggleTorch();
      if (!mounted) return;
      setState(() {
        _isTorchOn = !_isTorchOn;
      });
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.qrScannerTorchNotSupportedToast),
          backgroundColor: scheme.error,
        ),
      );
    }
  }

  Future<void> _switchCamera() async {
    final messenger = ScaffoldMessenger.of(context);
    final scheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    try {
      await _controller.switchCamera();
      if (!mounted) return;
      setState(() {
        _cameraFacing = _cameraFacing == CameraFacing.back
            ? CameraFacing.front
            : CameraFacing.back;
      });
    } catch (_) {
      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(
          content: Text(l10n.qrScannerSwitchCameraFailedToast),
          backgroundColor: scheme.error,
        ),
      );
    }
  }
}

class _ScanCornerMarks extends CustomPainter {
  const _ScanCornerMarks(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.square;
    final inset = 13.0;
    final length = size.shortestSide * 0.14;
    final left = inset;
    final top = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    canvas
      ..drawLine(Offset(left, top), Offset(left + length, top), paint)
      ..drawLine(Offset(left, top), Offset(left, top + length), paint)
      ..drawLine(Offset(right, top), Offset(right - length, top), paint)
      ..drawLine(Offset(right, top), Offset(right, top + length), paint)
      ..drawLine(Offset(left, bottom), Offset(left + length, bottom), paint)
      ..drawLine(Offset(left, bottom), Offset(left, bottom - length), paint)
      ..drawLine(Offset(right, bottom), Offset(right - length, bottom), paint)
      ..drawLine(Offset(right, bottom), Offset(right, bottom - length), paint);
  }

  @override
  bool shouldRepaint(_ScanCornerMarks oldDelegate) =>
      oldDelegate.color != color;
}
