import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/design_tokens.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/profile_handle.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_offset_block.dart';
import '../navigation/kubus_island.dart';
import '../navigation/kubus_rail_ground.dart';
import '../common/kubus_square_button.dart';
import '../common/kubus_square_title.dart';
import 'profile_facts.dart' show ProfileJoinedDateLabel;
import 'profile_opening_geometry.dart';
import 'profile_portrait_photo_visibility.dart';

/// A slanted word that is exactly as wide as its drawing, so other content can
/// stand beside it.
class ProfileSlantedWord extends StatelessWidget {
  const ProfileSlantedWord(
    this.word, {
    super.key,
    required this.room,
    this.square = 8,
    this.headingLevel = 2,
  });

  final String word;

  /// The width it may take. The squares shrink before the word would leave it.
  final double room;
  final double square;
  final int headingLevel;

  static double widthOf(
    BuildContext context,
    String word, {
    required double room,
    double square = 8,
  }) {
    final ramp = KubusSquareTitle.rampOf(
      context,
      word,
      slant: KubusSlant.falling,
      room: room,
      square: square,
    );
    return ramp == null ? room : math.min(room, ramp.width.ceilToDouble());
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: widthOf(context, word, room: room, square: square),
        child: KubusSquareTitle(
          title: word,
          slant: KubusSlant.falling,
          headingLevel: headingLevel,
          square: square,
          contentGap: 0,
        ),
      );
}

/// The shared R76 opening for all owner and visitor profile pages.
///
/// Callers provide only the data and actions they are allowed to show. The
/// cover, the portrait looking over its edge, the title word, the person column
/// and the composition without a cover are laid out here, so all four pages use
/// the same picture coordinates.
class ProfileOpening extends StatefulWidget {
  const ProfileOpening({
    super.key,
    required this.desktop,
    required this.coverImageUrl,
    required this.portraitBuilder,
    required this.identity,
    this.actions,
    required this.bio,
    required this.figures,
    this.word,
    this.tools,
    this.back,
    this.addCover,
    this.figuresKey,
    this.below,
  });

  final bool desktop;
  final String? coverImageUrl;

  /// The portrait at [side]; [onCover] is true where it looks over the cover
  /// and needs its own paper around it.
  final Widget Function(double side, {required bool onCover}) portraitBuilder;
  final ProfileOpeningIdentity identity;

  /// Null on a page without any: its gap goes with it.
  final Widget? actions;
  final Widget bio;
  final Widget figures;

  /// The page's slanted title. Only the owner's page has one ("You."); a
  /// visitor reads the person's name.
  final String? word;

  /// Share, invite and the like, at the right. [onCover] asks for squares that
  /// stay readable on a photograph.
  final Widget? Function({required bool onCover})? tools;
  final Widget? Function({required bool onCover})? back;

  /// The owner's way to a first cover.
  final Widget? addCover;
  final Key? figuresKey;

  /// Desktop: what follows the opening. It starts [overhang] below the lower
  /// edge of the portrait's half that stands under the cover, so a word in the
  /// left column clears it while pictures start at the common line.
  final Widget Function(BuildContext context, double overhang)? below;

  @override
  State<ProfileOpening> createState() => _ProfileOpeningState();
}

class _ProfileOpeningState extends State<ProfileOpening> {
  double _coverRatio = ProfileOpeningGeometry.widestRatio;
  bool _coverFailed = false;

  /// Controls stand on offset plates only once a photograph is under them.
  bool _coverLoaded = false;

  String? get _coverUrl {
    final value = widget.coverImageUrl?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool get _hasCover => _coverUrl != null && !_coverFailed;

  @override
  void didUpdateWidget(covariant ProfileOpening oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverImageUrl != widget.coverImageUrl) {
      _coverRatio = ProfileOpeningGeometry.widestRatio;
      _coverFailed = false;
      _coverLoaded = false;
    }
  }

  bool get _onPhotograph => _hasCover && _coverLoaded;

  void _reportDimensions(Size size) {
    if (!size.width.isFinite || !size.height.isFinite || size.height <= 0) {
      return;
    }
    final ratio = size.width / size.height;
    final normalized = ratio
        .clamp(
          ProfileOpeningGeometry.narrowestRatio,
          ProfileOpeningGeometry.widestRatio,
        )
        .toDouble();
    if (_coverLoaded && (normalized - _coverRatio).abs() < 0.001) return;
    setState(() {
      _coverLoaded = true;
      _coverRatio = normalized;
    });
  }

