import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/page_address.dart';
import '../../../config/config.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../services/account_identity.dart';
import '../../../utils/kubus_badge_palette.dart';
import '../../../utils/kubus_family_tokens.dart';
import '../../../widgets/achievement/badge_board.dart';
import '../../../widgets/achievement/badge_cell.dart';
import '../../../widgets/achievement/badge_copy.dart';
import '../../../widgets/achievement/badge_detail.dart';
import '../../../widgets/achievement/badge_drawing.dart';
import '../../../widgets/common/kubus_square_title.dart';
import '../../../widgets/common/kubus_flat_link.dart';
import '../../../widgets/common/kubus_icon.dart';
import '../../../widgets/kubus_button.dart';
import '../../../widgets/navigation/kubus_island.dart';
import '../../../widgets/navigation/kubus_page.dart';
import '../../../widgets/navigation/kubus_place.dart';
import '../../../widgets/states/kubus_product_states.dart';
import '../../desktop/desktop_shell_scope.dart';

/// Badges: the series one under another, each badge its own drawing on a plinth
/// whose steps are the rarity, the newest one large at the head.
class AchievementsPage extends StatefulWidget
    with DesktopPageHead
    implements KubusIslandAware {
  const AchievementsPage({super.key});

  // The island's own square is this page's Back on a wide window.
  @override
  KubusPlace get desktopPlace => KubusPlace.profile;

  @override
  bool get ownsDesktopBack => true;

  @override
  bool get fillsWindow => false;

  /// The device record of the badges this account has already seen.
  static const String seenKey = 'badges_seen_v1';

  /// From this window width the series start at x 500, as drawn.
  static const double drawnDesktop = 1440;

  @override
  State<AchievementsPage> createState() => _AchievementsPageState();
}

