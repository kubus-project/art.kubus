import 'dart:ui' as ui;
import 'package:art_kubus/config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/models/wallet.dart';
import 'package:art_kubus/screens/settings_screen.dart';
import 'package:art_kubus/services/telemetry/optional_analytics_consent.dart';
import 'package:art_kubus/widgets/common/kubus_icon.dart';
import 'package:art_kubus/widgets/common/kubus_square_title.dart';
import 'package:art_kubus/widgets/wallet_transaction_card.dart';
import 'package:art_kubus/widgets/navigation/kubus_island.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/covered_marks.dart';
import '../support/settings_fixture.dart';
import '../support/settings_navigation.dart';
import '../support/qa_font_loader.dart';

Finder by(String name) => find.byKey(Key(name));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(QaFontLoader.ensureLoaded);
  for (final language in ['en', 'sl']) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets(
          'About version uses the localized build label $language $size',
          (t) async {
        await settingsFixture(t, size, language: language);
        await openSetting(
            t,
            size.width < 600
                ? 'settings_row_about'
                : 'settings_category_about');
        await openSetting(t, 'settings_row_version');

        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        if (size.width >= 600) {
          // The desktop shows the row's own page first.
          await t.tap(find.text(l.commonContinue));
          await t.pumpAndSettle();
        }
        expect(find.text(l.settingsBuildValue(AppInfo.buildNumber)),
            findsOneWidget);
        if (language == 'sl') {
          expect(find.text('Številka gradnje: ${AppInfo.buildNumber}'),
              findsOneWidget);
        }
      });
    }

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets(
          'the transactions in Settings are the wallet\'s own list '
          '$language $size', (t) async {
        await settingsFixture(
          t,
          size,
          language: language,
          walletOnly: true,
          transactions: [
            WalletTransaction(
              id: 'fee-only',
              signature: 'fee-only-signature',
              type: TransactionType.send,
              status: TransactionStatus.failed,
              token: 'SOL',
              amount: 0.001,
              timestamp: DateTime.utc(2026, 12, 29),
            ),
          ],
        );
        await openWalletSettings(t);
        await openSetting(t, 'settings_row_transactions');

        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        // The entry in the list and the head of what it opened.
        expect(find.text(l.settingsTransactionHistoryDialogTitle),
            findsNWidgets(2));
        expect(find.byType(WalletTransactionCard), findsOneWidget);
        expect(find.text(l.settingsNoTransactionsDescription), findsNothing);
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('phone root measurements, one return and title $language',
        (t) async {
      await settingsFixture(t, const Size(390, 844), language: language);
      final first = t.getRect(by('settings_row_profile'));
      final last = t.getRect(by('settings_row_exit'));
      expect(first.left, 21);
      expect(first.top, closeTo(language == 'en' ? 284 : 308, .01));
      expect(first.height, 48);
      expect(last.bottom, closeTo(language == 'en' ? 702 : 726, .01));
      expect(
          t.getTopLeft(by('settings_row_looks')).dy -
              t.getBottomLeft(by('settings_tile_account_management')).dy,
          closeTo(34, .001));
      final arrows = find.byWidgetPredicate(
          (w) => w is KubusIcon && w.glyph == KubusGlyph.chevron);
      expect(arrows, findsNWidgets(8));
      for (var i = 0; i < 8; i++) {
        expect(t.getCenter(arrows.at(i)).dx, 361);
      }
      expect(find.byType(KubusIsland), findsNothing);
      await openSetting(t, 'settings_tile_privacy_settings');
      expect(by('page_back'), findsOneWidget);
      expect(find.byType(KubusSquareTitle), findsOneWidget);
      expect(find.byType(KubusIsland), findsNothing);
      final check = by('settings_privacy_private_profile');
      final node = t.getSemantics(check);
      expect(node.flagsCollection.isToggled == ui.Tristate.isTrue, isTrue);
      final label =
          AppLocalizations.of(t.element(check))!.settingsPrivateProfileTitle;
      expect(label.allMatches(node.label).length, 1);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(by('settings_row_profile'), findsOneWidget);
    });
    testWidgets('desktop 1440 measures $language', (t) async {
      await settingsFixture(t, const Size(1440, 900), language: language);
      expect(t.getSize(by('settings_marker')), const Size.square(13));
      expect(t.getTopLeft(by('settings_marker')).dy, closeTo(364, .01));
      final search = t.getRect(by('settings_search'));
      expect(search.left, closeTo(155.083, 0.01));
      expect(search.top, 40);
      expect(search.size, const Size(196, 48));
      expect(t.getTopLeft(by('settings_category_you')).dy, closeTo(346, .01));
      final first = t.getRect(by('settings_row_profile'));
      expect(first.left, closeTo(500.33, .01));
      expect(first.top, 234);
      expect(first.width, closeTo(439.33, .01));
      expect(
          t
              .getCenter(find.descendant(
                  of: by('settings_row_profile'),
                  matching: find.byWidgetPredicate(
                      (w) => w is KubusIcon && w.glyph == KubusGlyph.chevron)))
              .dx,
          closeTo(918.66, .01));
      for (final v in ['12', '86', '54']) {
        final style = t.widget<Text>(find.text(v)).style!;
        expect(style.fontSize, 44);
        expect(style.fontWeight, FontWeight.w800);
        expect(style.height! * 44, closeTo(48, .01));
      }
      expect(
          find.text(language == 'en' ? '6 of 24' : '6 od 24'), findsOneWidget);
      await openSetting(t, 'desktop_settings_sidebar_item_4');
      final title = find.text(
          AppLocalizations.of(t.element(find.byType(SettingsScreen)))!
              .settingsPagePrivacy);
      expect(title, findsNWidgets(2));
      expect(t.getTopLeft(title.first).dy,
          closeTo(t.getTopLeft(title.last).dy, 1));
      expect(t.getTopLeft(title.last).dx, closeTo(960.67, .01));
    });
    for (final size in const <Size>[Size(390, 844), Size(1440, 900)]) {
      testWidgets(
          'Analytics is one real settings detail and toggles by name '
          '$language $size', (t) async {
        final semantics = t.ensureSemantics();
        await settingsFixture(t, size, language: language);
        final desktop = size.width >= 1024;
        await openSetting(
            t, desktop ? 'settings_category_data' : 'settings_row_data');
        if (desktop) await openSetting(t, 'settings_row_analytics');

        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        final title = l.settingsAnalyticsTileTitle;
        final detail = find.byKey(desktop
            ? const Key('settings_detail')
            : const Key('settings_body'));
        expect(detail, findsOneWidget);

        final toggle = settingsCheck(title);
        expect(toggle, findsOneWidget);
        expect(
          find.descendant(of: detail, matching: toggle),
          findsOneWidget,
        );
        if (desktop) {
          expect(
            find.descendant(
              of: detail,
              matching: find.text(title, findRichText: true),
            ),
            findsOneWidget,
          );
        } else {
          expect(t.widget<SettingsCheck>(toggle).showTitle, isFalse);
        }
        final before = t.widget<SettingsCheck>(toggle).value;
        expect(before, isNotNull);
        final node = t.getSemantics(toggle);
        expect(node.getSemanticsData().label, contains(title));
        expect(
          RegExp(RegExp.escape(title))
              .allMatches(node.getSemanticsData().label)
              .length,
          1,
        );
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
        await t.tap(toggle);
        await t.pumpAndSettle();
        expect(t.widget<SettingsCheck>(toggle).value, isNot(before));
        expect(t.takeException(), isNull);
        semantics.dispose();
        // The consent authority is one per process, and its write queue ends on
        // this test's clock: empty it here, or the next write waits behind it.
        await OptionalAnalyticsConsent.instance.resetForTesting();
      });
    }
    testWidgets('no promotion choices while promotion is off $language',
        (t) async {
      await settingsFixture(t, const Size(1440, 900),
          language: language, promotionsOpen: false);
      final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
      await openSetting(t, 'settings_search');
      Future<Finder> result(String query) async {
        await t.enterText(find.byType(TextField), query);
        await t.pump();
        return find.descendant(
            of: find.byType(ListView), matching: find.text(query));
      }

      expect(await result(l.settingsInAppNotificationsArtistHubTitle),
          findsOneWidget);
      expect(await result(l.settingsInAppNotificationsPromotionTitle),
          findsNothing);
      expect(await result(l.settingsEmailPreferencesActivityPromotionTitle),
          findsNothing);
    });
    for (final desktop in [false, true]) {
      for (final guest in [false, true]) {
        testWidgets(
            'search visits the eligible control $desktop $guest $language',
            (t) async {
          await settingsFixture(
              t, desktop ? const Size(1440, 900) : const Size(390, 844),
              guest: guest, language: language);
          final l =
              AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
          await openSetting(t, 'settings_search');
          Future<Finder> result(String query) async {
            await t.enterText(find.byType(TextField), query);
            await t.pump();
            return find.descendant(
                of: find.byType(ListView), matching: find.text(query));
          }

          for (final label in [
            l.settingsPageSecurity,
            l.settingsPagePrivacy,
            l.settingsDeleteAccountTileTitle,
            l.commonNotifications,
            l.settingsEditProfileTileTitle,
            l.userProfileAchievementsTitle,
            l.authSecureAccountTitle,
            l.settingsSetPinTileTitle,
            l.settingsRequirePinTileTitle,
            l.settingsAutoLockTileTitle,
            l.settingsPrivateProfileTitle,
            l.settingsShowActivityStatusTitle,
            l.settingsShareLastVisitedLocationTitle,
            l.desktopSettingsShowAchievementsTitle,
            l.settingsAllowMessagesTitle,
            l.settingsAppNotificationsSectionTitle,
            l.settingsInAppNotificationsMasterTitle,
            l.settingsInAppNotificationsArtTitle,
            l.settingsInAppNotificationsCommunityTitle,
            l.settingsInAppNotificationsInstitutionHubTitle,
            l.settingsInAppNotificationsArtistHubTitle,
            l.settingsInAppNotificationsAccountTitle,
            l.settingsInAppNotificationsPromotionTitle,
            l.settingsEmailPreferencesProductUpdatesTitle,
            l.settingsEmailPreferencesNewsletterTitle,
            l.settingsEmailPreferencesCommunityDigestTitle,
            l.settingsEmailPreferencesActivityArtTitle,
            l.settingsEmailPreferencesActivityCommunityTitle,
            l.settingsEmailPreferencesActivityArtistHubTitle,
            l.settingsEmailPreferencesActivityInstitutionHubTitle,
            l.settingsEmailPreferencesActivityPromotionTitle,
            l.settingsEmailPreferencesCriticalAccountSecurityTitle,
            l.settingsEmailPreferencesTransactionalTitle,
            l.settingsLogoutTileTitle,
          ]) {
            expect(await result(label), guest ? findsNothing : findsOneWidget,
                reason: label);
          }
          expect(await result(l.settingsResetAppTileTitle), findsOneWidget);
          if (language == 'sl') {
            // Typed without the marks, the control still comes up under its
            // own name.
            for (final (typed, label) in [
              ('pocisti', l.settingsPageClear),
              ('POMOC', l.settingsAboutSupportTileTitle),
            ]) {
              await t.enterText(find.byType(TextField), typed);
              await t.pump();
              expect(
                  find.descendant(
                      of: find.byType(ListView), matching: find.text(label)),
                  findsOneWidget,
                  reason: typed);
            }
          }
          for (final label in [
            l.settingsWalletConnectionTileTitle,
            l.settingsTransactionHistoryTileTitle,
            l.settingsExportRecoveryPhraseTileTitle,
            l.settingsImportWalletTileTitle,
            l.settingsEmailPreferencesCriticalWalletSecurityTitle,
            l.settingsShowCollectionTitle,
          ]) {
            expect(
                await result(label),
                !guest && AppConfig.allowsDestination('wallet')
                    ? findsOneWidget
                    : findsNothing,
                reason: label);
          }
          for (final label in [
            l.settingsInAppNotificationsDaoTitle,
            l.settingsEmailPreferencesActivityDaoTitle
          ]) {
            expect(
                await result(label),
                !guest && AppConfig.allowsDestination(AppDestination.governance)
                    ? findsOneWidget
                    : findsNothing,
                reason: label);
          }
          for (final label in [
            l.settingsBiometricTileTitle,
            l.settingsUseBiometricsOnUnlockTitle,
            l.settingsSkipOnboardingTileTitle,
            l.settingsPlatformFeaturesSectionTitle
          ]) {
            expect(await result(label), findsNothing, reason: label);
          }
          expect(
              await result(l.settingsWalletSectionTitle),
              !guest && AppConfig.allowsDestination('wallet')
                  ? findsOneWidget
                  : findsNothing);
          expect(
              await result(l.availabilityNodeNavTitle),
              !guest && AppConfig.isFeatureEnabled('availabilityNodes')
                  ? findsOneWidget
                  : findsNothing);
          for (final label in [
            l.settingsPageClear,
            l.settingsLanguageTitle,
            l.settingsDataExportTileTitle,
            l.settingsAboutSupportTileTitle,
            l.settingsPushNotificationsTitle,
            l.settingsAnalyticsTileTitle,
            l.settingsPageTheme,
            l.settingsPageAccent,
            l.settingsReduceEffectsTitle,
            l.moderationScreenTitle,
            l.settingsAboutVersionTileTitle,
            l.settingsAboutTermsTileTitle,
            l.settingsAboutPrivacyTileTitle,
            l.settingsAboutLicensesTileTitle,
            l.desktopSettingsFeaturesSectionTitle
          ]) {
            expect(await result(label), findsOneWidget, reason: label);
          }
          final target = guest
              ? l.settingsAnalyticsTileTitle
              : l.settingsAllowMessagesTitle;
          await t.tap(await result(target));
          await t.pumpAndSettle();
          expect(settingsCheck(target).hitTestable(), findsOneWidget);
        });
      }
    }
  }
  for (final size in [
    const Size(360, 640),
    const Size(844, 390),
    const Size(1024, 600),
    const Size(1440, 900)
  ]) {
    testWidgets('Cancel every account confirmation at 200 percent, $size',
        (t) async {
      await settingsFixture(t, size, language: 'sl', scale: 2, dark: true);
      final desktop = size.width >= 1024;
      final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
      await openSetting(
          t, desktop ? 'settings_category_exit' : 'settings_row_exit');
      for (final id in ['logout', 'reset', 'delete']) {
        await openSetting(t, 'settings_row_$id');
        if (desktop) await openSetting(t, 'settings_continue');
        expect(by('settings_confirmation'), findsOneWidget);
        final cancel = find.descendant(
            of: by('settings_confirmation'),
            matching: find.text(l.commonCancel));
        await t.ensureVisible(cancel);
        await t.pump();
        await t.tap(cancel);
        await t.pumpAndSettle();
        expect(by('settings_confirmation'), findsNothing);
        expect(t.takeException(), isNull);
      }
    });
  }
  for (final size in [const Size(390, 844), const Size(1440, 900)]) {
    testWidgets('a guest can reset the app and cancel it, $size', (t) async {
      await settingsFixture(t, size, guest: true);
      final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
      final desktop = size.width >= 1024;
      await openSetting(
          t, desktop ? 'settings_category_data' : 'settings_row_data');
      await openSetting(t, 'settings_row_reset');
      if (desktop) await openSetting(t, 'settings_continue');
      expect(by('settings_confirmation'), findsOneWidget);
      expect(find.text(l.settingsResetAppDialogTitle), findsOneWidget);
      await t.tap(find.descendant(
          of: by('settings_confirmation'),
          matching: find.text(l.commonCancel)));
      await t.pumpAndSettle();
      expect(by('settings_confirmation'), findsNothing);
      expect(by('settings_category_exit'), findsNothing);
      expect(by('settings_row_exit'), findsNothing);
    });
  }
  for (final desktop in [false, true]) {
    for (final ended in [false, true]) {
      testWidgets(
          'the lock can be changed without a session only when the device '
          'keeps an account, desktop $desktop, ended session $ended',
          (t) async {
        await settingsFixture(
            t, desktop ? const Size(1440, 900) : const Size(390, 844),
            guest: true, endedSession: ended);
        final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
        await openSetting(
            t, desktop ? 'settings_category_data' : 'settings_row_data');
        final lock = ended ? findsOneWidget : findsNothing;
        expect(by('settings_row_setPin'), lock);
        expect(by('settings_row_autoLock'), lock);
        if (desktop && ended) await openSetting(t, 'settings_row_requirePin');
        final pin = settingsCheck(l.settingsRequirePinTileTitle);
        expect(pin, lock);
        if (ended) expect(t.widget<SettingsCheck>(pin).value, isFalse);
        expect(by('settings_row_security'), findsNothing);
      });
    }
  }
  testWidgets('a long title keeps clear of Search', (t) async {
    await settingsFixture(t, const Size(430, 900));
    double top() => t.getTopLeft(find.byType(KubusSquareTitle)).dy;
    final usual = top();
    await openSetting(t, 'settings_row_data');
    expect(top(), usual);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await openSetting(t, 'settings_row_about');
    expect(top(), usual + 34);
  });
  testWidgets('a part with its own heading stands 34 apart on the phone',
      (t) async {
    await settingsFixture(t, const Size(430, 900));
    final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
    await openSetting(t, 'settings_row_about');
    expect(
        t.getTopLeft(find.text(l.desktopSettingsFeaturesSectionTitle)).dy -
            t.getBottomLeft(by('settings_row_licenses')).dy,
        closeTo(34, 1));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await openSetting(t, 'settings_row_looks');
    expect(find.text(l.settingsReduceEffectsTitle), findsOneWidget);
  });
  testWidgets('Escape goes up one level on the phone', (t) async {
    await settingsFixture(t, const Size(390, 844));
    await openSetting(t, 'settings_row_looks');
    expect(by('settings_row_profile'), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(by('settings_row_profile'), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
  });
  testWidgets('Tab goes down one column before the next, its mark on the bar',
      (t) async {
    await settingsFixture(t, const Size(1440, 900), rail: false);
    expect(coveredMarks(t), isEmpty);
    final columns = <int>[];
    for (var i = 0; i < 40; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final at = FocusManager.instance.primaryFocus!.rect;
      final column = at.left < 490 ? 1 : (at.left < 950 ? 2 : 3);
      if (columns.isEmpty || columns.last != column) columns.add(column);
      if (columns.length > 3) break;
    }
    expect(columns.take(3), [1, 2, 3]);
  });
  testWidgets('a narrower window keeps the open control and one step back',
      (t) async {
    await settingsFixture(t, const Size(1440, 900), rail: false);
    final l = AppLocalizations.of(t.element(find.byType(SettingsScreen)))!;
    await openSetting(t, 'settings_category_looks');
    await openSetting(t, 'settings_row_theme');
    expect(settingsCheck(l.settingsThemeModeDark), findsOneWidget);
    final route = ModalRoute.of(t.element(find.byType(SettingsScreen)))!;
    expect(route.willHandlePopInternally, isFalse);

    t.view.physicalSize = const Size(800, 900);
    await t.pumpAndSettle();
    expect(settingsCheck(l.settingsThemeModeDark), findsOneWidget);
    expect(by('settings_row_profile'), findsNothing);
    expect(route.willHandlePopInternally, isTrue);

    t.view.physicalSize = const Size(1440, 900);
    await t.pumpAndSettle();
    expect(settingsCheck(l.settingsThemeModeDark), findsOneWidget);
    expect(route.willHandlePopInternally, isFalse);

    t.view.physicalSize = const Size(800, 900);
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(by('settings_row_profile'), findsOneWidget);
    expect(settingsCheck(l.settingsThemeModeDark), findsNothing);
    expect(route.willHandlePopInternally, isFalse);
  });
  for (final email in [false, true]) {
    testWidgets('no inferred public or confirmed status email=$email',
        (t) async {
      await settingsFixture(t, const Size(1440, 900),
          confirmed: null, verified: false, email: email, sparseStats: true);
      expect(by('settings_numbers'), findsNothing);
      expect(find.text('0'), findsNothing);
      expect(find.text('Public'), findsNothing);
      expect(find.text('Email confirmed'), findsNothing);
      await openSetting(t, 'desktop_settings_sidebar_item_4');
      final toggle = t.widget<SettingsCheck>(
          by('desktop_settings_privacy_private_profile'));
      expect(toggle.value, isNull);
      expect(toggle.onChanged, isNull);
    });
  }
  for (final size in const [
    Size(360, 640),
    Size(390, 844),
    Size(844, 390),
    Size(1024, 600),
    Size(1440, 900),
    Size(2400, 1300)
  ]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final lang in ['sl', 'en']) {
        testWidgets('all pages scroll $size $scale $lang', (t) async {
          final desktop = size.width >= 1024;
          await settingsFixture(t, size,
              language: lang, scale: scale, dark: lang == 'sl');
          void check() {
            expect(t.takeException(), isNull);
            expect(find.byType(KubusSquareTitle), findsOneWidget);
            expect(find.byType(SingleChildScrollView), findsWidgets);
          }

          check();
          if (desktop) {
            for (final group in ['you', 'looks', 'data', 'about', 'exit']) {
              await openSetting(t, 'settings_category_$group');
              check();
              final rows = t
                  .widgetList<Semantics>(find.byType(Semantics))
                  .map((s) => s.key)
                  .whereType<ValueKey<String>>()
                  .map((k) => k.value)
                  .where((k) =>
                      k.startsWith('desktop_settings_sidebar_') ||
                      k.startsWith('settings_row_'))
                  .toList();
              for (final row in rows) {
                await openSetting(t, row);
                check();
              }
            }
          } else {
            for (final id in [
              'row_profile',
              'row_security',
              'tile_privacy_settings',
              'tile_account_management',
              'row_looks',
              'row_data',
              'row_about',
              'row_exit'
            ]) {
              await openSetting(t, 'settings_$id');
              check();
              expect(by('page_back'), findsOneWidget);
              await t.binding.handlePopRoute();
              await t.pump();
            }
          }
        });
      }
    }
  }
}
