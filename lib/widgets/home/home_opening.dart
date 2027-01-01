import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/map/detail/work_category_label.dart';
import '../../l10n/app_localizations.dart';
import '../../models/institution.dart';
import '../../models/promotion.dart';
import '../../utils/artwork_authorship.dart';
import '../../utils/institution_kind_label.dart';
import '../../utils/kubus_date_format.dart';
import '../../utils/kubus_entity_semantics.dart';
import '../../utils/kubus_family_tokens.dart';
import '../../utils/media_url_resolver.dart';
import '../common/artwork_wall.dart';
import '../common/kubus_cached_image.dart';
import '../common/kubus_kind_square.dart';
import '../common/kubus_pressable.dart';
import '../navigation/kubus_island.dart';

@immutable
class HomeOpeningCopy {
  const HomeOpeningCopy({
    required this.kindLine,
    required this.title,
    required this.facts,
    required this.action,
    this.credit,
  });

  final String kindLine;
  final String title;
  final List<String> facts;
  final String action;
  final String? credit;

  String get spokenLabel => <String>[
        kindLine,
        title,
        ...facts,
        if (credit != null) credit!,
        action
      ].where((part) => part.trim().isNotEmpty).join(', ');

  static String sanitizePublicText(String value) => _withoutHomeWallet(value);

  static HomeOpeningCopy fromRecord(
    BuildContext context,
    HomeOpeningRecord record,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final locale = l10n.localeName;
    final fullTown = _withoutHomeWallet(record.town ?? '');
    // Some records keep "Barcelona, Spain" in one field: the town is enough.
    final town = fullTown.split(',').first.trim();
    final country = _withoutHomeWallet(record.country ?? '');
    final place = town.isNotEmpty ? town : country;
    final fullPlace =
        <String>[fullTown, country].where((part) => part.isNotEmpty).join(', ');
    final subtitle = _withoutHomeWallet(record.subtitle ?? '');
    final suppliedVenue = _withoutHomeWallet(record.venue ?? '');
    final venue = suppliedVenue.isNotEmpty
        ? suppliedVenue
        : _openingDetailWithoutPlace(subtitle, fullPlace);
    final suppliedAddress = _withoutHomeWallet(record.streetAddress ?? '');
    final streetAddress = suppliedAddress.isNotEmpty
        ? suppliedAddress
        : _openingDetailWithoutPlace(subtitle, fullPlace);
    String joinParts(Iterable<String?> values) => values
        .map((part) => _withoutHomeWallet(part ?? ''))
        .where((part) => part.isNotEmpty)
        .toSet()
        .join(' · ');

    final resolvedKind = switch (record.entityType) {
      HomeOpeningEntityType.artwork =>
        record.category?.trim().isNotEmpty == true
            ? mapCategoryLabel(l10n, record.category!)
            : l10n.commonArtwork,
      HomeOpeningEntityType.profile => l10n.userProfileTitle,
      HomeOpeningEntityType.institution => () {
          final kind = InstitutionKind.resolve(kind: record.category);
          return kind == null
              ? l10n.commonInstitution
              : institutionKindLabel(l10n, kind);
        }(),
      HomeOpeningEntityType.event => l10n.commonEvent,
      HomeOpeningEntityType.exhibition => l10n.commonExhibition,
      HomeOpeningEntityType.collection => l10n.commonCollection,
      HomeOpeningEntityType.post => l10n.commonPost,
    };
    final kind = _withoutHomeWallet(resolvedKind);

    final kindLine = switch (record.entityType) {
      HomeOpeningEntityType.artwork => joinParts(<String?>[kind, place]),
      HomeOpeningEntityType.profile => joinParts(<String?>[kind, place]),
      HomeOpeningEntityType.institution => joinParts(<String?>[kind, place]),
      HomeOpeningEntityType.event ||
      HomeOpeningEntityType.exhibition =>
        joinParts(<String?>[
          kind,
          venue,
          place,
        ]),
      HomeOpeningEntityType.collection => kind,
      HomeOpeningEntityType.post => joinParts(<String?>[
          kind,
          if (record.createdAt case final published?)
            KubusDateFormat.dMMMy(locale).format(published.toLocal()),
        ]),
    };

    var title = _withoutHomeWallet(record.title);
    final facts = <String>[];
    switch (record.entityType) {
      case HomeOpeningEntityType.artwork:
        final artist = isRecordedArtistName(record.artistName)
            ? _withoutHomeWallet(record.artistName!)
            : l10n.commonUnknownArtist;
        final year = _withoutHomeWallet(record.year ?? '');
        final artistAndYear = joinParts(<String?>[artist, year]);
        if (artistAndYear.isNotEmpty) facts.add(artistAndYear);
        break;
      case HomeOpeningEntityType.profile:
        final rawHandle = _withoutHomeWallet(record.username ?? '');
        final handle = rawHandle.isNotEmpty
            ? rawHandle.replaceFirst(RegExp(r'^@'), '')
            : (subtitle.startsWith('@') ? subtitle.substring(1) : '');
        final normalizedHandle = handle.isEmpty ? '' : '@$handle';
        if (title == handle && normalizedHandle.isNotEmpty) {
          title = normalizedHandle;
        }
        if (normalizedHandle.isNotEmpty && title != normalizedHandle) {
          facts.add(normalizedHandle);
        }
        break;
      case HomeOpeningEntityType.institution:
        if (streetAddress.isNotEmpty &&
            streetAddress != place &&
            streetAddress != fullPlace) {
          facts.add(streetAddress);
        }
        break;
      case HomeOpeningEntityType.event:
        final start = record.startsAt;
        if (start != null) {
          final date = KubusDateFormat.dMMMy(locale).format(start);
          facts.add(record.startsAtHasTime
              ? '$date · ${KubusDateFormat.wallClock(context, start)}'
              : date);
        }
        break;
      case HomeOpeningEntityType.exhibition:
        final range = KubusDateFormat.range(
          record.startsAt,
          record.endsAt,
          locale: locale,
        );
        if (range != null) facts.add(range);
        break;
      case HomeOpeningEntityType.collection:
        final collector = _withoutHomeWallet(record.collectorName ?? '');
        final credited = collector.isNotEmpty ? collector : subtitle;
        if (credited.isNotEmpty && credited != place && credited != fullPlace) {
          facts.add(credited);
        }
        break;
      case HomeOpeningEntityType.post:
        title = _firstVisibleSentence(title);
        final author = _withoutHomeWallet(record.authorName ?? '');
        if (title.isEmpty) title = author.isNotEmpty ? author : l10n.commonPost;
        if (author.isNotEmpty && author != title) facts.add(author);
        break;
    }

    final imageAuthor = _withoutHomeWallet(record.imageAuthor ?? '');
    final imageLicense = _withoutHomeWallet(record.imageLicense ?? '');
    final credit = imageAuthor.isEmpty && imageLicense.isEmpty
        ? null
        : joinParts(<String?>[l10n.workPhoto, imageAuthor, imageLicense]);
    final action = switch (record.entityType) {
      HomeOpeningEntityType.artwork => l10n.homeBoardTakeALook,
      HomeOpeningEntityType.profile => l10n.commonViewProfile,
      HomeOpeningEntityType.institution => l10n.commonViewDetails,
      HomeOpeningEntityType.event => l10n.communityOpenEventAction,
      HomeOpeningEntityType.exhibition => l10n.eventDetailOpenExhibitionCta,
      HomeOpeningEntityType.collection => l10n.collectionCreatorQuickActionOpen,
      HomeOpeningEntityType.post => l10n.communityViewPostButton,
    };
    return HomeOpeningCopy(
      kindLine: kindLine,
      title: title,
      facts: facts,
      action: action,
      credit: credit,
    );
  }