class _AchievementsPageState extends State<AchievementsPage>
    with KubusPageAddress<AchievementsPage> {
  @override
  String get pageAddress => '/achievements';

  String _account = AccountIdentity.accountKey;
  SharedPreferences? _store;

  /// Null on the first visit of an account: nothing is new then.
  Set<String>? _seen;
  bool _seenLoaded = false;

  /// Badges still to be built in front of the reader, once.
  final Set<String> _arriving = <String>{};

  /// The badge opened in the desktop's left column.
  String? _open;
  String? _hopCode;
  int _hop = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSeen());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  Future<void> _refresh() =>
      context.read<TaskProvider>().refreshAchievementsForCurrentUser();

  Future<void> _loadSeen() async {
    final account = _account;
    final key = AccountIdentity.scopedKey(
      AchievementsPage.seenKey,
      accountKey: account,
    );
    if (key == null) return;
    final store = await SharedPreferences.getInstance();
    if (!mounted || account != _account) return;
    setState(() {
      _store = store;
      _seen = store.getStringList(key)?.toSet();
      _seenLoaded = true;
    });
  }

  /// A new account starts from nothing: nothing open, no record, no arrival.
  void _followAccount() {
    if (_account == AccountIdentity.accountKey) return;
    _account = AccountIdentity.accountKey;
    _store = null;
    _seen = null;
    _seenLoaded = false;
    _arriving.clear();
    _open = null;
    _hopCode = null;
    unawaited(_loadSeen());
  }

  /// Marks what has been earned since the last look. A new badge is remembered
  /// only once it has arrived in view.
  void _noticeNew(BadgeBoard board) {
    if (!_seenLoaded) return;
    final earned = {
      for (final badge in board.badges)
        if (badge.earned) badge.code,
    };
    final seen = _seen;
    if (seen == null) {
      _remember(earned);
    } else {
      _arriving.addAll(earned.difference(seen));
    }
  }

  void _arrived(String code) {
    if (_arriving.remove(code)) _remember({code});
  }

  void _remember(Set<String> codes) {
    _seen = {...?_seen, ...codes};
    final key = AccountIdentity.scopedKey(
      AchievementsPage.seenKey,
      accountKey: _account,
    );
    if (key != null) {
      unawaited(_store!.setStringList(key, _seen!.toList()));
    }
  }

  void _openBadge(String code) {
    setState(() {
      _hopCode = code;
      _hop++;
    });
    if (KubusGrid.of(context).isDesktop) {
      setState(() => _open = code);
      _announce(code);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BadgeDetailPage(code: code),
      ),
    );
  }

  /// The opened badge stands earlier in reading order than the cell pressed:
  /// it is said aloud.
  void _announce(String code) {
    final tasks = context.read<TaskProvider>();
    final badge = BadgeBoard.from(
      tasks.achievementDefinitions,
      tasks.achievementProgress,
    ).byCode(code);
    if (badge == null) return;
    final l10n = AppLocalizations.of(context)!;
    unawaited(SemanticsService.sendAnnouncement(
      View.of(context),
      badgeSpoken(l10n, badge, badgeName(l10n, badge)),
      Directionality.of(context),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tasks = context.watch<TaskProvider>();
    final profile = context.watch<ProfileProvider?>();
    final shell = DesktopShellScope.of(context);
    _followAccount();

    final status = tasks.achievementHydrationStatus;
    final known = tasks.hasBackendAchievementDefinitions;
    final signedOut = !known && profile != null && !profile.isSignedIn;
    final failed = !signedOut && status == AchievementHydrationStatus.failed;
    final board = known
        ? BadgeBoard.from(
            tasks.achievementDefinitions,
            tasks.achievementProgress,
          )
        : null;
    if (board != null && status == AchievementHydrationStatus.ready) {
      _noticeNew(board);
    }

    final media = MediaQuery.of(context);
    final grid = KubusGrid.of(context);
    final scale = media.textScaler.scale(15) / 15;
    // Too narrow or too large to share a line: the head is one column.
    final corner = !grid.isDesktop && scale <= 1.3 && media.size.width >= 360;
    final open = grid.isDesktop && _open != null ? board?.byCode(_open!) : null;
    final newest = board?.newest;
    final lead = newest ?? board?.start;

    Widget large(double room, double most) => _Lead(
          badge: lead!,
          unit: badgeUnitFor(lead, room, most),
          onTap: () => _openBadge(lead.code),
        );

    final side = <Widget>[];
    if (board != null && lead != null) {
      if (open != null) {
        side.addAll([
          BadgeDetail(
            key: ValueKey('badge_open_${open.code}'),
            badge: open,
            board: board,
            onOpen: _openBadge,
          ),
          const SizedBox(height: KubusSpace.s21),
          KubusFlatLink(
            key: const Key('badge_close'),
            label: l10n.commonClose,
            padding: EdgeInsets.zero,
            color: KubusFamilyColors.of(context).active,
            onPressed: () => setState(() => _open = null),
          ),
        ]);
      } else {
        if (grid.isDesktop) {
          side.addAll([
            Padding(
              padding: const EdgeInsets.only(left: KubusSpace.s21),
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    large(constraints.maxWidth, 42),
              ),
            ),
            const SizedBox(height: KubusSpace.s21),
            _Numerals(earned: board.earned, total: board.total),
            const SizedBox(height: KubusSpace.s13),
          ]);
        } else if (!corner) {
          side.addAll([
            LayoutBuilder(
              builder: (context, constraints) => Align(
                alignment: Alignment.centerRight,
                child: large(constraints.maxWidth, 31),
              ),
            ),
            const SizedBox(height: KubusSpace.s21),
            _Numerals(earned: board.earned, total: board.total),
            const SizedBox(height: KubusSpace.s21),
          ]);
        }
        side.add(_Newest(badge: newest, detailed: grid.isDesktop));
      }
      if (AppConfig.web3Enabled && tasks.totalKub8Earned.round() > 0) {
        side.addAll([
          const SizedBox(height: KubusSpace.s13),
          MergeSemantics(
            child: Text(
              '${l10n.achievementsStatKub8Earned}: '
              '${tasks.totalKub8Earned.round()}',
              style: badgeText(context, 15, 19, FontWeight.w400, muted: true),
            ),
          ),
        ]);
      }
      // The head ends before the first series begins.
      if (!grid.isDesktop) side.add(const SizedBox(height: KubusSpace.s34));
    }

    final drawnInset =
        grid.isDesktop && media.size.width >= AchievementsPage.drawnDesktop
            ? math.max(0.0, 500 - grid.readingX)
            : 0.0;

    final series = <Widget>[
      if (signedOut) const _SignedOut(),
      if (failed) ...[
        KubusStateView(
          kind: KubusFailureKind.network,
          title: l10n.badgesLoadFailed,
          onRetry: _refresh,
          compact: true,
        ),
        const SizedBox(height: KubusSpace.s21),
      ],
      if (board == null && !failed && !signedOut)
        const KubusSectionLoading(rows: 4, rowHeight: 89),
      if (board != null) _series(board),
    ];
    // A tablet has one column: the series stand on the head's two edges, not
    // at the reading third of the page.
    final tablet = !grid.isDesktop && !grid.isPhone;

    return KubusPage(
      title: l10n.badgesTitle,
      place: KubusPlace.profile,
      onBack: shell?.popScreen,
      onRefresh: _refresh,
      holdSide: true,
      underHighEnd: corner && board != null && lead != null
          ? _CornerHead(
              numerals: _Numerals(earned: board.earned, total: board.total),
              drawing: (room) => large(room, 31),
            )
          : null,
      side: [...side, if (tablet) ...series],
      slivers: [
        if (!tablet)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(left: drawnInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: series,
              ),
            ),
          ),
      ],
    );
  }

  Widget _series(BadgeBoard board) => LayoutBuilder(
        builder: (context, constraints) {
          final grid = KubusGrid.of(context);
          final width = constraints.maxWidth;
          // Seven across on desktop keeps a little air between two long names.
          final gap = grid.isDesktop ? KubusSpace.s8 : KubusSpace.s13;
          // A series of four stands in one row from the tablet up.
          final fit = badgeGridFit(
            context,
            badges: board.badges,
            width: width,
            most: grid.isDesktop
                ? 7
                : grid.isPhone
                    ? 3
                    : 4,
            unit: grid.isDesktop ? 16 : 14.4,
            gap: gap,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, series) in board.series.indexed)
                _SeriesSection(
                  series: series,
                  first: index == 0,
                  ruled: grid.isDesktop,
                  child: BadgeGrid(
                    badges: series.badges,
                    columns: fit.columns,
                    unit: fit.unit,
                    gap: gap,
                    minDrawingHeight:
                        grid.isDesktop ? (124 * fit.unit / 16) : 0,
                    cell: (badge, height) => BadgeCell(
                      badge: badge,
                      unit: fit.unit,
                      drawingHeight: height,
                      selected: grid.isDesktop && _open == badge.code,
                      arriving: _arriving.contains(badge.code),
                      onArrived: () => _arrived(badge.code),
                      hop: _hopCode == badge.code ? _hop : 0,
                      onTap: () => _openBadge(badge.code),
                    ),
                  ),
                ),
              const SizedBox(height: KubusSpace.s21),
            ],
          );
        },
      );
}

