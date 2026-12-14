import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/media_url_resolver.dart';
import 'kubus_atmosphere.dart';
import 'kubus_cached_image.dart';

/// What kind of thing the card previews.
///
/// Deliberately two variants, not a layout flag: an artwork and an artist are
/// not the same object, so they do not get the same composition. A third
/// variant would mean a third kind of thing exists, not a third style.
enum KubusEntityCardVariant {
  /// A cultural object: artwork, event, exhibition, collection, drop.
  ///
  /// Media led. The image is the subject and fills the card; the title and its
  /// context read off an information plate at the lower edge.
  media,

  /// A person or an organisation: artist, institution, any public profile.
  ///
  /// Identity led. The cover (or the role field when there is none) is the
  /// canvas; the avatar or logo and the name sit on a compact glass plate
  /// against it, exactly as the profile hero composes them.
  identity,
}

/// PRODUCT v5 entity preview — the **one** shared preview for a cultural
/// object or a public identity.
///
/// It is not a [KubusActionTile]: a tile is a shortcut to a destination and
/// says so with a title, a colour and a cropped glyph. This is a preview of a
/// thing that exists, so the thing itself — the photograph, the cover, the
/// face — is the dominant layer and the typography sits on top of it.
///
/// ## Composition contract
/// * [galleryMediaAspectRatio] gives a gallery a hard-edged image with a
///   caption on the page ground. Other previews use the information plate.
/// * The title is primary and may take two lines; the creator/context line is
///   secondary; an optional [meta] line is tertiary. All three read off one
///   information plate at the lower edge, over a scrim that only darkens the
///   part of the image the text actually covers.
/// * The semantic category/role colour appears as a restrained 2 px edge along
///   the card's base and as the hover/focus edge. It never becomes a fill.
/// * Without usable media the card shows the authored role field — the
///   [KubusAtmosphere] field in the entity's own colour with its [fallbackGlyph]
///   cropped in the trailing corner — never an anonymous grey gradient with a
///   small centred icon.
///
/// ## Interaction contract
/// Shares the [KubusActionTile] interaction philosophy without being one:
/// * pointer hover (never touch): 2 px paint-only lift, the media scales to
///   [hoverMediaScale] inside the clip, the edge strengthens to the accent and
///   a soft contextual [KubusHoverResponse.accentShadow] fades in.
/// * nothing is painted at rest beyond the hairline and the base edge: no
///   resting drop shadow, so a rail of them does not read as floating clutter.
/// * reduced motion removes the lift and the media scale; the edge and shadow
///   still answer, so the card is never silent.
/// * keyboard focus is explicit and always available: a 2 px accent ring.
///
/// ## Management affordances
/// [status] (publication/visibility state) and [actions] (edit, overflow) are
/// for creator surfaces. [status] is always visible because state is
/// information. [actions] are revealed on pointer hover/focus so they do not
/// bury the artwork, and are permanently visible when [alwaysShowActions] is
/// set — which is what a touch surface must pass, since touch never hovers.
class KubusEntityCard extends StatefulWidget {
  const KubusEntityCard({
    super.key,
    required this.variant,
    required this.kind,
    required this.title,
    this.accent,
    this.fallbackGlyph,
    this.imageUrl,
    this.mediaChild,
    this.subtitle,
    this.subtitleWidget,
    this.meta,
    this.leading,
    this.badge,
    this.status,
    this.actions = const <Widget>[],
    this.alwaysShowActions = false,
    this.onTap,
    this.width,
    this.height,
    this.aspectRatio,
    this.semanticLabel,
    this.imageSemanticLabel,
    this.titleMaxLines = 2,
    this.galleryMediaAspectRatio,
    this.enableHover = true,
    this.cacheVersion,
  })  : assert(
          height == null || aspectRatio == null,
          'Give the card a height or an aspect ratio, not both.',
        ),
        assert(galleryMediaAspectRatio == null || galleryMediaAspectRatio > 0);

  final KubusEntityCardVariant variant;

