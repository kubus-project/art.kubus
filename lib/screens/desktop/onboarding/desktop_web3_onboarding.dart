import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:art_kubus/l10n/app_localizations.dart';
import '../../../utils/kubus_color_roles.dart';
import '../../onboarding/web3/web3_onboarding.dart' show Web3OnboardingPageBody;
import '../../../widgets/kubus_button.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../desktop_shell.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_stock_icon.dart';

/// Desktop-optimized Web3 feature onboarding
class DesktopWeb3OnboardingScreen extends StatefulWidget {
  final String featureKey;
  final String featureTitle;
  final List<Web3OnboardingPage> pages;
  final VoidCallback onComplete;

  const DesktopWeb3OnboardingScreen({
    super.key,
    required this.featureKey,
    required this.featureTitle,
    required this.pages,
    required this.onComplete,
  });

  @override
  State<DesktopWeb3OnboardingScreen> createState() =>
      _DesktopWeb3OnboardingScreenState();
}

class _DesktopWeb3OnboardingScreenState
    extends State<DesktopWeb3OnboardingScreen> with TickerProviderStateMixin {
  /// Breathing room above/below the centred page column, and the matching
  /// inset used by the sidebar so both columns share one optical centre.
  static const double _pageContentVerticalPadding = 32;

  late PageController _pageController;
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    ));

    _animationController.forward();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < widget.pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _animationController.reset();
      _animationController.forward();
    } else {
      _completeOnboarding();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _animationController.reset();
      _animationController.forward();
    }
  }

  void _skipOnboarding() {
    _completeOnboarding();
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('${widget.featureKey}_onboarding_completed', true);
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.of(context).size.width;

    final roles = KubusColorRoles.of(context);

    final contentWidth = screenWidth > DesktopBreakpoints.large
        ? 1400.0
        : screenWidth > DesktopBreakpoints.expanded
            ? 1100.0
            : 900.0;

    return ColoredBox(
      color: roles.ground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: KubusStockIcon(
              Icons.arrow_back,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            KubusFlatLink(
              onPressed: _skipOnboarding,
              label: l10n.commonSkip,
            ),
            const SizedBox(width: KubusSpace.s21),
          ],
        ),
        body: Padding(
          // The app bar is painted behind the body (extendBodyBehindAppBar), so
          // the area we centre within is the space below the back / Skip row.
          padding: EdgeInsets.only(
            top: kToolbarHeight + MediaQuery.paddingOf(context).top,
          ),
          child: Center(
            child: Container(
              width: contentWidth,
              constraints: const BoxConstraints(maxWidth: 1400),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Left side - Content
                  Expanded(
                    flex: 5,
                    child: PageView.builder(
                      controller: _pageController,
                      onPageChanged: (index) {
                        setState(() => _currentPage = index);
                        _animationController.reset();
                        _animationController.forward();
                      },
                      itemCount: widget.pages.length,
                      itemBuilder: (context, index) =>
                          _buildPageContent(widget.pages[index]),
                    ),
                  ),
                  const SizedBox(width: 40),
                  // Right side - Navigation & Actions
                  SizedBox(
                    width: 440,
                    child: _buildSidebar(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPageContent(Web3OnboardingPage page) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minHeight =
              constraints.maxHeight - _pageContentVerticalPadding * 2;
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 40,
              vertical: _pageContentVerticalPadding,
            ),
            child: ConstrainedBox(
              constraints:
                  BoxConstraints(minHeight: minHeight > 0 ? minHeight : 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Web3OnboardingPageBody(
                    icon: page.icon,
                    title: page.title,
                    description: page.description,
                    features: page.features,
                    large: true,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSidebar() {
    final l10n = AppLocalizations.of(context)!;
    final isLastPage = _currentPage == widget.pages.length - 1;
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);

    return Padding(
      // Symmetric vertical inset: an asymmetric one would visibly offset the
      // sidebar from the centre it now shares with the page column.
      padding: const EdgeInsets.only(
        right: KubusSpace.s34,
        top: _pageContentVerticalPadding,
        bottom: _pageContentVerticalPadding,
      ),
      // Now that the sidebar is vertically centred it is free-height, so a
      // long step list on a short window must scroll rather than overflow.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The flow name heads the step list only when no step
            // already carries it; otherwise the first step and the page
            // heading would say it a second and third time.
            if (!widget.pages.any((p) => p.title == widget.featureTitle)) ...[
              Text(widget.featureTitle, style: type.section),
              const SizedBox(height: KubusSpace.s21),
            ],
            ...widget.pages.asMap().entries.map((entry) {
              final index = entry.key;
              final page = entry.value;
              final isActive = index == _currentPage;

              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _pageController.animateToPage(
                      index,
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeInOutCubic,
                    );
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: KubusSpace.s8),
                    child: Row(
                      children: [
                        Container(
                          width: isActive ? KubusSpace.s21 : KubusSpace.s8,
                          height: KubusSpace.s8,
                          color: isActive ? colors.ink : colors.secondary,
                        ),
                        const SizedBox(width: KubusSpace.s13),
                        Expanded(
                          child: Text(
                            page.title,
                            style: isActive ? type.smallStrong : type.small,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(height: KubusSpace.s21),
            Text(
              l10n.commonStepOfTotal(_currentPage + 1, widget.pages.length),
              style: type.small,
            ),
            const SizedBox(height: KubusSpace.s21),
            KubusButton(
              form: true,
              onPressed: _nextPage,
              label: isLastPage ? l10n.commonGetStarted : l10n.commonContinue,
              isFullWidth: true,
            ),
            if (_currentPage > 0) ...[
              const SizedBox(height: KubusSpace.s8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: KubusFlatLink(
                  onPressed: _previousPage,
                  label: l10n.commonBack,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Onboarding page data model
class Web3OnboardingPage {
  final String title;
  final String description;
  final KubusGlyph icon;
  final List<Color> gradientColors;
  final List<String> features;

  const Web3OnboardingPage({
    required this.title,
    required this.description,
    required this.icon,
    required this.gradientColors,
    required this.features,
  });
}
