import 'package:flutter/material.dart';
import '../../../config/config.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import 'package:art_kubus/utils/kubus_accent_gradients.dart';
import 'package:art_kubus/widgets/common/kubus_glyph.dart';
import 'web3_onboarding.dart';

List<Color> _g(KubusAccentGradient g) => [g.start, g.end];

class DAOOnboardingData {
  static const String featureKey = 'DAO';

  static String featureTitle(AppLocalizations l10n) =>
      l10n.web3FeatureGovernanceTitle;

  static List<OnboardingPage> pages(AppLocalizations l10n) => [
        OnboardingPage(
          title: l10n.web3DaoP1Title,
          description: l10n.web3DaoP1Description,
          icon: KubusGlyph.institution,
          gradientColors: _g(KubusAccentGradients.tealBlue),
          features: [
            l10n.web3DaoP1Feature1,
            l10n.web3DaoP1Feature2,
            l10n.web3DaoP1Feature3,
            l10n.web3DaoP1Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3DaoP2Title,
          description: l10n.web3DaoP2Description,
          icon: KubusGlyph.vote,
          gradientColors: _g(KubusAccentGradients.cyanBlue),
          features: [
            l10n.web3DaoP2Feature1,
            l10n.web3DaoP2Feature2,
            l10n.web3DaoP2Feature3,
            l10n.web3DaoP2Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3DaoP3Title,
          description: l10n.web3DaoP3Description,
          icon: KubusGlyph.light,
          gradientColors: _g(KubusAccentGradients.sunset),
          features: [
            l10n.web3DaoP3Feature1,
            l10n.web3DaoP3Feature2,
            l10n.web3DaoP3Feature3,
            l10n.web3DaoP3Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3DaoP4Title,
          description: l10n.web3DaoP4Description,
          icon: KubusGlyph.flash,
          gradientColors: _g(KubusAccentGradients.violet),
          features: [
            l10n.web3DaoP4Feature1,
            l10n.web3DaoP4Feature2,
            l10n.web3DaoP4Feature3,
            l10n.web3DaoP4Feature4,
          ],
        ),
      ];
}

class ArtistStudioOnboardingData {
  static const String featureKey = 'Artist Studio';

  static String featureTitle(AppLocalizations l10n) =>
      l10n.web3FeatureArtistStudioTitle;

  static List<OnboardingPage> pages(AppLocalizations l10n) => [
        OnboardingPage(
          title: l10n.web3ArtistStudioP1Title,
          description: l10n.web3ArtistStudioP1Description,
          icon: KubusGlyph.studio,
          gradientColors: _g(KubusAccentGradients.cyanBlue),
          features: [
            l10n.web3ArtistStudioP1Feature1,
            l10n.web3ArtistStudioP1Feature2,
            l10n.web3ArtistStudioP1Feature3,
            l10n.web3ArtistStudioP1Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3ArtistStudioP2Title,
          description: AppConfig.allowsDestination('editions')
              ? l10n.web3ArtistStudioP2Description
              : l10n.storeStudioGallery,
          icon: KubusGlyph.artwork,
          gradientColors: _g(KubusAccentGradients.emerald),
          features: [
            l10n.web3ArtistStudioP2Feature1,
            l10n.web3ArtistStudioP2Feature2,
            l10n.web3ArtistStudioP2Feature3,
            l10n.web3ArtistStudioP2Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3ArtistStudioP3Title,
          description: l10n.web3ArtistStudioP3Description,
          icon: KubusGlyph.ar,
          gradientColors: _g(KubusAccentGradients.cyanBlue),
          features: [
            l10n.web3ArtistStudioP3Feature1,
            l10n.web3ArtistStudioP3Feature2,
            l10n.web3ArtistStudioP3Feature3,
            l10n.web3ArtistStudioP3Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3ArtistStudioP4Title,
          description: l10n.web3ArtistStudioP4Description,
          icon: KubusGlyph.chart,
          gradientColors: _g(KubusAccentGradients.violet),
          features: [
            l10n.web3ArtistStudioP4Feature1,
            l10n.web3ArtistStudioP4Feature2,
            l10n.web3ArtistStudioP4Feature3,
            l10n.web3ArtistStudioP4Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3ArtistStudioP5Title,
          description: l10n.web3ArtistStudioP5Description,
          icon: KubusGlyph.edit,
          gradientColors: _g(KubusAccentGradients.sunset),
          features: [
            l10n.web3ArtistStudioP5Feature1,
            l10n.web3ArtistStudioP5Feature2,
            l10n.web3ArtistStudioP5Feature3,
            l10n.web3ArtistStudioP5Feature4,
          ],
        ),
      ];
}

class MarketplaceOnboardingData {
  static const String featureKey = 'Marketplace';

  static String featureTitle(AppLocalizations l10n) =>
      l10n.web3FeatureMarketplaceTitle;

  static List<OnboardingPage> pages(AppLocalizations l10n) => [
        OnboardingPage(
          title: l10n.web3MarketplaceP1Title,
          description: l10n.web3MarketplaceP1Description,
          icon: KubusGlyph.shop,
          gradientColors: _g(KubusAccentGradients.indigo),
          features: [
            l10n.web3MarketplaceP1Feature1,
            l10n.web3MarketplaceP1Feature2,
            l10n.web3MarketplaceP1Feature3,
            l10n.web3MarketplaceP1Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3MarketplaceP2Title,
          description: l10n.web3MarketplaceP2Description,
          icon: KubusGlyph.compass,
          gradientColors: _g(KubusAccentGradients.cyanBlue),
          features: [
            l10n.web3MarketplaceP2Feature1,
            l10n.web3MarketplaceP2Feature2,
            l10n.web3MarketplaceP2Feature3,
            l10n.web3MarketplaceP2Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3MarketplaceP3Title,
          description: l10n.web3MarketplaceP3Description,
          icon: KubusGlyph.tag,
          gradientColors: _g(KubusAccentGradients.emerald),
          features: [
            l10n.web3MarketplaceP3Feature1,
            l10n.web3MarketplaceP3Feature2,
            l10n.web3MarketplaceP3Feature3,
            l10n.web3MarketplaceP3Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3MarketplaceP4Title,
          description: l10n.web3MarketplaceP4Description,
          icon: KubusGlyph.shop,
          gradientColors: _g(KubusAccentGradients.sunset),
          features: [
            l10n.web3MarketplaceP4Feature1,
            l10n.web3MarketplaceP4Feature2,
            l10n.web3MarketplaceP4Feature3,
            l10n.web3MarketplaceP4Feature4,
          ],
        ),
      ];
}

class Web3FeaturesOnboardingData {
  static const String featureKey = 'Web3 Features';

  static String featureTitle(AppLocalizations l10n) =>
      l10n.web3FeatureWeb3Title;

  static List<OnboardingPage> pages(AppLocalizations l10n) => [
        OnboardingPage(
          title: l10n.web3FeaturesP1Title,
          description: l10n.web3FeaturesP1Description,
          icon: KubusGlyph.wallet,
          gradientColors: _g(KubusAccentGradients.indigo),
          features: [
            l10n.web3FeaturesP1Feature1,
            l10n.web3FeaturesP1Feature2,
            l10n.web3FeaturesP1Feature3,
            l10n.web3FeaturesP1Feature4,
          ],
        ),
        OnboardingPage(
          title: l10n.web3FeaturesP2Title,
          description: l10n.web3FeaturesP2Description,
          icon: KubusGlyph.shop,
          gradientColors: _g(KubusAccentGradients.sunset),
          features: [
            l10n.web3FeaturesP2Feature1,
            l10n.web3FeaturesP2Feature2,
            l10n.web3FeaturesP2Feature3,
            l10n.web3FeaturesP2Feature4,
            l10n.web3FeaturesP2Feature5,
          ],
        ),
        OnboardingPage(
          title: l10n.web3FeaturesP3Title,
          description: l10n.web3FeaturesP3Description,
          icon: KubusGlyph.studio,
          gradientColors: _g(KubusAccentGradients.gold),
          features: [
            l10n.web3FeaturesP3Feature1,
            l10n.web3FeaturesP3Feature2,
            l10n.web3FeaturesP3Feature3,
            l10n.web3FeaturesP3Feature4,
            l10n.web3FeaturesP3Feature5,
          ],
        ),
        OnboardingPage(
          title: l10n.web3FeaturesP4Title,
          description: l10n.web3FeaturesP4Description,
          icon: KubusGlyph.vote,
          gradientColors: _g(KubusAccentGradients.tealBlue),
          features: [
            l10n.web3FeaturesP4Feature1,
            l10n.web3FeaturesP4Feature2,
            l10n.web3FeaturesP4Feature3,
            l10n.web3FeaturesP4Feature4,
            l10n.web3FeaturesP4Feature5,
          ],
        ),
        OnboardingPage(
          title: l10n.web3FeaturesP5Title,
          description: l10n.web3FeaturesP5Description,
          icon: KubusGlyph.institution,
          gradientColors: _g(KubusAccentGradients.violet),
          features: [
            l10n.web3FeaturesP5Feature1,
            l10n.web3FeaturesP5Feature2,
            l10n.web3FeaturesP5Feature3,
            l10n.web3FeaturesP5Feature4,
            l10n.web3FeaturesP5Feature5,
          ],
        ),
        OnboardingPage(
          title: l10n.web3FeaturesP6Title,
          description: l10n.web3FeaturesP6Description,
          icon: KubusGlyph.token,
          gradientColors: _g(KubusAccentGradients.gold),
          features: [
            l10n.web3FeaturesP6Feature1,
            l10n.web3FeaturesP6Feature2,
            l10n.web3FeaturesP6Feature3,
            l10n.web3FeaturesP6Feature4,
            l10n.web3FeaturesP6Feature5,
          ],
        ),
      ];
}