/// The name of a series with its square, the number earned, and its badges.
class _SeriesSection extends StatelessWidget {
  const _SeriesSection({
    required this.series,
    required this.child,
    required this.first,
    required this.ruled,
  });

  final BadgeSeries series;
  final Widget child;
  final bool first;

  /// The desktop separates the series with a rule.
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final name = badgeSeriesName(l10n, series.category);
    final count = l10n.badgesOnTheWay(
      badgeNumber(l10n, series.earned),
      badgeNumber(l10n, series.badges.length),
    );
    return Padding(
      key: Key('badge_series_${series.category}'),
      padding: EdgeInsets.only(
        top: first
            ? 0
            : ruled
                ? KubusSpace.s21
                : KubusSpace.s34,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: ruled ? Border(top: BorderSide(color: colors.offset)) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ruled) const SizedBox(height: KubusSpace.s13),
            Semantics(
              header: true,
              label: '$name, $count',
              excludeSemantics: true,
              child: Row(
                children: [
                  ColoredBox(
                    color:
                        KubusBadgePalette.series(series.category, dark: dark),
                    child: const SizedBox.square(dimension: KubusSpace.s13),
                  ),
                  const SizedBox(width: KubusSpace.s8),
                  // With large text the number takes the next line.
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: KubusSpace.s8,
                      children: [
                        Text(
                          name,
                          style: badgeText(context, 21, 26, FontWeight.w800),
                        ),
                        Text(
                          count,
                          style: badgeText(context, 17, 21, FontWeight.w400,
                              muted: true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KubusSpace.s13),
            child,
          ],
        ),
      ),
    );
  }
}

/// The newest badge drawn large; pressing it opens it. To a screen reader the
/// badge is named once, in its series, and by the line that calls it newest.
class _Lead extends StatelessWidget {
  const _Lead({required this.badge, required this.unit, required this.onTap});

  final AchievementBadge badge;
  final double unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
        key: const Key('badges_lead'),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onTap,
          child: BadgeDrawing(
            code: badge.code,
            category: badge.category,
            steps: badge.steps,
            unit: unit,
            earned: badge.earned,
          ),
        ),
      );
}

/// The number of badges at the low end of the word, the newest badge under its
/// high end.
class _CornerHead extends StatelessWidget {
  const _CornerHead({required this.numerals, required this.drawing});

