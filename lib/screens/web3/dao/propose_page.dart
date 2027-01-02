import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../features/web3/web3_capabilities.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/dao.dart';
import '../../../providers/dao_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/wallet_provider.dart';
import '../../../providers/web3provider.dart';
import '../../../utils/dao_action_state.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../utils/wallet_action_guard.dart';
import '../../../widgets/common/kubus_check_square.dart';
import '../../../widgets/common/kubus_kind_square.dart';
import '../../../widgets/creator/flat/creator_fields.dart';
import '../../../widgets/creator/flat/creator_frame.dart';
import '../../../widgets/creator/flat/unsaved_guard.dart';
import '../../../widgets/dao/governance_lead.dart';
import '../../../widgets/kubus_snackbar.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../desktop/desktop_shell.dart';
import '../../../widgets/common/kubus_problem_line.dart';

/// Writing a new proposal: what it says, what kind it is and how long voting
/// stays open. Leaving with typed words asks first.
class ProposePage extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const ProposePage({super.key});

  @override
  bool get ownsDesktopBack => true;

  @override
  State<ProposePage> createState() => _ProposePageState();
}

/// The kinds offered and the type each is sent as.
const Map<String, ProposalType> _kinds = <String, ProposalType>{
  'platform_update': ProposalType.platformUpdate,
  'new_feature': ProposalType.featureRequest,
  'policy_change': ProposalType.governance,
  'treasury_allocation': ProposalType.rewards,
  'community_initiative': ProposalType.community,
  'technical_improvement': ProposalType.featureRequest,
};

String _kindLabel(AppLocalizations l10n, String kind) => switch (kind) {
      'platform_update' => l10n.daoCategoryPlatformUpdate,
      'new_feature' => l10n.daoCategoryNewFeature,
      'policy_change' => l10n.daoCategoryPolicyChange,
      'treasury_allocation' => l10n.daoCategoryTreasuryAllocation,
      'community_initiative' => l10n.daoCategoryCommunityInitiative,
      _ => l10n.daoCategoryTechnicalImprovement,
    };