  static String _firstVisibleSentence(String value) {
    final plain = value
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (plain.isEmpty) return '';
    final sentenceEnd = RegExp(r'[.!?](?:\s|$)').firstMatch(plain);
    if (sentenceEnd == null) return plain;
    return plain.substring(0, sentenceEnd.start + 1).trim();
  }
}

String _withoutHomeWallet(String value) => value
    .replaceAll(RegExp(r'0x[a-fA-F0-9]{40}'), '')
    .replaceAll(
      RegExp(r'(?<![A-Za-z0-9])[1-9A-HJ-NP-Za-km-z]{32,44}(?![A-Za-z0-9])'),
      '',
    )
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String _openingDetailWithoutPlace(String detail, String place) {
  if (detail.isEmpty || place.isEmpty) return detail;
  final suffix = ', $place';
  return detail.endsWith(suffix)
      ? detail.substring(0, detail.length - suffix.length).trim()
      : detail;
}

/// A phone and tablet opening. The complete feature is one press and one
/// keyboard stop; its artwork is contained so no edge or face is cut away.
class HomePhoneOpening extends StatefulWidget {
  const HomePhoneOpening({
    super.key,
    required this.record,
    required this.onOpen,
    this.guest = true,
    this.firstSectionId = '',
    this.canSettleImageAspect,
  });

  final HomeOpeningRecord record;
  final VoidCallback onOpen;
  final bool guest;
  final String firstSectionId;
  final bool Function()? canSettleImageAspect;

  @override
  State<HomePhoneOpening> createState() => _HomePhoneOpeningState();
}

class _HomePhoneOpeningState extends State<HomePhoneOpening> {
  late double _aspectRatio = _initialAspect(widget.record);

  static double _initialAspect(HomeOpeningRecord record) {
    final width = record.imageWidth;
    final height = record.imageHeight;
    if (width == null || height == null) return 4 / 3;
    return width / height;
  }

