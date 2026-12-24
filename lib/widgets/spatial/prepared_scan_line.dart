import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/prepared_scan/prepared_scan_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../providers/profile_provider.dart';
import '../../screens/desktop/desktop_shell.dart';
import '../../screens/spatial/prepared_scan_screen.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_pressable.dart';

/// On the artist's own artwork page: one line while a prepared 3D view waits
/// for their answer. It asks the server once, for the owner only, and keeps the
/// answer in memory only.
class PreparedScanLine extends StatefulWidget {
  const PreparedScanLine({
    required this.artworkId,
    required this.ownerWallet,
    this.viewerIsOwner,
    this.api = const BackendPreparedScanApi(),
    super.key,
  });

  final String artworkId;
  final String? ownerWallet;
  final bool? viewerIsOwner;
  final PreparedScanApi api;

  @override
  State<PreparedScanLine> createState() => _PreparedScanLineState();
}

class _PreparedScanLineState extends State<PreparedScanLine> {
  /// The account and work the last read was for.
  String? _asked;
  bool _waiting = false;

  /// Only the newest read is heard; a slow earlier one says nothing any more.
  int _reads = 0;

  @override
  void initState() {
    super.initState();
    PreparedScanController.answers.addListener(_answered);
  }

  @override
  void dispose() {
    PreparedScanController.answers.removeListener(_answered);
    super.dispose();
  }

  /// An answer was given, on this page or one the desktop shell shows.
  void _answered() {
    final key = _asked;
    setState(() => _waiting = false);
    _ask(key);
  }

  String? _keyFor(ProfileProvider? profile) {
    final account = profile?.accountKey;
    if (account == null ||
        (widget.viewerIsOwner != true &&
            !profile!.isCurrentAccount(widget.ownerWallet))) {
      return null;
    }
    return '$account|${widget.artworkId}';
  }

  Future<void> _ask(String? key) async {
    _asked = key;
    _waiting = false;
    final read = ++_reads;
    if (key == null) return;
    try {
      final scan = await widget.api.read(widget.artworkId);
      if (mounted && read == _reads && scan.offered) {
        setState(() => _waiting = true);
      }
    } catch (_) {
      // Nothing prepared, switched off or unreachable: no line.
    }
  }

  Future<void> _open() async {
    final page =
        PreparedScanScreen(artworkId: widget.artworkId, api: widget.api);
    final shell = DesktopShellScope.of(context);
    if (shell != null) return shell.pushScreen(page);
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      settings:
          RouteSettings(name: PreparedScanScreen.pathFor(widget.artworkId)),
      builder: (_) => page,
    ));
    if (!mounted) return;
    // It may have been answered in there.
    final key = _asked;
    setState(() => _waiting = false);
    await _ask(key);
  }

  @override
  Widget build(BuildContext context) {
    final key = _keyFor(context.watch<ProfileProvider?>());
    if (key != _asked) _ask(key);
    if (!_waiting || key == null) return const SizedBox.shrink();
    final text = AppLocalizations.of(context)!.scanAnswerLine;
    final type = KubusFamilyType.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: KubusPressable(
        key: const Key('scan-answer-line'),
        label: text,
        onPressed: _open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: <Widget>[
              Flexible(child: Text(text, style: type.control)),
              const SizedBox(width: 8),
              KubusIcon(
                KubusGlyph.back,
                size: 20,
                color: KubusFamilyColors.of(context).ink,
                quarterTurns: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
