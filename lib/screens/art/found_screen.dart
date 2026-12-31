import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/config.dart';
import '../../features/web3/web3_entry_gate.dart';
import '../../l10n/app_localizations.dart';
import '../../models/artwork.dart';
import '../../providers/attendance_provider.dart';
import '../../providers/profile_provider.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/artwork_media_resolver.dart';
import '../../utils/family_picture_variant.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../widgets/achievement/badge_copy.dart';
import '../../widgets/achievement/badge_drawing.dart';
import '../../widgets/achievement/badge_models.dart';
import '../../widgets/common/found_work_cube.dart';
import '../../widgets/common/kubus_cached_image.dart';
import '../../widgets/common/kubus_family_brand.dart';
import '../../widgets/common/kubus_square_title.dart';
import '../../widgets/navigation/kubus_island.dart';
import '../../widgets/navigation/kubus_page.dart';
import '../../widgets/navigation/kubus_place.dart';
import '../desktop/desktop_shell_scope.dart';
import '../../utils/kubus_date_format.dart';

/// The badges of the Found series and the finds each one asks for.
const Set<String> _foundSeries = {
  'first_discovery',
  'good_eye',
  'art_explorer',
  'art_master',
  'art_legend',
  'art_museum',
};

/// The reward lines of a confirmed visit. A store build has none.
({List<String> lines, Uri? claim}) visitRewards(
  AttendanceConfirmDto result,
  AppLocalizations l10n,
) {
  if (!AppConfig.web3Enabled) return (lines: const <String>[], claim: null);
  final raw = result.kub8?['awardedAmount'] ?? result.kub8?['awarded_amount'];
  final awarded = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
  final poap = result.poap;
  final status = (poap?['status'] ?? '').toString().trim();
  // Only what somebody can act on or already has; a record that is over or
  // has not begun is no reward.
  final recorded = switch (status) {
    'claimable' => l10n.exhibitionDetailPoapNotClaimedStatus,
    'claimed' => l10n.exhibitionDetailPoapClaimedStatus,
    _ => null,
  };
  final claim = Uri.tryParse(
      (poap?['claimUrl'] ?? poap?['claim_url'] ?? '').toString().trim());
  return (
    lines: [
      if (awarded != null && awarded > 0)
        l10n.exhibitionDetailAttendanceRewardPending(
            awarded.toStringAsFixed(awarded % 1 == 0 ? 0 : 1)),
      if (recorded != null) '${l10n.exhibitionDetailPoapTitle}: $recorded',
    ],
    claim: claim != null &&
            claim.host.isNotEmpty &&
            (claim.scheme == 'https' || claim.scheme == 'http')
        ? claim
        : null,
  );
}

/// A badge the confirm answer says it has just given.
class FoundBadge {
  const FoundBadge({
    required this.code,
    required this.title,
    required this.description,
    required this.rarity,
    this.required,
  });

  final String code;
  final String title;
  final String description;
  final String rarity;

  /// How many finds the badge asks for, when the answer says so.
  final int? required;
}

/// What the Found page shows. Every figure and badge is the server's.
class FoundFind {
  const FoundFind({
    required this.artwork,
    required this.at,
    required this.result,
    this.count,
    this.badge,
  });

  factory FoundFind.from(
    AttendanceConfirmDto result, {
    required Artwork artwork,
    required DateTime at,
  }) {
    int? number(Object? value) =>
        value is num ? value.toInt() : int.tryParse('${value ?? ''}');
    final required = <String, int>{};
    var count = 0;
    for (final row in result.achievementProgress) {
      final code = '${row['achievementCode'] ?? ''}';
      final needed = number(row['requiredCount']);
      if (needed != null) required[code] = needed;
      if (_foundSeries.contains(code)) {
        count = math.max(count, number(row['currentProgress']) ?? 0);
      }
    }
    // The server lists only what this confirm unlocked. With several, the
    // highest step speaks.
    FoundBadge? badge;
    for (final item in result.achievementsUnlocked.whereType<Map>()) {
      final code = '${item['id'] ?? item['type'] ?? ''}'.trim();
      if (code.isEmpty) continue;
      final next = FoundBadge(
        code: code,
        title: '${item['title'] ?? ''}',
        description: '${item['description'] ?? ''}',
        rarity: '${item['rarity'] ?? ''}',
        required: required[code],
      );
      if (!Web3EntryGate.canShowAchievement(code,
          category: 'discovery',
          title: next.title,
          description: next.description)) {
        continue;
      }
      if (badge == null || (next.required ?? 0) > (badge.required ?? 0)) {
        badge = next;
      }
    }
    return FoundFind(
      artwork: artwork,
      at: at,
      result: result,
      count: count > 0 ? count : null,
      badge: badge,
    );
  }