  @override
  void didUpdateWidget(covariant HomePhoneOpening oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.record.id != widget.record.id ||
        oldWidget.record.imageUrl != widget.record.imageUrl) {
      _aspectRatio = _initialAspect(widget.record);
    }
  }

  void _learnAspect(Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    if (widget.canSettleImageAspect?.call() == false) return;
    final next = size.width / size.height;
    if (!next.isFinite || next <= 0 || (next - _aspectRatio).abs() < .01) {
      return;
    }
    setState(() => _aspectRatio = next);
  }

  @override
  Widget build(BuildContext context) {
    final grid = KubusGrid.of(context);
    final type = KubusFamilyType.of(context);
    final copy = HomeOpeningCopy.fromRecord(context, widget.record);
    final viewport = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final phone = grid.isPhone;
    final titleLines = _titleLines(context);
    final headBottom = MediaQuery.paddingOf(context).top + 90;
    final bottom = KubusIslandScope.maybeOf(context)?.uprightInset != null
        ? viewport.height - MediaQuery.paddingOf(context).bottom - 34
        : viewport.height - KubusIslandMetrics.contentClearance(context);
    final reserve = switch (widget.firstSectionId) {
      'near' => 168.0,
      'programme' => 110.0,
      _ => widget.guest ? 168.0 : 110.0,
    };
    final rowBudget =
        math.max(0.0, bottom - headBottom - 21 - reserve).toDouble();
    final photoWidth = phone
        ? math.max(0.0, grid.width - 21).toDouble()
        : math.max(0.0, grid.x(5) - 21).toDouble();
    final captionLeft = phone ? 21.0 : grid.readingX;
    final captionWidth = math
        .max(
          0.0,
          grid.width - captionLeft - grid.gutter,
        )
        .toDouble();
    final splitGap = phone ? 13.0 : 21.0;
    final pictureColumn = grid.x(2) - splitGap;
    final splitTextLeft = pictureColumn + splitGap;
    final splitTextRight = grid.width - grid.gutter;
    final splitTextWidth = math.max(0.0, splitTextRight - splitTextLeft);
    final captionStyle = type.body;
    final titleStyle = type.heading;
    final creditStyle = type.small;
    final splitCaptionHeight = _captionHeight(
      copy,
      kindStyle: type.smallStrong,
      titleStyle: titleStyle,
      factStyle: captionStyle,
      creditStyle: creditStyle,
      width: splitTextWidth,
      textScale: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      maxTitleLines: titleLines,
    );
    final stackCaptionHeight = _captionHeight(
      copy,
      kindStyle: type.smallStrong,
      titleStyle: titleStyle,
      factStyle: captionStyle,
      creditStyle: creditStyle,
      width: captionWidth,
      textScale: MediaQuery.textScalerOf(context),
      direction: Directionality.of(context),
      maxTitleLines: titleLines,
    );
    final fullPhotoHeight = photoWidth / _aspectRatio;
    final smallPicture = widget.record.hasSmallPicture;
    final splitMaxHeight = math.min(
      math.min(pictureColumn / _aspectRatio, viewport.height * .46),
      rowBudget,
    );
    final portraitCap = phone ? 144.0 : math.max(144.0, pictureColumn);
    final splitHeight = smallPicture
        ? math.min(
            splitMaxHeight,
            portraitCap / math.max(1.0, _aspectRatio),
          )
        : splitMaxHeight;
    final splitWouldOverflow = splitCaptionHeight > rowBudget ||
        _hasOverwideWord(
          <String>[
            copy.kindLine,
            copy.title,
            ...copy.facts,
            if (copy.credit != null) copy.credit!,
          ],
          splitTextWidth,
          <TextStyle>[type.smallStrong, titleStyle, captionStyle, creditStyle],
          MediaQuery.textScalerOf(context),
          Directionality.of(context),
        );
    final stack = !smallPicture &&
        fullPhotoHeight <= viewport.height * .46 &&
        fullPhotoHeight + 13 + stackCaptionHeight <= rowBudget &&
        !splitWouldOverflow;
    final scaledStack = textScale >= 2 &&
        (splitWouldOverflow || splitCaptionHeight > rowBudget);
    final useStack = stack || scaledStack || splitWouldOverflow;
    final stackImageHeight =
        textScale >= 2 ? math.min(fullPhotoHeight, 144.0) : fullPhotoHeight;

    Widget image(double width, double height) {
      final resolved =
          MediaUrlResolver.resolveDisplayUrl(widget.record.imageUrl);
      return KubusCachedImage(
        key: ValueKey<String>('home-opening-photo:${widget.record.id}'),
        imageUrl: resolved,
        width: width,
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        decodeToDisplaySize: true,
        excludeFromSemantics: true,
        onImageDimensions: _learnAspect,
        placeholderBuilder: (_) => ArtworkWallDrawing(
          recordId: widget.record.id,
          width: width,
          height: height,
        ),
        errorBuilder: (_, __, ___) => ArtworkWallDrawing(
          recordId: widget.record.id,
          width: width,
          height: height,
        ),
      );
    }

    Widget caption(double width) => _HomeOpeningCaption(
          copy: copy,
          kind: KubusEntitySemantics.fromHomeOpening(widget.record.entityType),
          width: width,
        );

    final Widget contents;
    if (useStack) {
      final imageWidth = textScale >= 2 && stackImageHeight < fullPhotoHeight
          ? math.min(photoWidth, stackImageHeight * _aspectRatio)
          : photoWidth;
      contents = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox(
              width: imageWidth,
              height: stackImageHeight,
              child: image(imageWidth, stackImageHeight),
            ),
          ),
          const SizedBox(height: KubusSpace.s13),
          Padding(
            padding: EdgeInsets.only(
              left: captionLeft,
              right: grid.gutter,
            ),
            child: caption(captionWidth),
          ),
        ],
      );
    } else {
      final imageWidth = splitHeight * _aspectRatio;
      contents = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: pictureColumn,
            height: splitHeight,
            child: Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: imageWidth,
                height: splitHeight,
                child: image(imageWidth, splitHeight),
              ),
            ),
          ),
          SizedBox(width: splitGap),
          SizedBox(
            width: splitTextWidth,
            child: caption(splitTextWidth),
          ),
        ],
      );
    }

    return KubusPressable(
      key: const Key('home-phone-opening'),
      label: copy.spokenLabel,
      onPressed: widget.onOpen,
      child: SizedBox(width: grid.width, child: contents),
    );
  }

  static double _captionHeight(
    HomeOpeningCopy copy, {
    required TextStyle kindStyle,
    required TextStyle titleStyle,
    required TextStyle factStyle,
    required TextStyle creditStyle,
    required double width,
    required TextScaler textScale,
    required TextDirection direction,
    required int? maxTitleLines,
  }) {
    if (width <= 0) return double.infinity;
    double measured(String text, TextStyle style, {int? maxLines}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: textScale,
        maxLines: maxLines,
        ellipsis: maxLines == null ? null : '…',
      )..layout(maxWidth: width);
      final height = painter.height;
      painter.dispose();
      return height;
    }

    var height = measured(copy.kindLine, kindStyle);
    height += 8 + measured(copy.title, titleStyle, maxLines: maxTitleLines);
    for (final fact in copy.facts) {
      height += 8 + measured(fact, factStyle);
    }
    if (copy.credit case final credit?) {
      height += 8 + measured(credit, creditStyle);
    }
    return height;
  }

  static bool _hasOverwideWord(
    List<String> lines,
    double width,
    List<TextStyle> styles,
    TextScaler textScale,
    TextDirection direction,
  ) {
    if (width <= 0) return true;
    for (var index = 0; index < lines.length; index++) {
      final style = styles[math.min(index, styles.length - 1)];
      for (final word in lines[index].split(RegExp(r'\s+'))) {
        if (word.isEmpty) continue;
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: direction,
          textScaler: textScale,
        )..layout();
        final overwide = painter.width > width;
        painter.dispose();
        if (overwide) return true;
      }
    }
    return false;
  }
}