  final Widget numerals;
  final Widget Function(double room) drawing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          // The word's corner starts 144 px in (or at its middle); the
          // numerals stand in the free room to the left of it.
          final grid = KubusGrid.of(context);
          final content = grid.width - 2 * grid.gutter;
          final inset = math.min(content / 2, KubusSpace.s144);
          // The word climbs away from the numerals: its low end, over them,
          // hangs deeper than this corner starts. They keep 13 px under it.
          final ramp = KubusSquareTitle.rampOf(
            context,
            AppLocalizations.of(context)!.badgesTitle,
            slant: KubusSlant.rising,
            room: content,
          );
          final under = ramp == null
              ? 0.0
              : math.max(
                  0.0,
                  ramp.bottomAt(0) - ramp.bottomAt(inset) - KubusSpace.s8,
                );
          return Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s8),
            // Numerals and drawing share their foot; where the drawing is low,
            // the numerals set the height.
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomLeft,
              children: [
                SizedBox(
                  width: constraints.maxWidth,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: drawing(constraints.maxWidth),
                  ),
                ),
                Transform.translate(
                  offset: Offset(-inset, 0),
                  child: Padding(
                    padding: EdgeInsets.only(top: under),
                    child: SizedBox(
                      width: inset - KubusSpace.s13,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        heightFactor: 1,
                        child: numerals,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _Numerals extends StatelessWidget {
  const _Numerals({required this.earned, required this.total});

  final int earned;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            badgeNumber(l10n, earned),
            key: const Key('badges_earned'),
            style: badgeText(context, 55, 55, FontWeight.w800),
          ),
          Text(
            l10n.badgesOfTotal(total),
            key: const Key('badges_total'),
            style: badgeText(context, 17, 21, FontWeight.w400, muted: true),
          ),
        ],
      ),
    );
  }
}

/// "Newest: Scout 18 Dec", or "Start here" while nothing is earned.
class _Newest extends StatelessWidget {
  const _Newest({required this.badge, required this.detailed});

  final AchievementBadge? badge;

  /// The desktop says what the badge is for before the date.
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final strong = badgeText(context, 17, 21, FontWeight.w800);
    final muted = badgeText(context, 17, 21, FontWeight.w400, muted: true);
    final newest = badge;
    if (newest == null) return Text(l10n.badgesStartHere, style: strong);
    final at = newest.earnedAt;
    final date = at == null ? null : badgeDate(l10n, at);
    final words = l10n.badgesNewest(badgeName(l10n, newest));
    final after = [
      if (detailed)
        badgeEarnedSentence(
                l10n, newest.code, newest.needed, newest.definition.description)
            .replaceAll(RegExp(r'\.$'), ''),
      // A date never breaks between its day and its month.
      if (date != null) date.replaceAll(' ', '\u00a0'),
    ].where((s) => s.isNotEmpty).join(', ');
    return MergeSemantics(
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: words, style: strong),
          if (after.isNotEmpty)
            TextSpan(text: '${detailed ? '\n' : ' '}$after', style: muted),
        ]),
        key: const Key('badges_newest'),
      ),
    );
  }
}

class _SignedOut extends StatelessWidget {
  const _SignedOut();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.badgesSignedOutTitle,
          style: badgeText(context, 17, 21, FontWeight.w800),
        ),
        const SizedBox(height: KubusSpace.s8),
        Text(
          l10n.badgesSignedOutBody,
          style: badgeText(context, 15, 19, FontWeight.w400, muted: true),
        ),
        const SizedBox(height: KubusSpace.s21),
        KubusButton(
          label: l10n.commonSignIn,
          form: true,
          onPressed: () => Navigator.of(context).pushNamed('/sign-in'),
        ),
      ],
    );
  }
}

/// One badge on its own screen (phone and tablet).
class BadgeDetailPage extends StatefulWidget {
  const BadgeDetailPage({super.key, required this.code});

  final String code;

  @override
  State<BadgeDetailPage> createState() => _BadgeDetailPageState();
}

class _BadgeDetailPageState extends State<BadgeDetailPage> {
  late String _code = widget.code;
  final String _account = AccountIdentity.accountKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = KubusFamilyColors.of(context);
    final grid = KubusGrid.of(context);
    final tasks = context.watch<TaskProvider>();
    final board = BadgeBoard.from(
      tasks.hasBackendAchievementDefinitions
          ? tasks.achievementDefinitions
          : const [],
      tasks.achievementProgress,
    );
    // Another account's badge is not this one's.
    final badge =
        _account == AccountIdentity.accountKey ? board.byCode(_code) : null;
    return Scaffold(
      backgroundColor: colors.ground,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              // Another badge of the series starts from its top.
              key: ValueKey(_code),
              padding: EdgeInsets.fromLTRB(
                  grid.gutter, KubusSpace.s21, grid.gutter, KubusSpace.s55),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: IconButton(
                    key: const Key('page_back'),
                    tooltip: l10n.commonBack,
                    padding: EdgeInsets.zero,
                    alignment: AlignmentDirectional.centerStart,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: KubusIcon(KubusGlyph.back, color: colors.ink),
                  ),
                ),
                const SizedBox(height: KubusSpace.s21),
                if (badge != null)
                  BadgeDetail(
                    key: ValueKey('badge_open_${badge.code}'),
                    badge: badge,
                    board: board,
                    centred: true,
                    onOpen: (code) => setState(() => _code = code),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