  /// What kind of entity this is. It resolves both the accent and the no-media
  /// glyph through [KubusEntitySemantics], so a Home rail card, a profile
  /// portfolio card and a studio gallery card for the same kind of thing read
  /// as the same family without any surface restating the mapping.
  final KubusEntityKind kind;

  /// The object's or the identity's name. Always primary.
  final String title;

  /// Overrides the accent [kind] resolves. Only for a surface that genuinely
  /// carries a different signal — a profile's own artist/institution role
  /// colour rather than the discovery-rail profile blue.
  final Color? accent;

  /// Overrides the glyph [kind] resolves, for the same reason.
  final IconData? fallbackGlyph;

  final String? imageUrl;

  /// Optional in-memory or otherwise surface-owned media. When supplied, the
  /// shared URL cache is not asked to load [imageUrl].
  final Widget? mediaChild;

  /// Creator, institution, authorship or category context. Secondary.
  final String? subtitle;

  /// Replaces [subtitle] where the context line is itself interactive — an
  /// artwork's creator opens that creator's profile. Style it with
  /// [onMediaSubtitleStyle] so the register stays the same as a plain one.
  final Widget? subtitleWidget;

  /// Place, date, count — the one extra fact worth the row. Tertiary.
  final String? meta;

  /// Identity variant only: the avatar or the institution logo.
  final Widget? leading;

  /// A marker over the media's leading top corner (promotion, featured).
  final Widget? badge;

  /// Publication/visibility state. Sits in the plate, above the title.
  final Widget? status;

  /// Creator management controls over the media's trailing top corner.
  final List<Widget> actions;

  /// Keep [actions] visible without hover. Touch surfaces must pass true.
  final bool alwaysShowActions;

  final VoidCallback? onTap;

  final double? width;
  final double? height;

  /// Height as a ratio of the resolved width. Lets a responsive grid keep one
  /// rhythm while the column width changes.
  final double? aspectRatio;

  final String? semanticLabel;

  /// Public entity media is content, so it may carry its own label. Left null
  /// the image is decorative and the card's own semantics describe it.
  final String? imageSemanticLabel;

  final int titleMaxLines;

  /// Width divided by height for a hard-edged image with a caption below it.
  final double? galleryMediaAspectRatio;

  /// Pointer hover answer. Off for surfaces that are never pointer-driven.
  final bool enableHover;

  final String? cacheVersion;

  /// Media scale inside the clip on hover. Small enough to read as the image
  /// leaning forward rather than the card growing.
  static const double hoverMediaScale = 1.02;

  /// Card corner radius, shared by every entity preview.
  static const double radius = KubusRadius.md;

  /// The restrained category edge along the card's base.
  static const double baseEdge = 2;

  /// The paint-only media scale, present only where motion is allowed.
  static const Key mediaScaleKey = ValueKey<String>(
    'kubus_entity_card_media_scale',
  );

  /// The paint-only hover lift, present only where motion is allowed.
  static const Key liftKey = ValueKey<String>('kubus_entity_card_lift');

  /// The plate's secondary register, for a caller supplying a
  /// [subtitleWidget] so its own text matches a plain [subtitle].
  static TextStyle onMediaSubtitleStyle({double alpha = 0.88}) =>
      KubusTextStyles.metadataRegister.copyWith(
        color: Colors.white.withValues(alpha: alpha),
      );

  static const double _galleryTitleSize = 17;
  static const double _galleryTitleHeight = 21 / _galleryTitleSize;
  static const double _galleryDetailSize = 15;
  static const double _galleryDetailHeight = 18 / _galleryDetailSize;

  /// Room for the gallery's two title lines, two detail lines and status.
  static double galleryCaptionExtent(TextScaler scaler) =>
      KubusSpacing.sm +
      2 * scaler.scale(_galleryTitleSize) * _galleryTitleHeight +
      2 *
          (KubusSpacing.xxs +
              scaler.scale(_galleryDetailSize) * _galleryDetailHeight) +
      KubusSpacing.xs +
      2 * KubusSpacing.xxs +
      scaler.scale(KubusTextStyles.compactBadge.fontSize!) * 1.5;

