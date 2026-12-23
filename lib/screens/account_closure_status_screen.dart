import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../models/account_closure.dart';
import '../services/backend_api_service.dart';
import '../utils/kubus_family_tokens.dart';
import '../widgets/common/kubus_flat_link.dart';
import '../widgets/forms/kubus_form.dart';
import '../widgets/navigation/kubus_island.dart';
import '../widgets/navigation/kubus_page.dart';
import '../widgets/navigation/kubus_place.dart';
import '../widgets/states/kubus_product_states.dart';
import '../widgets/support/support_parts.dart';

/// Public navigation, authenticated by the narrow receipt rather than a login.
class AccountClosureStatusScreen extends StatefulWidget
    implements KubusIslandAware {
  const AccountClosureStatusScreen({super.key});

  @override
  State<AccountClosureStatusScreen> createState() =>
      _AccountClosureStatusScreenState();
}

class _AccountClosureStatusScreenState
    extends State<AccountClosureStatusScreen> {
  final _input = TextEditingController();
  final _api = BackendApiService();
  AccountClosureReceipt? _receipt;
  AccountClosureStatus? _status;
  bool _busy = true;
  bool _failed = false;

  /// The pasted receipt was not taken: said above the button that took it.
  bool _importFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final receipt = await _api.loadAccountClosureReceipt();
      if (!mounted) return;
      _receipt = receipt;
      if (receipt != null) {
        _status = await _api.getAccountClosureStatus(receipt);
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
          _status = null;
        });
      }
    }
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _failed = false;
      _importFailed = false;
    });
    try {
      final receipt = AccountClosureReceipt.fromJson(
          Map<String, dynamic>.from(jsonDecode(_input.text.trim()) as Map));
      final status = await _api.getAccountClosureStatus(receipt);
      await _api.saveAccountClosureReceipt(receipt);
      if (!mounted) return;
      _input.clear();
      setState(() {
        _receipt = receipt;
        _status = status;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _importFailed = true;
          _status = null;
        });
      }
    }
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stateText = switch (_status?.state) {
      AccountClosureState.received => l10n.accountClosureReceived,
      AccountClosureState.processing => l10n.accountClosureProcessing,
      AccountClosureState.reviewRequired => l10n.accountClosureReviewRequired,
      AccountClosureState.completedManaged =>
        l10n.accountClosureCompletedManaged,
      null => null,
    };
    final type = KubusFamilyType.of(context);
    final canPop = Navigator.of(context).canPop();
    void refresh() {
      setState(() {
        _busy = true;
        _failed = false;
        _importFailed = false;
      });
      _load();
    }

    Widget link(String label, VoidCallback? onPressed) => Align(
          alignment: AlignmentDirectional.centerStart,
          child: KubusFlatLink(
              underline: true, label: label, onPressed: onPressed),
        );
    final receipt = _receipt;
    // Reached after the account is gone, so no island: there is no place of
    // the person's own to go to.
    return KubusPage(
      title: l10n.closureTitle,
      place: KubusPlace.profile,
      embedded: true,
      isTab: !canPop,
      onBack: canPop ? () => Navigator.of(context).maybePop() : null,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_busy) const KubusPageLoading(),
                  if (stateText != null) ...[
                    Semantics(
                      header: true,
                      child: Text(stateText, style: type.heading),
                    ),
                    const SizedBox(height: KubusSpace.s13),
                  ],
                  Text(l10n.accountClosureLimitations, style: type.body),
                  if (_status?.lawfulRetention == true) ...[
                    const SizedBox(height: KubusSpace.s13),
                    Text(l10n.accountClosureLawfulRetention, style: type.body),
                  ],
                  const SizedBox(height: KubusSpace.s21),
                  if (_failed)
                    SupportError(l10n.accountClosureStatusUnavailable),
                  if (receipt != null) ...[
                    SupportInkButton(
                      label: l10n.accountClosureRefresh,
                      onPressed: _busy ? null : refresh,
                    ),
                    const SizedBox(height: KubusSpace.s8),
                    link(
                      l10n.accountClosureCopyReceipt,
                      _busy
                          ? null
                          : () async {
                              await Clipboard.setData(
                                  ClipboardData(text: receipt.encode()));
                            },
                    ),
                  ],
                  Text(l10n.accountClosureReceiptPrivacy, style: type.small),
                  const SizedBox(height: KubusSpace.s34),
                  ExcludeSemantics(
                    child: Text(l10n.accountClosurePasteReceipt,
                        style: type.smallStrong),
                  ),
                  const SizedBox(height: KubusSpace.s8),
                  Semantics(
                    label: l10n.accountClosurePasteReceipt,
                    child: TextField(
                      controller: _input,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: kubusFlatFieldTextStyle(context),
                      decoration: kubusFlatFieldDecoration(context),
                    ),
                  ),
                  const SizedBox(height: KubusSpace.s13),
                  if (_importFailed)
                    SupportError(l10n.accountClosureStatusUnavailable),
                  if (receipt == null)
                    SupportInkButton(
                      label: l10n.accountClosureCheckReceipt,
                      onPressed: _busy ? null : _import,
                    )
                  else
                    link(l10n.accountClosureCheckReceipt,
                        _busy ? null : _import),
                  const SizedBox(height: KubusSpace.s34),
                  link(
                    l10n.accountClosureContinue,
                    () => Navigator.of(context)
                        .pushNamedAndRemoveUntil('/onboarding', (_) => false),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