/// Two lines are enough at ordinary sizes. Somebody reading with large letters
/// gets the whole name, however long it is: the page scrolls.
int? _titleLines(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3 ? null : 2;

class _HomeOpeningCaption extends StatelessWidget {
  const _HomeOpeningCaption({
    required this.copy,
    required this.kind,
    required this.width,
  });

  final HomeOpeningCopy copy;
  final KubusEntityKind kind;
  final double width;

  @override
  Widget build(BuildContext context) {
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final titleLines = _titleLines(context);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  top: KubusKindSquare.topBeside(context, type.smallStrong),
                ),
                child: KubusKindSquare(kind: kind),
              ),
              const SizedBox(width: KubusSpace.s8),
              Expanded(
                child: Text(
                  copy.kindLine,
                  style: type.smallStrong,
                ),
              ),
            ],
          ),
          const SizedBox(height: KubusSpace.s8),
          Text(
            copy.title,
            style: type.heading.copyWith(fontSize: 24, height: 29 / 24),
            maxLines: titleLines,
            // An ellipsis without a limit would cut the name to one line.
            overflow: titleLines == null ? null : TextOverflow.ellipsis,
          ),
          for (final fact in copy.facts) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(fact, style: type.body),
          ],
          if (copy.credit case final credit?) ...[
            const SizedBox(height: KubusSpace.s8),
            Text(
              credit,
              style: type.small.copyWith(color: colors.secondary),
            ),
          ],
        ],
      ),
    );
  }
}
