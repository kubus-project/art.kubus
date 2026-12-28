import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../providers/kubus_node_provider.dart';
import '../../services/account_identity.dart';
import '../../services/backend_api_service.dart';
import '../../services/contextual_auth_gate.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_family_brand.dart';
import '../common/kubus_offset_block.dart';
import '../inline_loading.dart';
import 'node_ui.dart';

/// Authorizes a freshly installed kubus Node against the signed-in account.
///
/// The Node's own setup page shows a short code; entering it here is what turns
/// "some machine claims to be a Node" into "this account authorized this
/// Node". Nothing is granted until the explicit confirmation, so the person
/// always sees the Node's fingerprint and what the credential covers before
/// deciding. The code stays in this field: it is never logged or put in a
/// route or an error text.
class NodeInstallationPairing extends StatefulWidget {
  const NodeInstallationPairing({
    super.key,
    this.showIntro = true,
    this.focusNode,
    this.autofocus = false,
  });

  final bool autofocus;

  /// False where the page says it under its title.
  final bool showIntro;

  /// The setup code's focus, for a control elsewhere that leads here.
  final FocusNode? focusNode;

  @override
  State<NodeInstallationPairing> createState() =>
      _NodeInstallationPairingState();
}

class _NodeInstallationPairingState extends State<NodeInstallationPairing> {
  final TextEditingController _code = TextEditingController();
  Map<String, dynamic>? _installation;
  bool _busy = false;
  String? _message;

  /// What can be done about [_message]: ask again after a read that failed,
  /// or look after an authorization nothing answered.
  _Again? _again;

  /// Raised when the account changes: a code and the Node it found belong to
  /// the account that asked.
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    AccountIdentity.addListener(_forget);
    AccountIdentity.addSessionStartListener(_forget);
  }

  @override
  void dispose() {
    AccountIdentity.removeListener(_forget);
    AccountIdentity.removeSessionStartListener(_forget);
    _code.dispose();
    super.dispose();
  }

  void _forget() {
    if (!mounted) return;
    _epoch++;
    setState(() {
      _installation = null;
      _code.clear();
      _busy = false;
      _message = null;
      _again = null;
    });
  }

  Future<void> _run(Future<void> Function(int epoch) action) async {
    if (_busy) return;
    final epoch = _epoch;
    setState(() {
      _busy = true;
      _message = null;
      _again = null;
    });
    try {
      await action(epoch);
    } finally {
      if (mounted && epoch == _epoch) setState(() => _busy = false);
    }
  }

  bool _stale(int epoch) => !mounted || epoch != _epoch;

  /// Signing in, asked for the way every other action asks.
  void _askToSignIn(AppLocalizations l10n) {
    unawaited(const ContextualAuthGate().ensureAuthenticated(
      context,
      actionLabel: l10n.kubusAddNodeTitle.toLowerCase(),
      returnRoute: '/main',
    ));
  }

  Future<void> _lookup(AppLocalizations l10n) => _run((epoch) async {
        final provider = context.read<KubusNodeProvider>();
        try {
          final found = await provider.lookupInstallation(_code.text);
          if (_stale(epoch)) return;
          setState(() => _installation = found);
        } catch (error) {
          if (_stale(epoch)) return;
          final status =
              error is BackendApiRequestException ? error.statusCode : null;
          setState(() {
            _installation = null;
            _message = switch (status) {
              404 => l10n.kubusAddNodeNotFound,
              429 => l10n.stateRateLimitDescription,
              _ => l10n.kubusNodeDidNotLoad,
            };
            _again = switch (status) {
              404 || 429 => null,
              401 => null,
              _ => _Again.retry,
            };
          });
          if (status == 401) _askToSignIn(l10n);
        }
      });

  Future<void> _decide(AppLocalizations l10n, {required bool authorize}) =>
      _run((epoch) async {
        final provider = context.read<KubusNodeProvider>();
        final id = (_installation?['installationId'] ?? '').toString();
        if (id.isEmpty) return;
        try {
          if (authorize) {
            await provider.authorizeInstallation(id);
          } else {
            await provider.declineInstallation(id);
          }
          if (_stale(epoch)) return;
          setState(() {
            _installation = null;
            _code.clear();
            _message = authorize
                ? l10n.kubusAddNodeAuthorized
                : l10n.kubusAddNodeDeclined;
          });
          // A newly authorized Node registers itself moments later; loading
          // here keeps the list of Nodes right.
          if (authorize) provider.loadOwnedNodes();
        } catch (error) {
          if (_stale(epoch)) return;
          final status =
              error is BackendApiRequestException ? error.statusCode : null;
          if (status == 401) {
            setState(() => _message = l10n.kubusNodeDidNotLoad);
            _askToSignIn(l10n);
          } else if (status == 429) {
            setState(() => _message = l10n.stateRateLimitDescription);
          } else if (status != null &&
              status >= 400 &&
              status < 500 &&
              status != 408) {
            // A refusal that was read.
            setState(() => _message = l10n.kubusAddNodeFailed);
          } else {
            // No answer: it may have worked.
            setState(() {
              _installation = null;
              _message = l10n.kubusAddNodeUnknown;
              _again = _Again.look;
            });
          }
        }
      });

  void _lookAgain(AppLocalizations l10n) {
    unawaited(context.read<KubusNodeProvider>().loadOwnedNodes());
    unawaited(_lookup(l10n));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final installation = _installation;
    final fingerprint = (installation?['fingerprint'] ?? '').toString();
    final label = (installation?['label'] ?? '').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showIntro) ...[
          KubusFamilyBrandText(l10n.kubusAddNodeIntro, style: type.body),
          const SizedBox(height: KubusSpace.s21),
        ],
        NodeCodeCells(
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          controller: _code,
          label: l10n.kubusAddNodeCodeLabel,
          enabled: !_busy && installation == null,
          onChanged: () => setState(() {}),
          onSubmitted: () {
            if (installation == null && _code.text.trim().length == 8) {
              unawaited(_lookup(l10n));
            }
          },
        ),
        const SizedBox(height: KubusSpace.s21),
        if (installation == null)
          NodeButton(
            label: l10n.kubusAddNodeLookup,
            wide: true,
            onPressed: _busy || _code.text.trim().length != 8
                ? null
                : () => _lookup(l10n),
          )
        else
          Padding(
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
                    Text(l10n.kubusAddNodeReview, style: type.subheading),
                    const SizedBox(height: KubusSpace.s13),
                    KubusFamilyBrandText(
                      label.isEmpty ? l10n.kubusNodeEntryTitle : label,
                      style: type.rowTitle,
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    KubusFamilyBrandText(l10n.kubusAddNodeGrants,
                        style: type.body),
                    const SizedBox(height: KubusSpace.s13),
                    Text(
                      '${l10n.kubusAddNodeFingerprint}: '
                      '${fingerprint.length > 16 ? fingerprint.substring(0, 16) : fingerprint}',
                      style: type.machine,
                    ),
                    const SizedBox(height: KubusSpace.s21),
                    NodeButton(
                      label: l10n.kubusAddNodeAuthorize,
                      onPressed:
                          _busy ? null : () => _decide(l10n, authorize: true),
                    ),
                    NodeButton(
                      label: l10n.kubusAddNodeDecline,
                      solid: false,
                      onPressed:
                          _busy ? null : () => _decide(l10n, authorize: false),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_busy) ...[
          const SizedBox(height: KubusSpace.s13),
          const Center(child: InlineLoading(width: 40, height: 40)),
        ],
        if (_message != null) ...[
          const SizedBox(height: KubusSpace.s13),
          Semantics(
            liveRegion: true,
            child: KubusFamilyBrandText(_message!, style: type.body),
          ),
          if (_again case final again?)
            NodeButton(
              label: again == _Again.retry
                  ? l10n.commonRetry
                  : l10n.kubusAddNodeLookAgain,
              solid: false,
              onPressed: _busy
                  ? null
                  : () => again == _Again.retry
                      ? unawaited(_lookup(l10n))
                      : _lookAgain(l10n),
            ),
        ],
      ],
    );
  }
}

