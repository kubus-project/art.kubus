import '../models/user_persona.dart';

/// The account state that determines whether an introduction may start.
enum IntroductionAccountState {
  guest,
  newAccount,
  existingAccount,
}

/// Review states that change the creator and institution route.
enum IntroductionApprovalStatus {
  notRequired,
  loading,
  unavailable,
  notSubmitted,
  pending,
  approved,
}

/// Ordered pages in the introduction. `hello` is both the first welcome for
/// an unscoped account creation and the action result welcome after a kept
/// action has been carried out.
enum IntroductionStep {
  hello,
  account,
  verifyEmail,
  you,
  profile,
  approval,
  wallet,
  backup,
  allow,
}

class IntroductionJourneyInput {
  const IntroductionJourneyInput({
    required this.accountState,
    required this.hasKeptAction,
    required this.emailConfirmed,
    required this.web3Build,
    this.resumeInterruptedJourney = false,
    this.personKind,
    this.approvalStatus = IntroductionApprovalStatus.notRequired,
    this.walletNeeded = false,
  });

  final IntroductionAccountState accountState;
  final bool resumeInterruptedJourney;
  final bool hasKeptAction;
  final UserPersona? personKind;
  final IntroductionApprovalStatus approvalStatus;
  final bool walletNeeded;
  final bool emailConfirmed;
  final bool web3Build;
}

class IntroductionJourneyStep {
  const IntroductionJourneyStep({
    required this.step,
    this.progressIndex,
    this.progressTotal,
  });

  final IntroductionStep step;

  /// One-based progress index. A null value means this page is a welcome or
  /// status surface and does not add a progress square.
  final int? progressIndex;
  final int? progressTotal;

  bool get countsAsProgress => progressIndex != null;
}

class IntroductionJourneyPlan {
  const IntroductionJourneyPlan(this.steps);

  final List<IntroductionJourneyStep> steps;

  bool get shouldStart => steps.isNotEmpty;

  int get progressTotal {
    for (final item in steps) {
      final total = item.progressTotal;
      if (total != null) return total;
    }
    return 0;
  }

  IntroductionJourneyStep? step(IntroductionStep step) {
    for (final item in steps) {
      if (item.step == step) return item;
    }
    return null;
  }
}

/// Pure description of the account introduction.
///
/// Authentication and navigation code can ask this class for the sequence,
/// while persisted progress decides which of those steps is next. Existing
/// accounts do not enter the introduction unless an already-started journey
/// is explicitly being resumed.
class IntroductionJourney {
  const IntroductionJourney();

  IntroductionJourneyPlan describe(IntroductionJourneyInput input) {
    final isResuming = input.resumeInterruptedJourney;
    if (input.accountState == IntroductionAccountState.guest ||
        (input.accountState == IntroductionAccountState.existingAccount &&
            !isResuming)) {
      return const IntroductionJourneyPlan(<IntroductionJourneyStep>[]);
    }

    final steps = <IntroductionStep>[];
    if (!input.hasKeptAction) {
      steps.add(IntroductionStep.hello);
    }
    steps.add(IntroductionStep.account);
    if (!input.emailConfirmed) {
      steps.add(IntroductionStep.verifyEmail);
    }
    if (input.hasKeptAction) {
      steps.add(IntroductionStep.hello);
    }
    steps.add(IntroductionStep.you);
    steps.add(IntroductionStep.profile);

    final needsApproval =
        input.personKind != null && input.personKind != UserPersona.lover;
    if (needsApproval) steps.add(IntroductionStep.approval);

    if (input.web3Build && input.walletNeeded) {
      steps
        ..add(IntroductionStep.wallet)
        ..add(IntroductionStep.backup);
    }
    steps.add(IntroductionStep.allow);

    final progressGroupByStep = <IntroductionStep, String>{
      IntroductionStep.account: 'account',
      IntroductionStep.verifyEmail: 'account',
      IntroductionStep.you: 'you',
      IntroductionStep.profile: 'profile',
      IntroductionStep.approval: 'approval',
      IntroductionStep.allow: 'allow',
    };
    final progressGroups = <String>[];
    for (final step in steps) {
      final group = progressGroupByStep[step];
      if (group != null && !progressGroups.contains(group)) {
        progressGroups.add(group);
      }
    }
    final total = progressGroups.length;
    final positions = <String, int>{
      for (var index = 0; index < progressGroups.length; index++)
        progressGroups[index]: index + 1,
    };

    return IntroductionJourneyPlan(
      List<IntroductionJourneyStep>.unmodifiable(
        steps.map((step) {
          final group = progressGroupByStep[step];
          return IntroductionJourneyStep(
            step: step,
            progressIndex: group == null ? null : positions[group],
            progressTotal: group == null ? null : total,
          );
        }),
      ),
    );
  }
}