  void _failCover() {
    if (_coverFailed || !mounted) return;
    setState(() => _coverFailed = true);
  }

  void _reportPortraitPhoto(bool photoOnShow) {
    if (_portraitPhotoOnShow == photoOnShow) return;
    setState(() => _portraitPhotoOnShow = photoOnShow);
  }

  bool _portraitPhotoOnShow = false;

  @override
  Widget build(BuildContext context) => widget.desktop
      ? _desktop(context)
      : ProfilePortraitPhotoVisibility(
          photoOnShow: _portraitPhotoOnShow,
          onChanged: _reportPortraitPhoto,
          child: _phone(context),
        );

  Widget _cover(double width, double height) {
    final url = _coverUrl;
    if (!_hasCover || url == null) return const SizedBox.shrink();
    return KubusRailPicture(
        child: SizedBox(
      key: const ValueKey<String>('profile-opening-cover'),
      width: width,
      height: height,
      child: ClipRect(
        child: KubusCachedImage(
          key: ValueKey<String>('profile-opening-cover-image:$url'),
          imageUrl: url,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          decodeToDisplaySize: true,
          placeholderBuilder: (_) => const SizedBox.expand(),
          errorBuilder: (_, __, ___) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _failCover());
            return const SizedBox.expand();
          },
          onImageDimensions: _reportDimensions,
        ),
      ),
    ));
  }

  Widget _figures() => KeyedSubtree(
        key: widget.figuresKey,
        child: KeyedSubtree(
          key: const ValueKey<String>('profile-opening-figures'),
          child: widget.figures,
        ),
      );

  List<Widget> _actionsAfter(double gap) => [
        if (widget.actions case final actions?) ...[
          SizedBox(height: gap),
          KeyedSubtree(
            key: const ValueKey<String>('profile-opening-actions'),
            child: actions,
          ),
        ],
      ];

  /// From a phone's large portrait to the end of the two actions: the gap, a
  /// name on one line, its two lines and the buttons.
  static const double _underPortrait = 34 + 41 + 8 + 46 + 21 + 55;

  /// The descender space under the figures' labels: their baseline stands on
  /// the cover's lower edge.
  static const double _labelTail = 5;

  /// Where a drawn portrait starts on the 899 master.
  static const double _drawnTop = 78;

  Widget _desktop(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final pageWidth =
            math.min(available, ProfileOpeningGeometry.maxPageWidth);
        final geometry = ProfileOpeningGeometry.desktop(
          width: pageWidth,
          coverRatio:
              _hasCover ? _coverRatio : ProfileOpeningGeometry.widestRatio,
        );
        final floor = geometry.coverHeight;
        final overhang = _hasCover ? geometry.plate / 2 : 0.0;
        final largeSide = math.max(
          0.0,
          math.min(
            geometry.coverWidth - geometry.contentLeft - KubusSpace.s34,
            floor -
                KubusSpace.s34 -
                (!_portraitPhotoOnShow
                    ? _drawnTop * geometry.scale
                    : KubusSpace.s34),
          ),
        );
        final back = widget.back?.call(onCover: _onPhotograph);

        final left = SizedBox(
          width: geometry.coverWidth,
          height: floor,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (_hasCover)
                ProfilePortraitPlate(
                  geometry: geometry,
                  cover: _cover(geometry.coverWidth, geometry.coverHeight),
                  portrait:
                      widget.portraitBuilder(geometry.plate, onCover: true),
                )
              else ...[
                ProfileLargePortrait(
                  key: const ValueKey<String>('profile-opening-large-portrait'),
                  side: largeSide,
                  left: geometry.contentLeft,
                  top: floor - KubusSpace.s34 - largeSide,
                  child: widget.portraitBuilder(largeSide, onCover: false),
                ),
                if (widget.addCover != null)
                  Positioned(
                    left: geometry.plateLeft,
                    width: geometry.contentLeft -
                        geometry.plateLeft -
                        KubusSpace.s21,
                    bottom: KubusSpace.s34,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      heightFactor: 1,
                      child: widget.addCover,
                    ),
                  ),
              ],
              if (back != null)
                Positioned(
                  left: 40,
                  top: KubusStatusGround.clear(context, 40),
                  child: back,
                ),
            ],
          ),
        );

        final opening = ProfilePortraitPhotoVisibility(
          photoOnShow: _portraitPhotoOnShow,
          onChanged: _reportPortraitPhoto,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              left,
              const SizedBox(width: KubusSpace.s21),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 40),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: floor + _labelTail),
                    child: _personColumn(
                      context,
                      toolsTop: KubusStatusGround.clear(
                        context,
                        KubusSpace.s34,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: pageWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                opening,
                if (widget.below case final below?) ...[
                  const SizedBox(height: KubusSpace.s55 - _labelTail),
                  below(context, overhang),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// The desktop's two columns at the page margin: the portrait takes the left
  /// half (at most 438), the person stands beside it.
  Widget _tablet(
    BuildContext context,
    double width,
    double margin,
    double toolsTop,
    Widget? back,
  ) {
    final side = math.min(438.0, (width - 2 * margin - KubusSpace.s21) / 2);
    final top = toolsTop + 48 + KubusSpace.s21;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: margin + side,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: top + side,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ProfileLargePortrait(
                          key: const ValueKey<String>(
                            'profile-opening-large-portrait',
                          ),
                          side: side,
                          left: margin,
                          top: top,
                          child: widget.portraitBuilder(side, onCover: false),
                        ),
                        if (back != null)
                          Positioned(left: margin, top: toolsTop, child: back),
                      ],
                    ),
                  ),
                  if (widget.addCover case final addCover?)
                    Padding(
                      padding: EdgeInsets.only(
                        left: margin,
                        top: KubusSpace.s13,
                      ),
                      child: addCover,
                    ),
                ],
              ),
            ),
            const SizedBox(width: KubusSpace.s21),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: margin),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: top + side),
                  child: _personColumn(context, toolsTop: toolsTop),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: KubusSpace.s55),
      ],
    );
  }

  /// Three parts, so the spare height stands in equal parts above the name and
  /// under the actions, and the figures hold the cover's lower edge.
  Widget _personColumn(
    BuildContext context, {
    double toolsTop = KubusSpace.s34,
  }) =>
      Column(
        key: const ValueKey<String>('profile-opening-person-column'),
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(top: toolsTop),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: Alignment.topRight,
                heightFactor: 1,
                child: widget.tools?.call(onCover: false),
              ),
            ),
          ),
          LayoutBuilder(builder: _desktopPerson),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: KubusSpace.s34),
              widget.bio,
              const SizedBox(height: KubusSpace.s34),
              _figures(),
            ],
          ),
        ],
      );

  Widget _desktopPerson(BuildContext context, BoxConstraints constraints) {
    final side = constraints.maxWidth;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final word = widget.word;
    if (word == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KubusSpace.s8),
          widget.identity.nameText(context, side / scale < 225 ? 24 : 44),
          const SizedBox(height: KubusSpace.s8),
          widget.identity.meta(context),
          ..._actionsAfter(KubusSpace.s13),
        ],
      );
    }
    var square = 10.0;
    var wordWidth =
        ProfileSlantedWord.widthOf(context, word, room: side, square: square);
    if (side - wordWidth - 44 < 230) {
      square = 8;
      wordWidth =
          ProfileSlantedWord.widthOf(context, word, room: side, square: square);
    }
    final nameWidth = side - wordWidth - KubusSpace.s34;
    // A name has no room beside a word that takes nearly the whole column.
    if (nameWidth < 144 * scale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: ProfileSlantedWord(
              word,
              room: side,
              square: square,
              headingLevel: 1,
            ),
          ),
          const SizedBox(height: KubusSpace.s13),
          widget.identity.nameText(context, 24),
          const SizedBox(height: KubusSpace.s8),
          widget.identity.meta(context),
          ..._actionsAfter(KubusSpace.s13),
        ],
      );
    }
    // Two actions need this much; below it they take the whole column.
    final beside = nameWidth >= 254 * scale;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: KubusSpace.s13),
        widget.identity.nameText(context, nameWidth / scale < 225 ? 24 : 34),
        const SizedBox(height: KubusSpace.s8),
        widget.identity.meta(context),
        if (beside) ..._actionsAfter(KubusSpace.s13),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProfileSlantedWord(
              word,
              room: side,
              square: square,
              headingLevel: 1,
            ),
            const SizedBox(width: KubusSpace.s34),
            Expanded(child: name),
          ],
        ),
        if (!beside) ..._actionsAfter(KubusSpace.s13),
      ],
    );
  }

  /// "You." with the way to a first cover beside it, or under it where the
  /// reader's text leaves no room beside.
  Widget _wordAndCover(BuildContext context, String word, double room) {
    final title = ProfileSlantedWord(word, room: room, headingLevel: 1);
    final addCover = widget.addCover;
    if (addCover == null) {
      return Align(alignment: Alignment.centerLeft, child: title);
    }
    final left = room -
        ProfileSlantedWord.widthOf(context, word, room: room) -
        KubusSpace.s21;
    if (left < 89 * MediaQuery.textScalerOf(context).scale(1)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, const SizedBox(height: KubusSpace.s13), addCover],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(width: KubusSpace.s21),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: KubusSpace.s13),
            child: addCover,
          ),
        ),
      ],
    );
  }

  Widget _phone(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        // The page's own margin: 21 on a phone, 40 on a tablet.
        final gutter = KubusGrid.forWidth(width).gutter;
        final geometry = ProfileOpeningGeometry.phone(
          width: width,
          gutter: gutter,
          coverRatio:
              _hasCover ? _coverRatio : ProfileOpeningGeometry.widestRatio,
        );
        final word = widget.word;
        final besideLeft = geometry.plateLeft + geometry.plate + KubusSpace.s13;
        final besideRoom = math.max(0.0, width - gutter - besideLeft);
        // Where Back stands on every page that opens with a picture.
        final toolsTop = KubusStatusGround.clear(
          context,
          width >= KubusGrid.tabletFrom ? gutter : KubusSpace.s34,
        );
        final tools = widget.tools?.call(onCover: _onPhotograph);
        final back = widget.back?.call(onCover: _onPhotograph);

        // A tablet without a cover takes the desktop's composition: a portrait
        // over the whole width would be all there is to see.
        if (!_hasCover &&
            width >= KubusGrid.tabletFrom &&
            width < KubusGrid.desktopFrom &&
            MediaQuery.textScalerOf(context).scale(1) < 1.5) {
          return _tablet(context, width, gutter, toolsTop, back);
        }

        // The name stands beside the portrait while it fits there in a few
        // lines, else it opens the text under it.
        final nameSize = _hasCover && word == null
            ? widget.identity.sizeBesidePortrait(context, besideRoom)
            : null;
        final beside = !_hasCover
            ? null
            : word != null
                ? ProfileSlantedWord(word, room: besideRoom, headingLevel: 1)
                : nameSize != null
                    ? widget.identity.nameText(context, nameSize)
                    : null;

        final Widget picture;
        if (_hasCover) {
          picture = ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: width,
              minHeight: geometry.coverHeight + geometry.plate / 2,
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProfilePortraitPlate(
                  geometry: geometry,
                  cover: _cover(geometry.coverWidth, geometry.coverHeight),
                  portrait:
                      widget.portraitBuilder(geometry.plate, onCover: true),
                ),
                if (beside != null)
                  Padding(
                    padding: EdgeInsets.only(
                      left: besideLeft,
                      top: geometry.coverHeight + KubusSpace.s13,
                      right: gutter,
                    ),
                    child: beside,
                  ),
              ],
            ),
          );
        } else {
          final column = math.max(0.0, width - 2 * gutter);
          final top = toolsTop + 48 + gutter;
          // The name, its lines and the actions under the portrait stand above
          // the island at once; on a low window it takes three of the four
          // columns for that.
          final island = MediaQuery.sizeOf(context).height -
              KubusIslandMetrics.slot(context);
          final low = top + column + _underPortrait > island;
          final side = low
              ? (column - (column + KubusSpace.s13) / 4).roundToDouble()
              : column;
          picture = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: width,
                height: top + side,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ProfileLargePortrait(
                      key: const ValueKey<String>(
                        'profile-opening-large-portrait',
                      ),
                      side: side,
                      left: gutter,
                      top: top,
                      child: widget.portraitBuilder(side, onCover: false),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: KubusSpace.s34),
              if (word != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  child: _wordAndCover(context, word, column),
                ),
            ],
          );
        }

        final scale = MediaQuery.textScalerOf(context).scale(1);
        final showName = nameSize == null;
        final compact =
            widget.identity.name.length > 28 || (width - 42) / scale < 225;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                picture,
                if (back != null)
                  Positioned(left: gutter, top: toolsTop, child: back),
                if (tools != null)
                  Positioned(
                    right: gutter,
                    top: toolsTop,
                    left: back == null ? gutter : gutter + 48 + KubusSpace.s21,
                    child: Align(
                      alignment: Alignment.topRight,
                      heightFactor: 1,
                      child: tools,
                    ),
                  ),
              ],
            ),
            SizedBox(
              height: _hasCover
                  ? KubusSpace.s13
                  : word == null
                      ? 0
                      : KubusSpace.s21,
            ),
            Padding(
              key: const ValueKey<String>('profile-opening-content'),
              padding: EdgeInsets.symmetric(horizontal: gutter),
              child: Column(
                key: const ValueKey<String>('profile-opening-phone-head'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showName) ...[
                    widget.identity.nameText(context, compact ? 24 : 34),
                    const SizedBox(height: KubusSpace.s8),
                  ],
                  widget.identity.meta(context),
                  ..._actionsAfter(KubusSpace.s21),
                  const SizedBox(height: KubusSpace.s21),
                  widget.bio,
                  const SizedBox(height: KubusSpace.s34),
                  _figures(),
                  const SizedBox(height: KubusSpace.s55),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Positions the one cover under the square portrait. The same geometry is
/// used by own and visitor pages.
class ProfilePortraitPlate extends StatelessWidget {
  const ProfilePortraitPlate({
    super.key,
    required this.geometry,
    required this.cover,
    required this.portrait,
  });

  final ProfileOpeningGeometry geometry;
  final Widget cover;
  final Widget portrait;

  @override
  Widget build(BuildContext context) {
    final colors = KubusFamilyColors.of(context);
    final line = BorderSide(color: colors.ink);
    return SizedBox(
      width: geometry.coverWidth,
      height: geometry.coverHeight + geometry.plate / 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 0,
            width: geometry.coverWidth,
            height: geometry.coverHeight,
            child: cover,
          ),
          Positioned(
            left: geometry.plateLeft,
            top: geometry.plateTop,
            width: geometry.plate,
            height: geometry.plate,
            child: ColoredBox(
              key: const ValueKey<String>('profile-opening-portrait'),
              color: colors.ground,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  portrait,
                  // The edge that lies on the photograph is drawn; the half
                  // on the page needs none.
                  Align(
                    alignment: Alignment.topCenter,
                    child: IgnorePointer(
                      child: SizedBox(
                        width: geometry.plate,
                        height: geometry.plate / 2,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(top: line, left: line, right: line),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The large square used in the exact same content column when there is no
/// uploaded cover or when a cover request fails.
class ProfileLargePortrait extends StatelessWidget {
  const ProfileLargePortrait({
    super.key,
    required this.side,
    required this.left,
    required this.top,
    required this.child,
  });

  final double side;
  final double left;
  final double top;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
        left: left,
        top: top,
        width: side,
        height: side,
        child: child,
      );
}

/// Name, handle, public roles, verified mark and the short account-age line.
/// The opening places the name and the lines under it, sometimes apart.
@immutable
class ProfileOpeningIdentity {
  const ProfileOpeningIdentity({
    required this.name,
    this.handle,
    this.roles = const <String>[],
    this.joinedDate,
    this.verified = false,
    this.isPageTitle = false,
  });

  final String name;
  final String? handle;
  final List<String> roles;
  final String? joinedDate;
  final bool verified;

  /// A visitor's page has no other title than the person's name.
  final bool isPageTitle;

  static TextStyle _nameStyle(double size) => KubusTypography.content(
        fontSize: size,
        fontWeight: FontWeight.w700,
      ).copyWith(height: 1.12);

  /// 34, or 24 when that takes more than two lines; null when even that takes
  /// more than three, or when the reader's text is enlarged.
  double? sizeBesidePortrait(BuildContext context, double room) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(1) > 1.15 || room <= 0) return null;
    for (final (size, lines) in const [(34.0, 2), (24.0, 3)]) {
      final painter = TextPainter(
        text: TextSpan(
          text: verified ? '$name\u00a0\u25a0' : name,
          style: _nameStyle(size),
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout(maxWidth: room);
      final fits = painter.computeLineMetrics().length <= lines &&
          painter.minIntrinsicWidth <= room;
      painter.dispose();
      if (fits) return size;
    }
    return null;
  }

  Widget nameText(BuildContext context, double size) => Semantics(
        key: const ValueKey<String>('profile-opening-name'),
        header: true,
        headingLevel: isPageTitle ? 1 : 2,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: name),
              if (verified) ...[
                const TextSpan(text: '\u00a0'),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SizedBox.square(
                    key: const ValueKey<String>('profile_verified_seal'),
                    dimension: 20,
                    child: KubusIcon(
                      KubusGlyph.verified,
                      size: 20,
                      semanticLabel:
                          AppLocalizations.of(context)!.peopleVerifiedLabel,
                    ),
                  ),
                ),
              ],
            ],
          ),
          key: const ValueKey<String>('profile_display_name'),
          style: _nameStyle(size)
              .copyWith(color: KubusFamilyColors.of(context).ink),
        ),
      );

  Widget meta(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final line = [
      ProfileHandle.normalize(handle),
      ...roles.map((value) => value.trim()),
    ].whereType<String>().where((value) => value.isNotEmpty).join(' \u00b7 ');
    final joined = ProfileJoinedDateLabel.format(context, joinedDate);
    return Column(
      key: const ValueKey<String>('profile-opening-meta'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (line.isNotEmpty)
          Text(line, style: type.body.copyWith(color: colors.secondary)),
        if (joined != null) Text(joined, style: type.small),
      ],
    );
  }
}

/// The owner's two primary profile actions.
class ProfileOwnActions extends StatelessWidget {
  const ProfileOwnActions({
    super.key,
    required this.editLabel,
    required this.publicViewLabel,
    required this.onEdit,
    required this.onPublicView,
  });

  final String editLabel;
  final String publicViewLabel;
  final VoidCallback onEdit;
  final VoidCallback onPublicView;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final stack = constraints.maxWidth <
              254 * MediaQuery.textScalerOf(context).scale(1);
          final edit = KubusSquareButton(
            key: const ValueKey<String>('profile-edit-button'),
            label: editLabel,
            onPressed: onEdit,
          );
          final preview = KubusSquareButton(
            key: const ValueKey<String>('profile-public-view-button'),
            label: publicViewLabel,
            onPressed: onPublicView,
            outlined: true,
          );
          if (stack) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                edit,
                const SizedBox(height: KubusSpace.s8),
                preview,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: edit),
              const SizedBox(width: KubusSpace.s13),
              Expanded(child: preview),
            ],
          );
        },
      );
}

