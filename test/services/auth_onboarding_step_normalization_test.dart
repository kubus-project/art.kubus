import 'package:art_kubus/services/auth_onboarding_service.dart';
import 'package:art_kubus/services/onboarding_state_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('direct and saved wallet step names normalize in both profiles',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    const oldName = 'walletConnect';
    const currentName = 'walletSetup';

    for (final web3Enabled in <bool>[true, false]) {
      final expected = web3Enabled ? currentName : 'account';
      final ids = AuthOnboardingService.accountStepIdsFor(
        web3Enabled: web3Enabled,
      );
      expect(ids.contains(currentName), web3Enabled);
      expect(
        AuthOnboardingService.persistedStepId(
          currentName,
          web3Enabled: web3Enabled,
        ),
        web3Enabled ? oldName : 'account',
      );
      for (final source in <String>[oldName, currentName]) {
        expect(
          AuthOnboardingService.normalizeStepId(
            source,
            web3Enabled: web3Enabled,
          ),
          expected,
          reason: 'direct resume of $source with web3=$web3Enabled',
        );
        expect(
          await OnboardingStateService.saveFlowProgress(
            prefs: prefs,
            onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
            completedSteps: <String>{source},
            deferredSteps: const <String>{},
            flowScopeKey: 'normalization-$web3Enabled-$source',
          ),
          isTrue,
        );
        final saved = await OnboardingStateService.loadFlowProgress(
          prefs: prefs,
          onboardingVersion: AuthOnboardingService.onboardingFlowVersion,
          flowScopeKey: 'normalization-$web3Enabled-$source',
        );
        expect(
          saved.completedSteps
              .map((step) => AuthOnboardingService.normalizeStepId(
                    step,
                    web3Enabled: web3Enabled,
                  ))
              .toSet(),
          <String>{expected},
          reason: 'saved resume of $source with web3=$web3Enabled',
        );
      }
    }
  });
}