class _ProposePageState extends State<ProposePage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _period = TextEditingController();
  final DaoActionState _actions = DaoActionState();
  String _kind = _kinds.keys.first;
  String? _problem;
  int _reveal = 0;
  bool _sent = false;

  @override
  void initState() {
    super.initState();
    for (final field in [_title, _description, _period]) {
      field.addListener(_changed);
    }
    // The requirement below reads the wallet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<WalletProvider>().ensureWalletData().ignore();
    });
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _period.dispose();
    super.dispose();
  }

  bool get _dirty =>
      !_sent &&
      (_title.text.isNotEmpty ||
          _description.text.isNotEmpty ||
          _period.text.isNotEmpty ||
          _kind != _kinds.keys.first);

  /// Seven days when the field is left empty; what is not a whole number of
  /// days is refused like zero, never read as seven.
  int get _votingDays {
    final typed = _period.text.trim();
    return typed.isEmpty ? 7 : int.tryParse(typed) ?? 0;
  }

  void _say(String message) => setState(() {
        _problem = message;
        _reveal++;
      });

  Future<void> _submit() async {
    if (_actions.proposalSubmitInFlight) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context)!;

    if (_title.text.isEmpty || _description.text.isEmpty) {
      _say(l10n.daoProposalFillRequiredFieldsToast);
      return;
    }

    final votingDays = _votingDays;
    if (votingDays <= 0) {
      _say(l10n.governancePeriodTooShort);
      return;
    }

    final daoProvider = context.read<DAOProvider>();
    final web3Provider = context.read<Web3Provider>();
    final walletProvider = context.read<WalletProvider>();
    final profileProvider = context.read<ProfileProvider>();

    if (!await WalletActionGuard.ensureGovernanceAccess(
      context: context,
      profileProvider: profileProvider,
      walletProvider: walletProvider,
    )) {
      return;
    }
    if (!mounted) return;

    final wallet =
        (walletProvider.currentWalletAddress ?? web3Provider.walletAddress)
            .trim();

    if (wallet.isEmpty) {
      _say(l10n.daoProposalWalletRequiredToast);
      return;
    }

    if (!_actions.beginProposalSubmit()) return;
    setState(() => _problem = null);

    try {
      await daoProvider.createProposal(
        title: _title.text.trim(),
        description: _description.text.trim(),
        type: _kinds[_kind]!,
        votingPeriodDays: votingDays,
      );

      if (!mounted) return;
      messenger.showKubusSnackBar(
        SnackBar(content: Text(l10n.daoProposalSubmittedToast)),
      );
      setState(() => _sent = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ProposePage: unable to submit proposal: $e');
      }
      if (!mounted) return;
      _say(l10n.daoProposalSubmitFailedToast);
    } finally {
      if (mounted) {
        setState(() => _actions.endProposalSubmit());
      }
    }
  }

  void _leave() {
    if (!mounted) return;
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.popScreen();
      return;
    }
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final wallet = context.watch<WalletProvider>();
    final capabilities = Web3CapabilityResolver.resolve(
      Web3CapabilityContext.fromProviders(
        profileProvider: context.watch<ProfileProvider>(),
        walletProvider: wallet,
      ),
    );
    final may = capabilities.canCreateProposal;
    final days = _votingDays;

    return CreatorUnsavedGuard(
      dirty: _dirty,
      busy: _actions.proposalSubmitInFlight,
      child: CreatorFrame(
        title: l10n.governanceProposeTitle,
        steps: const [],
        current: 0,
        onStep: (_) {},
        onBack: () => Navigator.of(context).maybePop(),
        closeLabel: l10n.commonClose,
        reveal: _reveal,
        footer: may
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_problem != null) ...[
                    KubusProblemLine(_problem!),
                    const SizedBox(height: KubusSpace.s13),
                  ],
                  CreatorButton(
                    label: l10n.daoCreateProposalSubmitButtonLabel,
                    busy: _actions.proposalSubmitInFlight,
                    onPressed: _submit,
                  ),
                ],
              )
            : null,
        children: !may
            ? [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: GovernanceParticipation(capabilities: capabilities),
                ),
              ]
            : [
                CreatorTextBox(
                  label: l10n.daoCreateProposalFieldTitleLabel,
                  hint: l10n.daoCreateProposalFieldTitleHint,
                  controller: _title,
                ),
                const SizedBox(height: KubusSpace.s21),
                CreatorTextBox(
                  label: l10n.commonDescription,
                  hint: l10n.daoCreateProposalFieldDescriptionHint,
                  controller: _description,
                  maxLines: 5,
                ),
                const SizedBox(height: KubusSpace.s21),
                CreatorLabel(l10n.daoProposalCategoryLabel),
                for (final kind in _kinds.keys)
                  KubusCheckRow(
                    key: ValueKey<String>('propose-kind-$kind'),
                    label: _kindLabel(l10n, kind),
                    title: Text(_kindLabel(l10n, kind)),
                    value: kind == _kind,
                    onChanged: (_) => setState(() => _kind = kind),
                  ),
                const SizedBox(height: KubusSpace.s21),
                CreatorTextBox(
                  label: l10n.daoCreateProposalFieldVotingPeriodLabel,
                  hint: l10n.daoCreateProposalFieldVotingPeriodHint,
                  helper: l10n.governancePeriodEmptyHint,
                  controller: _period,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: KubusSpace.s34),
                _Requirement(
                  l10n.governanceRequireSigner,
                  met: wallet.authority.canTransact,
                ),
                _Requirement(
                  l10n.governanceRequireWords,
                  met: _title.text.isNotEmpty && _description.text.isNotEmpty,
                ),
                _Requirement(
                  l10n.governanceRequirePeriod(days),
                  met: days > 0,
                ),
              ],
      ),
    );
  }
}

/// One requirement in plain words, its 13 px square filled once it is met.
class _Requirement extends StatelessWidget {
  const _Requirement(this.text, {required this.met});

  final String text;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final style = KubusFamilyType.of(context).body;
    return Semantics(
      container: true,
      checked: met,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KubusSpace.s8 / 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: KubusSpace.s13,
              height: KubusSpace.s13,
              margin: EdgeInsets.only(
                top: KubusKindSquare.topBeside(context, style),
              ),
              decoration: BoxDecoration(
                color: met ? colors.ink : null,
                border: Border.all(
                  color: met ? colors.ink : colors.secondary,
                  width: 2,
                ),
              ),
            ),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: Text(text, style: style)),
          ],
        ),
      ),
    );
  }
}