enum _Again { retry, look }

/// Eight squares over one real text field, so typing, pasting and screen
/// readers work as in any field.
class NodeCodeCells extends StatefulWidget {
  const NodeCodeCells({
    super.key,
    required this.controller,
    required this.label,
    required this.enabled,
    required this.onChanged,
    required this.onSubmitted,
    this.focusNode,
    this.autofocus = false,
  });

  final FocusNode? focusNode;
  final bool autofocus;

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final VoidCallback onChanged;

  /// Enter in the field.
  final VoidCallback onSubmitted;

  static const int length = 8;

  @override
  State<NodeCodeCells> createState() => _NodeCodeCellsState();
}

class _NodeCodeCellsState extends State<NodeCodeCells> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_repaint);
  }

  void _repaint() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_repaint);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final code = widget.controller.text;
    final next = code.length.clamp(0, NodeCodeCells.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Text(widget.label, style: type.smallStrong)),
        const SizedBox(height: KubusSpace.s8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 376),
          child: SizedBox(
            height: 48,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  child: Row(
                    children: [
                      for (var i = 0; i < NodeCodeCells.length; i++) ...[
                        if (i > 0) const SizedBox(width: KubusSpace.s8),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: _focus.hasFocus && i == next
                                    ? colors.active
                                    : widget.enabled
                                        ? colors.ink
                                        : colors.secondary,
                                width: 2,
                              ),
                            ),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  i < code.length ? code[i] : '',
                                  style: type.subheading,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Semantics(
                  label: widget.label,
                  child: Opacity(
                    opacity: 0,
                    alwaysIncludeSemantics: true,
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      autofocus: widget.autofocus,
                      enabled: widget.enabled,
                      maxLines: 1,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        UpperCaseTextFormatter(),
                        FilteringTextInputFormatter.allow(
                            RegExp('[0-9A-HJ-NP-TV-Z]')),
                        LengthLimitingTextInputFormatter(NodeCodeCells.length),
                      ],
                      onChanged: (_) => widget.onChanged(),
                      onSubmitted: (_) => widget.onSubmitted(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Setup codes are displayed uppercase; accepting lowercase silently would make
/// a correctly-read code look wrong.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}
