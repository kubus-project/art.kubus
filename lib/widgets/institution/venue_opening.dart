import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/institution.dart';
import '../../utils/kubus_family_tokens.dart';
import '../common/kubus_icon.dart';
import '../common/kubus_square_button.dart';

/// Room between two parts of the head.
const double _partGap = KubusSpace.s21;

/// Words about the listing itself, under a 2 px rule.
class VenueNotice extends StatelessWidget {
  const VenueNotice({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: type.smallStrong),
        const SizedBox(height: KubusSpace.s8),
        Text(message, style: type.small),
        if (action != null) ...[
          const SizedBox(height: KubusSpace.s13),
          action!,
        ],
      ],
    );
  }
}

/// A part of the head that opens with a 2 px ink rule.
class VenueRuled extends StatelessWidget {
  const VenueRuled({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: KubusFamilyColors.of(context).ink, width: 2),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: _partGap),
          child: child,
        ),
      );
}

/// The verified account linked to the venue: its name, the way to its profile,
/// and the two things to do with the account (never the venue).
class VenueAccountBand extends StatelessWidget {
  const VenueAccountBand({
    super.key,
    required this.name,
    required this.handle,
    required this.onProfile,
    required this.onFollow,
    required this.onMessage,
    required this.following,
    required this.followBusy,
    required this.followPending,
    this.showProfileLink = true,
  });

  final String name;
  final String? handle;
  final VoidCallback onProfile;
  final VoidCallback? onFollow;
  final VoidCallback? onMessage;
  final bool following;
  final bool followBusy;
  final bool followPending;
  final bool showProfileLink;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = KubusFamilyType.of(context);
    final follow = onFollow == null
        ? null
        : KubusSquareButton(
            key: const ValueKey<String>('institution-account-follow'),
            outlined: true,
            icon: following ? KubusGlyph.check : null,
            isLoading: followBusy,
            onPressed: followPending || followBusy ? null : onFollow,
            label:
                following ? l10n.venueUnfollowAccount : l10n.venueFollowAccount,
          );
    final message = onMessage == null
        ? null
        : KubusSquareButton(
            key: const ValueKey<String>('institution-account-message'),
            outlined: true,
            onPressed: followBusy ? null : onMessage,
            label: l10n.userProfileMessageButtonLabel,
          );
    final at = handle ?? '';
    return VenueRuled(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: type.subheading),
          if (at.isNotEmpty) Text(at, style: type.small),
          if (showProfileLink)
            TextButton.icon(
              key: const ValueKey<String>('institution-linked-account-profile'),
              onPressed: onProfile,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(48, 48),
                alignment: AlignmentDirectional.centerStart,
                textStyle: venueCreditStyle(context)
                    .copyWith(decoration: TextDecoration.underline),
                foregroundColor: KubusFamilyColors.of(context).active,
              ),
              icon: const KubusIcon(KubusGlyph.external, size: 18),
              label: Text(l10n.institutionDetailAccountProfileAction),
            ),
          if (follow != null || message != null) ...[
            const SizedBox(height: KubusSpace.s8),
            _Halves(first: follow, second: message),
          ],
        ],
      ),
    );
  }
}

/// Two actions share a row, or stand one under the other where their words do
/// not fit side by side. One alone takes the row.
class _Halves extends StatelessWidget {
  const _Halves({required this.first, required this.second});

  final Widget? first;
  final Widget? second;

  @override
  Widget build(BuildContext context) {
    final a = first;
    final b = second;
    if (a == null || b == null) {
      return SizedBox(width: double.infinity, child: a ?? b);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < MediaQuery.textScalerOf(context).scale(320);
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [a, const SizedBox(height: KubusSpace.s13), b],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: KubusSpace.s13),
            Expanded(child: b),
          ],
        );
      },
    );
  }
}

/// `Cover photo: <author> · <licence> · Source` (or Logo), with the licence and
/// source as tappable links. Missing parts are left out rather than shown empty.
class VenueImageCredit extends StatelessWidget {
  const VenueImageCredit({
    super.key,
    required this.attribution,
    required this.cover,
    required this.onOpen,
  });

  final InstitutionImageAttribution attribution;
  final bool cover;
  final void Function(Uri uri) onOpen;

