import 'package:art_kubus/models/user_persona.dart';
import 'package:art_kubus/services/introduction_journey.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const journey = IntroductionJourney();

  final rows = <({
    String packetRow,
    IntroductionJourneyInput input,
    List<IntroductionStep> steps,
  })>[
    (
      packetRow: 'Fresh guest stays in public discovery',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.guest,
        hasKeptAction: false,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[],
    ),
    (
      packetRow: 'Look around first enters as a guest',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.guest,
        hasKeptAction: false,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[],
    ),
    (
      packetRow: 'New email account sees Hello before account and verification',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        emailConfirmed: false,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.verifyEmail,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'New Google account does not get an email verification step',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'New action account sees account then action Hello',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: true,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.account,
        IntroductionStep.hello,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Email confirmation happens before the action Hello',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: true,
        emailConfirmed: false,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.account,
        IntroductionStep.verifyEmail,
        IntroductionStep.hello,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Artist who is not pending gets Approval',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        personKind: UserPersona.creator,
        approvalStatus: IntroductionApprovalStatus.notSubmitted,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.approval,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Pending artist request keeps its status step',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        personKind: UserPersona.creator,
        approvalStatus: IntroductionApprovalStatus.pending,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.approval,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Approved artist gets the Approval status sentence',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        personKind: UserPersona.creator,
        approvalStatus: IntroductionApprovalStatus.approved,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.approval,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Institution request uses the Approval step',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        personKind: UserPersona.institution,
        approvalStatus: IntroductionApprovalStatus.notSubmitted,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.approval,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Wallet action includes Wallet and Backup only in web3 build',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: true,
        walletNeeded: true,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.account,
        IntroductionStep.hello,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.wallet,
        IntroductionStep.backup,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Store build omits wallet setup and backup',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: true,
        walletNeeded: true,
        emailConfirmed: true,
        web3Build: false,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.account,
        IntroductionStep.hello,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.allow,
      ],
    ),
    (
      packetRow: 'Existing sign-in never starts the introduction',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.existingAccount,
        hasKeptAction: true,
        personKind: UserPersona.creator,
        approvalStatus: IntroductionApprovalStatus.notSubmitted,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[],
    ),
    (
      packetRow: 'Existing creator capability gap stays outside introduction',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.existingAccount,
        hasKeptAction: true,
        personKind: UserPersona.creator,
        approvalStatus: IntroductionApprovalStatus.pending,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[],
    ),
    (
      packetRow:
          'Interrupted journey may be explicitly resumed for its account',
      input: const IntroductionJourneyInput(
        accountState: IntroductionAccountState.existingAccount,
        resumeInterruptedJourney: true,
        hasKeptAction: false,
        personKind: UserPersona.institution,
        approvalStatus: IntroductionApprovalStatus.pending,
        emailConfirmed: true,
        web3Build: true,
      ),
      steps: const <IntroductionStep>[
        IntroductionStep.hello,
        IntroductionStep.account,
        IntroductionStep.you,
        IntroductionStep.profile,
        IntroductionStep.approval,
        IntroductionStep.allow,
      ],
    ),
  ];

  for (final row in rows) {
    test(row.packetRow, () {
      final plan = journey.describe(row.input);
      expect(
        plan.steps.map((step) => step.step).toList(),
        row.steps,
      );
    });
  }

  test('account verification shares progress with account creation', () {
    final plan = journey.describe(
      const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: false,
        emailConfirmed: false,
        web3Build: true,
      ),
    );
    final account = plan.step(IntroductionStep.account)!;
    final verify = plan.step(IntroductionStep.verifyEmail)!;

    expect(account.progressIndex, 1);
    expect(verify.progressIndex, 1);
    expect(plan.progressTotal, 4);
    expect(plan.step(IntroductionStep.hello)!.countsAsProgress, isFalse);
  });

  test('choosing artist or institution adds the fifth progress square', () {
    for (final personKind in <UserPersona>[
      UserPersona.creator,
      UserPersona.institution,
    ]) {
      final plan = journey.describe(
        IntroductionJourneyInput(
          accountState: IntroductionAccountState.newAccount,
          hasKeptAction: false,
          personKind: personKind,
          approvalStatus: IntroductionApprovalStatus.notSubmitted,
          emailConfirmed: true,
          web3Build: true,
        ),
      );
      expect(plan.progressTotal, 5, reason: personKind.storageValue);
      expect(plan.step(IntroductionStep.approval)!.progressIndex, 4);
      expect(plan.step(IntroductionStep.allow)!.progressIndex, 5);
    }
  });

  test('wallet and backup pages do not change the five journey squares', () {
    final plan = journey.describe(
      const IntroductionJourneyInput(
        accountState: IntroductionAccountState.newAccount,
        hasKeptAction: true,
        walletNeeded: true,
        emailConfirmed: true,
        web3Build: true,
      ),
    );

    expect(plan.progressTotal, 4);
    expect(plan.step(IntroductionStep.wallet)!.countsAsProgress, isFalse);
    expect(plan.step(IntroductionStep.backup)!.countsAsProgress, isFalse);
  });
}
