import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/design_tokens.dart';
import '../../utils/kubus_color_roles.dart';
import '../../utils/media_url_resolver.dart';
import 'kubus_atmosphere.dart';
import 'kubus_cached_image.dart';

/// A gallery picture with its caption on the page ground, all one button.
///
/// Pointer hover lifts the card, brings the picture forward and draws a
/// hairline; keyboard focus draws a 2 px ring. Reduced motion keeps the lines
/// and drops the movement. Nothing else is painted at rest.
class KubusEntityCard extends StatefulWidget {
  const KubusEntityCard({
    super.key,
    required this.title,
    required this.mediaAspectRatio,
    required this.mediaFallback,
    required this.onTap,
    this.subtitle,
    this.imageUrl,
    this.mediaChild,
  }) : assert(mediaAspectRatio > 0);

  final String title;
  final String? subtitle;

  /// Width divided by height of the picture above the caption.
  final double mediaAspectRatio;

  final String? imageUrl;

  /// Surface-owned media, shown instead of loading [imageUrl].
  final Widget? mediaChild;

  /// Shown without an [imageUrl], while it loads and when it fails.
  final Widget mediaFallback;

  final VoidCallback onTap;

  /// How far the picture leans forward inside its clip on hover.
  static const double hoverMediaScale = 1.02;

  /// The paint-only picture scale, present only where motion is allowed.
  static const Key mediaScaleKey = ValueKey<String>(
    'kubus_entity_card_media_scale',
  );

  /// The paint-only hover lift.
  static const Key liftKey = ValueKey<String>('kubus_entity_card_lift');

  @override
  State<KubusEntityCard> createState() => _KubusEntityCardState();
}

class _KubusEntityCardState extends State<KubusEntityCard> {
  static const double _titleSize = 17;
  static const double _detailSize = 15;

  bool _hovered = false;
  bool _focused = false;

  bool get _answering => _hovered || _focused;

  @override
  Widget build(BuildContext context) {
    final roles = KubusColorRoles.of(context);
    final motion = KubusHoverResponse.motionAllowed(context);
    final subtitle = (widget.subtitle ?? '').trim();

    final card = DecoratedBox(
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
            aspectRatio: widget.mediaAspectRatio,
            child: ClipRect(child: _buildMedia(motion)),
          ),
          Padding(
            padding: const EdgeInsets.only(top: KubusSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: KubusTextStyles.detailCardTitle.copyWith(
                    fontSize: _titleSize,
                    height: 21 / _titleSize,
                    fontWeight: FontWeight.w800,
                    color: roles.foreground,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: KubusSpacing.xxs),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KubusTextStyles.detailCaption.copyWith(
                      fontSize: _detailSize,
                      height: 18 / _detailSize,
                      color: roles.foregroundMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    // One button named by its label, so its own content is hidden from the tree.
    return Semantics(
      button: true,
      label: [widget.title, if (subtitle.isNotEmpty) subtitle].join(', '),
      onTap: widget.onTap,
      explicitChildNodes: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(
              end: _answering && motion ? -KubusHoverResponse.liftDistance : 0,
            ),
            duration: motion ? KubusHoverResponse.duration : Duration.zero,
            curve: Curves.easeOutCubic,
            child: ExcludeSemantics(child: card),
            builder: (context, dy, child) => Transform.translate(
              key: KubusEntityCard.liftKey,
              offset: Offset(0, dy),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMedia(bool motion) {
    final resolved = MediaUrlResolver.resolveDisplayUrl(widget.imageUrl);
    final media = widget.mediaChild ??
        (resolved == null || resolved.isEmpty
            ? widget.mediaFallback
            : KubusCachedImage(
                imageUrl: widget.imageUrl,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                decodeToDisplaySize: true,
                excludeFromSemantics: true,
                placeholderBuilder: (context) => widget.mediaFallback,
                errorBuilder: (context, _, __) => widget.mediaFallback,
              ));

    if (!motion) return media;

    // Paint only: the scale happens inside the clip, so nothing reflows.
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
}