  /// The CC name, the public domain mark, or a generic "Licence" link when the
  /// licence URL is not a known CC URL.
  static String? licenceLabel(
    AppLocalizations l10n,
    InstitutionImageAttribution attribution,
  ) {
    final name = attribution.licenseName;
    if (name != null) return name;
    if (attribution.isPublicDomain) return l10n.institutionDetailPublicDomain;
    return attribution.licenseUrl == null
        ? null
        : l10n.institutionDetailLicenceFallback;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final style = venueCreditStyle(context);
    final credit = attribution.displayCredit;
    final licenceUrl = attribution.licenseUrl;
    final licence = licenceLabel(l10n, attribution);
    final sourceUrl = attribution.sourceUrl;
    final label = switch ((cover, credit)) {
      (true, null) => l10n.institutionDetailCoverPhotoLabel,
      (false, null) => l10n.institutionDetailLogoLabel,
      (true, final String author) =>
        l10n.institutionDetailCoverPhotoCredit(author),
      (false, final String author) => l10n.institutionDetailLogoCredit(author),
    };
    // A Commons file page is named by its file title; other sources keep the
    // generic label.
    final sourceLabel =
        attribution.commonsFileTitle ?? l10n.institutionDetailSourceLink;
    return VenueCreditLine(
      // Under a cover the facts run on as one wrapping line.
      runOn: cover,
      parts: [
        (text: label, child: Text(label, style: style)),
        if (licenceUrl != null && licence != null)
          (
            text: licence,
            child: VenueLink(
              label: licence,
              semanticsLabel:
                  l10n.institutionDetailLicenceLinkSemantics(licence),
              onPressed: () => onOpen(Uri.parse(licenceUrl)),
            ),
          ),
        if (sourceUrl != null)
          (
            text: sourceLabel,
            child: VenueLink(
              label: sourceLabel,
              semanticsLabel: l10n.institutionDetailSourceLinkSemantics,
              onPressed: () => onOpen(Uri.parse(sourceUrl)),
            ),
          ),
        // Creators of works shown in the photo (e.g. the architect).
        for (final work in attribution.depictedWorks)
          if (work.isArchitecture
                  ? l10n.institutionDetailDepictedArchitecture(work.author)
                  : l10n.institutionDetailDepictedArtwork(work.author)
              case final String depicted)
            (text: depicted, child: Text(depicted, style: style)),
      ],
    );
  }
}

/// The parts of a credit: on one line with a dot between them where they all
/// fit, otherwise one under the other without dots, so that no dot ever starts
/// or ends a line. Stacked, the lines stand equally far apart.
class VenueCreditLine extends StatelessWidget {
  const VenueCreditLine({super.key, required this.parts, this.runOn = false});

  /// Where the parts do not fit one line, run on instead of standing one
  /// under the other.
  final bool runOn;

  final List<({String text, Widget child})> parts;

  static const String _dot = ' \u00b7 ';

  @override
  Widget build(BuildContext context) {
    final style = venueCreditStyle(context);
    final measured = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: measured),
        textDirection: direction,
        textScaler: scaler,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    return LayoutBuilder(builder: (context, constraints) {
      var total = widthOf(_dot) * (parts.length - 1);
      for (final part in parts) {
        // A link is never narrower than its 44 px target.
        total += math.max(44, widthOf(part.text));
      }
      if (total > constraints.maxWidth && runOn) {
        // Every part keeps its 44 px; the rows overlap by the empty room in
        // it, so the words run on as lines of one text.
        final line = scaler.scale(21) + 4;
        return Wrap(
          spacing: KubusSpace.s13,
          runSpacing: math.min(0, line - 44),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final part in parts)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: part.child,
                ),
              ),
          ],
        );
      }
      if (total > constraints.maxWidth) {
        // A link's one line stands in the middle of its 44 px. Words that are
        // not a link get the same room, so every line is as far from the next.
        final room = math.max(0.0, (44 - scaler.scale(21)) / 2);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < parts.length; i++)
              if (parts[i].child is VenueLink)
                parts[i].child
              else
                Padding(
                  padding: EdgeInsets.only(
                    top: i == 0 ? 0 : room,
                    bottom: i == parts.length - 1 ? 0 : room,
                  ),
                  child: parts[i].child,
                ),
          ],
        );
      }
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) Text(_dot, style: style),
            parts[i].child,
          ],
        ],
      );
    });
  }
}

/// The page's credit and source lines: nothing under 15.
TextStyle venueCreditStyle(BuildContext context) => KubusFamilyType.of(context)
    .small
    .copyWith(fontSize: 15, height: 21 / 15, letterSpacing: 0);

/// A link in a credit or source line: a 44 px target in the active colour.
class VenueLink extends StatelessWidget {
  const VenueLink({
    super.key,
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
        link: true,
        label: semanticsLabel,
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 44),
            alignment: AlignmentDirectional.centerStart,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: venueCreditStyle(context)
                .copyWith(decoration: TextDecoration.underline),
            foregroundColor: KubusFamilyColors.of(context).active,
          ),
          child: Text(label),
        ),
      );
}