/// Text used by the local public preview. It deliberately does not change a
/// profile visibility setting or its public URL.
abstract final class ProfileOpeningText {
  static AppLocalizations _l10n(BuildContext context) =>
      AppLocalizations.of(context)!;

  static String publicView(BuildContext context) =>
      _l10n(context).profilePublicViewLabel;

  static String you(BuildContext context) => _l10n(context).commonYou;

  static String previewMessage(BuildContext context) =>
      _l10n(context).profilePublicViewNotice;

  static String exitPreview(BuildContext context) =>
      _l10n(context).profileExitPublicViewLabel;

  static String figures(BuildContext context) =>
      _l10n(context).profileFiguresLabel;

  static String addCover(BuildContext context) =>
      _l10n(context).profileAddCoverLabel;
}

/// Preview status that takes the phone island's place or sits at the desktop
/// page's lower right edge.
class ProfilePreviewBar extends StatelessWidget {
  const ProfilePreviewBar({
    super.key,
    required this.onExit,
    this.phone = false,
  });

  final VoidCallback onExit;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final label = ProfileOpeningText.previewMessage(context);
    final exit = ProfileOpeningText.exitPreview(context);
    final colors = KubusFamilyColors.of(context);
    final words =
        KubusFamilyType.of(context).smallStrong.copyWith(color: colors.ground);
    final bar = Semantics(
      container: true,
      label: '${ProfileOpeningText.publicView(context)}. $label',
      child: KubusOffsetBlock(
        color: colors.ink,
        child: Material(
          type: MaterialType.transparency,
          child: ConstrainedBox(
            key: const ValueKey<String>('profile-public-preview-bar'),
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: KubusSpace.s21),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: KubusSpace.s21,
                children: [
                  Text(label, style: words),
                  TextButton(
                    key: const ValueKey<String>('profile-preview-exit'),
                    onPressed: onExit,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.ground,
                      minimumSize: const Size(48, 56),
                      padding: EdgeInsets.zero,
                      shape: const RoundedRectangleBorder(),
                    ),
                    child: Text(
                      exit,
                      style: words.copyWith(
                        decoration: TextDecoration.underline,
                        decorationColor: colors.ground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!phone) {
      final page = math.min(
        MediaQuery.sizeOf(context).width,
        ProfileOpeningGeometry.maxPageWidth,
      );
      final column =
          page - ProfileOpeningGeometry.desktop(width: page).personLeft - 40;
      return SizedBox(width: math.min(480, column), child: bar);
    }
    // Where the island stands on every other page.
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          KubusSpace.s21,
          0,
          KubusSpace.s21,
          KubusSpace.s21,
        ),
        child: bar,
      ),
    );
  }
}