  final Artwork artwork;
  final DateTime at;
  final AttendanceConfirmDto result;
  final int? count;
  final FoundBadge? badge;
}

/// "Found.": opened once, after a confirm that added a work to the reader's
/// finds.
class FoundScreen extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const FoundScreen({
    super.key,
    required this.find,
    this.openedFromMap = false,
    this.onReturningToWork,
    this.onClosed,
  });

  final FoundFind find;
  final bool openedFromMap;

  /// Called before returning to the artwork page.
  final ValueChanged<BuildContext>? onReturningToWork;

  /// The page has gone, however it was left.
  final ValueChanged<BuildContext>? onClosed;

  // On a wide window the rail's square is the only Back.
  @override
  bool get ownsDesktopBack => true;

  @override
  State<FoundScreen> createState() => _FoundScreenState();
}

class _FoundScreenState extends State<FoundScreen>
    with SingleTickerProviderStateMixin {
  /// The cube settles by 600 ms, then the stop blinks once.
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 744),
  );
  static const double _settled = 600 / 744;

  final _heading = FocusNode(debugLabel: 'found-heading');
  late final (bool, String?) _account = _accountOf(
    context.read<ProfileProvider>(),
  );
  DesktopPagePresentation? _desktopPresentation;
  VoidCallback? _removeDesktopBackIntercept;
  bool _returningToWork = false;
  bool _started = false, _closing = false;

  static (bool, String?) _accountOf(ProfileProvider profile) => (
        profile.isSignedIn,
        profile.currentUser?.accountId ?? profile.currentUser?.id,
      );

  @override
  void initState() {
    super.initState();
    _account;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _heading.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final presentation = DesktopPagePresentation.maybeOf(context);
    if (!identical(presentation, _desktopPresentation)) {
      _removeDesktopBackIntercept?.call();
      _desktopPresentation = presentation;
      _removeDesktopBackIntercept = presentation?.interceptBack(() {
        _prepareReturnToWork();
        return false;
      });
    }
    final still = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (still) {
      _motion.value = 1;
    } else if (!_started) {
      _motion.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _removeDesktopBackIntercept?.call();
    _motion.dispose();
    _heading.dispose();
    widget.onClosed?.call(context);
    super.dispose();
  }

  void _prepareReturnToWork() {
    if (_returningToWork) return;
    _returningToWork = true;
    widget.onReturningToWork?.call(context);
  }

  void _leave({bool toMap = false}) {
    if (!toMap) _prepareReturnToWork();
    final shell = DesktopShellScope.of(context);
    if (shell != null) {
      shell.popScreen();
      if (toMap) shell.popScreen();
      return;
    }
    final navigator = Navigator.of(context);
    navigator.pop();
    if (toMap) navigator.pop();
  }

  /// The page belongs to the account that made the find.
  void _closeForAccountChange() {
    if (_closing) return;
    _closing = true;
    final shell = DesktopShellScope.of(context);
    final identity = shell?.currentScreenIdentity;
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (shell != null) {
        if (identity == null || shell.removeScreen?.call(identity) != true) {
          shell.popScreen();
        }
      } else if (route != null && route.isActive) {
        navigator.removeRoute(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_accountOf(context.watch<ProfileProvider>()) != _account) {
      _closeForAccountChange();
      return ColoredBox(color: KubusFamilyColors.of(context).ground);
    }
    final shell = DesktopShellScope.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => _leave(),
      },
      child: LayoutBuilder(
        builder: (context, box) => AnimatedBuilder(
          animation: _motion,
          builder: (context, _) => _page(context, box.maxWidth, shell),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, double width, DesktopShellScope? shell) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final find = widget.find;
    final rail = KubusIslandScope.maybeOf(context)?.uprightInset ?? 0;
    final wide = KubusGrid.forWidth(width).isDesktop;
    final grid = KubusGrid.forWidth(width - (wide ? 0 : rail));
    final edge = wide ? 134.0 : 111.0;

    // The cube tucks in under the falling word: its top corner keeps one gap
    // to the ink above it.
    final ramp = KubusSquareTitle.rampOf(
      context,
      l10n.foundTitle,
      slant: KubusSlant.falling,
      room: wide ? grid.titleWidth - grid.gap : grid.width - 2 * grid.gutter,
    );
    final apex = FoundWorkCube.sizeFor(edge).width / 2;
    final titleGap = ramp == null
        ? KubusSpace.s34
        : ramp.bottomAt(apex) + KubusSpace.s21 - ramp.lowest;

    final count = find.count;
    // At large text the count stands under the cube, clear of the word.
    final countAbove = MediaQuery.textScalerOf(context).scale(10) <= 13;
    final counted =
        count == null ? null : _count(context, l10n, count, end: !wide);
    final cube = Transform.translate(
      offset: Offset(
        0,
        -KubusSpace.s34 *
            (1 -
                Curves.easeOutCubic
                    .transform((_motion.value / _settled).clamp(0.0, 1.0))),
      ),
      child: FoundWorkCube(
        key: const Key('found-cube'),
        edge: edge,
        picture: _picture(context),
      ),
    );
    final blink = _motion.value > _settled && _motion.value < 1;

    return KubusPage(
      key: const Key('found-page'),
      title: l10n.foundTitle,
      place: KubusPlace.map,
      slant: KubusSlant.falling,
      contentGap: titleGap,
      titleFocusNode: _heading,
      familyHandle: false,
      stopColor: blink ? colors.ground : null,
      onBack: shell == null ? null : () => _leave(),
      actions: !wide && countAbove && counted != null
          ? Padding(
              padding: const EdgeInsets.only(top: KubusSpace.s13),
              child: counted,
            )
          : null,
      side: [if (wide) cube],
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide)
                // The count at the column's top, the title level with the
                // word's baseline.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: ramp == null
                        ? 0
                        : ramp.overshoot +
                            ramp.bottomAt(apex) +
                            KubusSpace.s21 +
                            KubusSpace.s55 +
                            KubusSpace.s21,
                  ),
                  child: Align(
                    alignment: Alignment.topLeft,
                    heightFactor: 1,
                    child: counted ?? const SizedBox.shrink(),
                  ),
                )
              else ...[
                cube,
                if (!countAbove && counted != null) ...[
                  const SizedBox(height: KubusSpace.s21),
                  _count(context, l10n, count!, end: false),
                ],
                const SizedBox(height: KubusSpace.s21),
              ],
              ..._words(context, l10n, wide: wide),
            ],
          ),
        ),
      ],
    );
  }

  /// As drawn: the button's own words, underlined; the theme gives the blue.
  /// No side padding, so the gap to the button is the drawn one.
  ButtonStyle _linkStyle(BuildContext context) => TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(44, 48),
        alignment: AlignmentDirectional.centerStart,
        textStyle: KubusFamilyType.of(context)
            .control
            .copyWith(decoration: TextDecoration.underline),
      );

  TextStyle _line(BuildContext context) =>
      KubusFamilyType.of(context).body.copyWith(height: 21 / 17);

  Widget _count(
    BuildContext context,
    AppLocalizations l10n,
    int count, {
    required bool end,
  }) {
    final colors = KubusFamilyColors.of(context);
    return MergeSemantics(
      key: const Key('found-count'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            badgeNumber(l10n, count),
            style: KubusFamilyType.of(context)
                .numeralLarge
                .copyWith(fontSize: 55, height: 1),
          ),
          Text(l10n.foundCount(count),
              style: _line(context).copyWith(color: colors.secondary)),
        ],
      ),
    );
  }

  Widget _picture(BuildContext context) {
    final artwork = widget.find.artwork;
    final theme = Theme.of(context).brightness.name;
    final drawing = LayoutBuilder(
      // The family's 4:5 drawing, covering the square face from its middle.
      builder: (context, box) => OverflowBox(
        maxWidth: box.maxWidth * 1.6,
        maxHeight: box.maxWidth * 2,
        child: SvgPicture.asset(
          'assets/programme_covers/artwork-'
          '${familyPictureVariant(artwork.id)}-gallery-$theme.svg',
          width: box.maxWidth * 1.6,
          height: box.maxWidth * 2,
          excludeFromSemantics: true,
        ),
      ),
    );
    final url = artwork.canUsePublicMedia
        ? ArtworkMediaResolver.resolveCover(artwork: artwork)
        : null;
    if (url == null || url.isEmpty) return drawing;
    return KubusCachedImage(
      imageUrl: url,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => drawing,
    );
  }

  List<Widget> _words(
    BuildContext context,
    AppLocalizations l10n, {
    required bool wide,
  }) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final find = widget.find;
    final line = _line(context);
    final secondary = line.copyWith(color: colors.secondary);
    final date = KubusDateFormat.dMMMM(l10n.localeName).format(find.at);
    final rewards = visitRewards(find.result, l10n);
    final badge = find.badge;
    return [
      KubusFamilyBrandText(find.artwork.title, style: type.heading),
      SizedBox(height: wide ? KubusSpace.s8 : 3),
      Text(find.artwork.recordedArtist ?? l10n.commonUnknownArtist,
          style: line),
      const SizedBox(height: 3),
      Semantics(
        liveRegion: true,
        child: Text(l10n.foundRecorded(date), style: secondary),
      ),
      if (badge != null) ...[
        SizedBox(height: wide ? KubusSpace.s34 : KubusSpace.s21),
        _badge(context, l10n, badge, wide: wide),
      ],
      if (rewards.lines.isNotEmpty || rewards.claim != null) ...[
        const SizedBox(height: KubusSpace.s21),
        for (final reward in rewards.lines) Text(reward, style: line),
        if (rewards.claim case final claim?)
          TextButton(
            key: const Key('found-claim'),
            style: _linkStyle(context),
            onPressed: () => unawaited(
                launchUrl(claim, mode: LaunchMode.externalApplication)),
            child: Text(l10n.exhibitionDetailPoapClaimAction),
          ),
      ],
      SizedBox(
        height: wide
            ? KubusSpace.s34
            : badge != null
                ? KubusSpace.s21
                : KubusSpace.s55,
      ),
      Wrap(
        spacing: KubusSpace.s21,
        runSpacing: KubusSpace.s13,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.ink,
              foregroundColor: colors.ground,
              textStyle: type.control,
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(
                  horizontal: KubusSpace.s21, vertical: KubusSpace.s8),
            ),
            onPressed: _leave,
            child: Text(l10n.foundBackToWork),
          ),
          if (widget.openedFromMap)
            TextButton(
              style: _linkStyle(context),
              onPressed: () => _leave(toMap: true),
              child: Text(l10n.foundBackToMap),
            ),
        ],
      ),
    ];
  }

  Widget _badge(
    BuildContext context,
    AppLocalizations l10n,
    FoundBadge badge, {
    required bool wide,
  }) {
    final line = _line(context);
    final needed = badge.required;
    final title = badgeTitle(l10n, badge.code, badge.title);
    // "Your fifth find" only when this find is the fifth: a step can also be
    // given late, to someone who is already past it.
    final step = needed != null &&
            needed == widget.find.count &&
            const {1, 5, 10, 50, 100, 1000}.contains(needed)
        ? l10n.foundStep('s$needed')
        : needed != null
            ? badgeEarnedSentence(l10n, badge.code, needed, badge.description)
            : badge.description;
    return MergeSemantics(
      key: const Key('found-badge'),
      child: Row(
        children: [
          BadgeDrawing(
            code: badge.code,
            category: 'discovery',
            steps: badgeSteps(badge.rarity),
            unit: wide ? 24 : 19,
            earned: true,
          ),
          const SizedBox(width: KubusSpace.s21),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.foundNewBadge,
                    style: line.copyWith(
                        color: KubusFamilyColors.of(context).secondary)),
                // The drawing shows the rarity; aloud it follows the name.
                KubusFamilyBrandText(
                  title,
                  semanticsLabel: '$title, '
                      '${badgeRarityName(l10n, badgeSteps(badge.rarity))}',
                  style: line.copyWith(fontWeight: FontWeight.w800),
                ),
                if (step.isNotEmpty) Text(step, style: line),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