  @override
  State<KubusEntityCard> createState() => _KubusEntityCardState();
}

class _KubusEntityCardState extends State<KubusEntityCard> {
  bool _hovered = false;
  bool _focused = false;
  // True focus (any input mode); `_focused` is the keyboard focus highlight only.
  bool _hasFocus = false;

  bool get _interactive => widget.onTap != null;
  bool get _pointerHover => _hovered && widget.enableHover;
  bool get _answering => _pointerHover || _focused;

  void _set(void Function() apply) {
    if (!mounted) return;
    setState(apply);
  }

  Color _accent(KubusColorRoles roles) =>
      widget.accent ?? KubusEntitySemantics.accentFor(widget.kind, roles);

  IconData get _glyph =>
      widget.fallbackGlyph ?? KubusEntitySemantics.glyphFor(widget.kind);

  /// An interactive card is one button named by its label, so its own content
  /// is hidden from the tree. The action buttons and a [subtitleWidget] (an
  /// interactive creator link) are not part of that content: they stay
  /// separate, reachable nodes.
  Widget _readOnly(Widget child) =>
      _interactive ? ExcludeSemantics(child: child) : child;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final accent = _accent(roles);
    final motion = KubusHoverResponse.motionAllowed(context);
    final media = _buildMediaStack(context, roles, accent, motion);
    final galleryAspectRatio = widget.galleryMediaAspectRatio;
    Widget card = galleryAspectRatio != null
        ? DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: _answering
                  ? Border.all(
                      color: _focused ? roles.focus : roles.active,
                      width: _focused ? 2 : KubusSizes.hairline,
                    )
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: galleryAspectRatio,
                  child: ClipRect(child: media),
                ),
                _buildCaption(roles),
              ],
            ),
          )
        : _buildOverlaidCard(context, roles, accent, media);

    if (widget.aspectRatio != null) {
      card = AspectRatio(aspectRatio: widget.aspectRatio!, child: card);
    } else if (widget.height != null) {
      card = SizedBox(height: widget.height, child: card);
    }
    if (widget.width != null) {
      card = SizedBox(width: widget.width, child: card);
    }

    if (!_interactive) {
      return card;
    }

    final lifted = TweenAnimationBuilder<double>(
      tween: Tween<double>(
        end: _answering && motion ? -KubusHoverResponse.liftDistance : 0,
      ),
      duration: motion ? KubusHoverResponse.duration : Duration.zero,
      curve: Curves.easeOutCubic,
      child: card,
      builder: (context, dy, child) => Transform.translate(
        key: KubusEntityCard.liftKey,
        offset: Offset(0, dy),
        child: child,
      ),
    );

    final detector = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      // The focus flags live on the labelled button node below. Left on, the detector adds its own
      // unlabelled focusable node under it (explicitChildNodes), and on the web keyboard focus then
      // lands on a nameless element while the named button cannot be reached with Tab.
      includeFocusSemantics: false,
      onFocusChange: (focused) {
        if (_hasFocus == focused) return;
        _set(() => _hasFocus = focused);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      onShowHoverHighlight: (hovered) {
        if (_hovered == hovered) return;
        _set(() => _hovered = hovered);
      },
      onShowFocusHighlight: (focused) {
        if (_focused == focused) return;
        _set(() => _focused = focused);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: lifted,
      ),
    );

    return Semantics(
      button: true,
      focusable: true,
      focused: _hasFocus,
      label: widget.semanticLabel ?? _defaultSemanticLabel(),
      onTap: widget.onTap,
      explicitChildNodes: true,
      child: detector,
    );
  }

  Widget _buildOverlaidCard(
    BuildContext context,
    KubusColorRoles roles,
    Color accent,
    Widget media,
  ) =>
      AnimatedContainer(
        duration: KubusHoverResponse.duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KubusEntityCard.radius),
          border: Border.all(
            color: _focused
                ? accent
                : _pointerHover
                    ? accent.withValues(alpha: 0.55)
                    : roles.rule,
            width: _focused ? 2 : KubusSizes.hairline,
          ),
          boxShadow: KubusHoverResponse.accentShadow(
            accent,
            Theme.of(context).brightness,
            hovered: _answering,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            KubusEntityCard.radius - KubusSizes.hairline,
          ),
          child: media,
        ),
      );

  Widget _buildMediaStack(
    BuildContext context,
    KubusColorRoles roles,
    Color accent,
    bool motion,
  ) {
    final actionsShown = widget.alwaysShowActions || _answering;
    return Stack(
      fit: StackFit.expand,
      children: [
        _readOnly(_buildMediaLayer(context, roles, motion)),
        if (widget.galleryMediaAspectRatio == null) ...[
          _readOnly(_buildScrim(context, accent)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _buildCaption(roles),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedContainer(
              duration: KubusHoverResponse.duration,
              curve: Curves.easeOutCubic,
              height: KubusEntityCard.baseEdge,
              color: accent.withValues(alpha: _answering ? 1 : 0.78),
            ),
          ),
        ],
        if (widget.badge != null)
          Positioned(
            top: KubusSpacing.sm,
            left: KubusSpacing.sm,
            child: _readOnly(widget.badge!),
          ),
        if (widget.actions.isNotEmpty)
          Positioned(
            top: KubusSpacing.xs,
            right: KubusSpacing.xs,
            child: AnimatedOpacity(
              duration: KubusHoverResponse.duration,
              opacity: actionsShown ? 1 : 0,
              child: IgnorePointer(
                ignoring: !actionsShown,
                child: ExcludeFocus(
                  excluding: !actionsShown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: widget.actions,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _defaultSemanticLabel() => <String>[
        widget.title,
        if ((widget.subtitle ?? '').trim().isNotEmpty) widget.subtitle!.trim(),
        if ((widget.meta ?? '').trim().isNotEmpty) widget.meta!.trim(),
      ].join(', ');

  Widget _buildMediaLayer(
    BuildContext context,
    KubusColorRoles roles,
    bool motion,
  ) {
    final resolved = MediaUrlResolver.resolveDisplayUrl(widget.imageUrl);
    final hasMedia =
        widget.mediaChild != null || (resolved != null && resolved.isNotEmpty);

    final media = widget.mediaChild ??
        (hasMedia
            ? KubusCachedImage(
                imageUrl: widget.imageUrl,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                decodeToDisplaySize: true,
                cacheVersion: widget.cacheVersion,
                semanticLabel: widget.imageSemanticLabel,
                excludeFromSemantics: widget.imageSemanticLabel == null,
                placeholderBuilder: (context) => _buildField(context, roles),
                errorBuilder: (context, _, __) => _buildField(context, roles),
              )
            : _buildField(context, roles));

    if (!motion) return media;

    // Paint-only: the scale happens inside the clip, so no layout changes and
    // nothing in the rail reflows.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        end: _answering ? KubusEntityCard.hoverMediaScale : 1,
      ),
      duration: KubusHoverResponse.duration,
      curve: Curves.easeOutCubic,
      child: media,
      builder: (context, scale, child) => Transform.scale(
        key: KubusEntityCard.mediaScaleKey,
        scale: scale,
        child: child,
      ),
    );
  }

  /// The authored no-media field: the entity's own colour and its glyph, the
  /// same construction the profile cover fallback uses, so a card without an
  /// image still reads as a deliberate surface for that kind of entity.
  Widget _buildField(BuildContext context, KubusColorRoles roles) {
    final accent = _accent(roles);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return KubusAtmosphere(
      key: const ValueKey<String>('kubus_entity_card_field'),
      accent: accent,
      // One hue: the field states one role, not a two-colour composition.
      secondary: accent,
      // The ground itself carries the role's hue. On the raised surface alone
      // a card with no image is a near-white wash, which is not an identity.
      base: Color.alphaBlend(
        accent.withValues(alpha: dark ? 0.16 : 0.30),
        roles.surfaceRaised,
      ),
      glyph: _glyph,
      glyphAlignment: Alignment.bottomRight,
      framed: false,
      padding: EdgeInsets.zero,
      child: const SizedBox.expand(),
    );
  }

  /// A scrim only where the type sits. The image keeps its own light
  /// everywhere else, which is the whole point of a media-led card.
  ///
  /// With no image there is no photograph to protect, so the scrim is drawn
  /// from the entity's own deep tone rather than black: the card stays a
  /// field of that role instead of fading to neutral grey.
  Widget _buildScrim(BuildContext context, Color accent) {
    final resolved = MediaUrlResolver.resolveDisplayUrl(widget.imageUrl);
    final hasMedia =
        widget.mediaChild != null || (resolved != null && resolved.isNotEmpty);
    final ink = hasMedia
        ? Colors.black
        : Color.lerp(Colors.black, accent, 0.32) ?? Colors.black;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            // Stops, not a full-height wash: the top 45% is untouched.
            stops: const <double>[0, 0.45, 0.78, 1],
            colors: <Color>[
              Colors.transparent,
              ink.withValues(alpha: 0.06),
              ink.withValues(alpha: 0.52),
              ink.withValues(alpha: 0.80),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCaption(KubusColorRoles roles) {
    final gallery = widget.galleryMediaAspectRatio != null;
    final identity = widget.variant == KubusEntityCardVariant.identity;
    final galleryDetail = KubusTextStyles.detailCaption.copyWith(
      fontSize: KubusEntityCard._galleryDetailSize,
      height: KubusEntityCard._galleryDetailHeight,
      color: roles.foregroundMuted,
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!gallery && widget.status != null) ...[
          _readOnly(widget.status!),
          const SizedBox(height: KubusSpacing.xs),
        ],
        _readOnly(
          Text(
            widget.title,
            maxLines: widget.titleMaxLines,
            overflow: TextOverflow.ellipsis,
            style: gallery
                ? KubusTextStyles.detailCardTitle.copyWith(
                    fontSize: KubusEntityCard._galleryTitleSize,
                    height: KubusEntityCard._galleryTitleHeight,
                    fontWeight: FontWeight.w800,
                    color: roles.foreground,
                  )
                : KubusTextStyles.sectionTitle.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
          ),
        ),
        if (widget.subtitleWidget != null) ...[
          const SizedBox(height: KubusSpacing.xxs),
          widget.subtitleWidget!,
        ] else if ((widget.subtitle ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.xxs),
          _readOnly(
            Text(
              widget.subtitle!.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gallery
                  ? galleryDetail
                  : KubusEntityCard.onMediaSubtitleStyle(),
            ),
          ),
        ],
        if ((widget.meta ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: KubusSpacing.xxs),
          _readOnly(
            Text(
              widget.meta!.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: gallery
                  ? galleryDetail
                  : KubusTextStyles.detailCaption.copyWith(
                      color: Colors.white.withValues(alpha: 0.70),
                    ),
            ),
          ),
        ],
        if (gallery && widget.status != null) ...[
          const SizedBox(height: KubusSpacing.xs),
          widget.status!,
        ],
      ],
    );

    return Padding(
      padding: gallery
          ? const EdgeInsets.only(top: KubusSpacing.sm)
          : const EdgeInsets.fromLTRB(
              KubusSpacing.sm + KubusSpacing.xxs,
              KubusSpacing.sm,
              KubusSpacing.sm + KubusSpacing.xxs,
              KubusSpacing.sm + KubusEntityCard.baseEdge,
            ),
      child: identity && widget.leading != null
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _readOnly(widget.leading!),
                const SizedBox(width: KubusSpacing.sm),
                Expanded(child: text),
              ],
            )
          : text,
    );
  }
}
