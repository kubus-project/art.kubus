import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/kubus_family_tokens.dart';
import '../creator/flat/creator_fields.dart' show CreatorTextBox;
import '../glass_components.dart';
import 'kubus_icon.dart';
import 'kubus_pressable.dart';
import 'kubus_problem_line.dart';

/// Asks for a day in the family's own window: a month at a time, the year
/// behind the month's name. Null when the window was left without a choice.
Future<DateTime?> showKubusDatePicker({
  required BuildContext context,
  required String title,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  void Function(Route<dynamic>?)? onRouteOpened,
}) =>
    showKubusDialog<DateTime>(
      context: context,
      builder: (dialogContext) {
        onRouteOpened?.call(ModalRoute.of(dialogContext));
        return KubusDateWindow(
          title: title,
          initial: DateUtils.dateOnly(initialDate),
          first: DateUtils.dateOnly(firstDate),
          last: DateUtils.dateOnly(lastDate),
        );
      },
    );

/// Asks for a time of day, written as two numbers on the 24 hour clock.
Future<TimeOfDay?> showKubusTimePicker({
  required BuildContext context,
  required String title,
  required TimeOfDay initialTime,
}) =>
    showKubusDialog<TimeOfDay>(
      context: context,
      builder: (_) => KubusTimeWindow(title: title, initial: initialTime),
    );

/// A row of days or years: a 44 px target, higher when the text is.
double _rowHeight(BuildContext context) =>
    math.max(44, MediaQuery.textScalerOf(context).scale(27));

/// The weekday letters above the days.
double _weekdayHeight(BuildContext context) =>
    math.max(KubusSpace.s34, MediaQuery.textScalerOf(context).scale(23));

/// Years in a row: large text needs the wider cells.
int _yearsAcross(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.4 ? 3 : 4;

/// The window of [showKubusDatePicker].
class KubusDateWindow extends StatefulWidget {
  const KubusDateWindow({
    super.key,
    required this.title,
    required this.initial,
    required this.first,
    required this.last,
  });

  final String title;
  final DateTime initial;
  final DateTime first;
  final DateTime last;

  @override
  State<KubusDateWindow> createState() => _DateWindowState();
}

class _DateWindowState extends State<KubusDateWindow> {
  final FocusNode _grid = FocusNode(debugLabel: 'calendar days');
  final ScrollController _yearList = ScrollController();
  late DateTime _picked = _within(widget.initial);

  /// Where the arrow keys stand.
  late DateTime _cursor = _picked;
  late DateTime _month = DateTime(_picked.year, _picked.month);
  bool _choosingYear = false;

  @override
  void initState() {
    super.initState();
    _grid.addListener(_redraw);
  }

  @override
  void dispose() {
    _grid.dispose();
    _yearList.dispose();
    super.dispose();
  }

  void _redraw() => setState(() {});

  DateTime _within(DateTime day) => day.isBefore(widget.first)
      ? widget.first
      : day.isAfter(widget.last)
          ? widget.last
          : day;

  bool _hasMonth(DateTime month) =>
      !month.isBefore(DateTime(widget.first.year, widget.first.month)) &&
      !month.isAfter(DateTime(widget.last.year, widget.last.month));

  void _pick(DateTime day) => setState(() => _picked = _cursor = day);

  void _moveTo(DateTime day) => setState(() {
        _cursor = _within(day);
        _month = DateTime(_cursor.year, _cursor.month);
      });

  void _turn(int months) => setState(() {
        _month = DateUtils.addMonthsToMonthDate(_month, months);
        _cursor = _dayIn(_month);
      });

  void _toggleYears() {
    setState(() => _choosingYear = !_choosingYear);
    if (!_choosingYear) return;
    // The list opens with the shown year in its third row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_yearList.hasClients) return;
      final row = (_month.year - widget.first.year) ~/ _yearsAcross(context);
      _yearList.jumpTo(((row - 2) * _rowHeight(context))
          .clamp(0.0, _yearList.position.maxScrollExtent)
          .toDouble());
    });
  }

  void _openYear(int year) => setState(() {
        final wanted = DateTime(year, _month.month);
        final edge = _within(wanted);
        _month = _hasMonth(wanted) ? wanted : DateTime(edge.year, edge.month);
        _cursor = _dayIn(_month);
        _choosingYear = false;
      });

  /// The cursor's day in [month], or the last one the month has.
  DateTime _dayIn(DateTime month) {
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    return _within(DateTime(
      month.year,
      month.month,
      _cursor.day > days ? days : _cursor.day,
    ));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final back = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    final days = switch (key) {
      LogicalKeyboardKey.arrowLeft => back,
      LogicalKeyboardKey.arrowRight => -back,
      LogicalKeyboardKey.arrowUp => -7,
      LogicalKeyboardKey.arrowDown => 7,
      _ => 0,
    };
    if (days != 0) {
      _moveTo(DateUtils.addDaysToDate(_cursor, days));
    } else if (key == LogicalKeyboardKey.pageUp ||
        key == LogicalKeyboardKey.pageDown) {
      final month = DateUtils.addMonthsToMonthDate(
        _month,
        key == LogicalKeyboardKey.pageUp ? -1 : 1,
      );
      if (_hasMonth(month)) _moveTo(_dayIn(month));
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      _pick(_cursor);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return KubusAlertDialog(
      size: KubusDialogSize.compact,
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(),
          const SizedBox(height: KubusSpace.s8),
          if (_choosingYear) _years() else ...[_weekdays(), _days()],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_picked),
          child: Text(l10n.commonOk),
        ),
      ],
    );
  }

  Widget _head() {
    final words = MaterialLocalizations.of(context);
    final type = KubusFamilyType.of(context);
    final colors = KubusFamilyColors.of(context);
    final month = words.formatMonthYear(_month);
    final manyYears = widget.first.year != widget.last.year;

    Widget turn(int months, String label, int quarterTurns) {
      final on = _hasMonth(DateUtils.addMonthsToMonthDate(_month, months));
      // As wide as a day, so each arrow stands over its column.
      return Expanded(
        child: KubusPressable(
          label: label,
          tooltip: label,
          focusGap: 0,
          onPressed: on ? () => _turn(months) : null,
          child: SizedBox(
            height: 48,
            child: Center(
              child: KubusIcon(
                KubusGlyph.chevron,
                quarterTurns: quarterTurns,
                color: on ? colors.ink : colors.offset,
              ),
            ),
          ),
        ),
      );
    }

    final name = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(month, style: type.control)),
          if (manyYears) ...[
            const SizedBox(width: KubusSpace.s8),
            KubusIcon(
              KubusGlyph.chevron,
              size: 20,
              quarterTurns: _choosingYear ? 2 : 0,
              color: colors.ink,
            ),
          ],
        ],
      ),
    );
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: manyYears
                ? KubusPressable(
                    key: const Key('calendar_year'),
                    label: '$month, ${words.selectYearSemanticsLabel}',
                    focusGap: 0,
                    onPressed: _toggleYears,
                    child: name,
                  )
                : name,
          ),
        ),
        if (!_choosingYear) ...[
          turn(-1, words.previousMonthTooltip, 1),
          turn(1, words.nextMonthTooltip, 3),
        ],
      ],
    );
  }

  Widget _weekdays() {
    final words = MaterialLocalizations.of(context);
    final type = KubusFamilyType.of(context);
    // Every day below is spoken with its weekday.
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: SizedBox(
                height: _weekdayHeight(context),
                child: Center(
                  child: Text(
                    words.narrowWeekdays[(words.firstDayOfWeekIndex + i) % 7],
                    style: type.small,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Always six weeks high, so the window keeps its size from month to month.
  Widget _days() {
    final before = DateUtils.firstDayOffset(
      _month.year,
      _month.month,
      MaterialLocalizations.of(context),
    );
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    return Focus(
      focusNode: _grid,
      onKeyEvent: _onKey,
      child: Column(
        children: [
          for (var week = 0; week < 6; week++)
            SizedBox(
              height: _rowHeight(context),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: switch (week * 7 + i - before + 1) {
                        final day when day >= 1 && day <= count =>
                          _day(DateTime(_month.year, _month.month, day)),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _day(DateTime day) {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final open = !day.isBefore(widget.first) && !day.isAfter(widget.last);
    final chosen = DateUtils.isSameDay(day, _picked);
    final frame = _grid.hasFocus && DateUtils.isSameDay(day, _cursor)
        ? colors.active
        : DateUtils.isSameDay(day, DateTime.now())
            ? colors.offset
            : null;
    final press = open ? () => _pick(day) : null;
    final side = _rowHeight(context);
    final mark = DecoratedBox(
      decoration: BoxDecoration(
        color: chosen ? colors.ink : null,
        border: frame == null ? null : Border.all(color: frame, width: 2),
      ),
      child: Center(
        child: Text(
          '${day.day}',
          style: (chosen ? type.control : type.body).copyWith(
            color: chosen
                ? colors.ground
                : open
                    ? colors.ink
                    : colors.offset,
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: open,
      selected: chosen,
      label: MaterialLocalizations.of(context).formatFullDate(day),
      onTap: press,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey<DateTime>(day),
        canRequestFocus: false,
        onTap: press,
        // A square as high as its row. On a phone it may look a little past its
        // column; beside large numbers it keeps to it.
        child: Center(
          child: side > 44
              ? SizedBox.square(dimension: side, child: mark)
              : OverflowBox(
                  minWidth: side,
                  maxWidth: side,
                  minHeight: side,
                  maxHeight: side,
                  child: mark,
                ),
        ),
      ),
    );
  }

  Widget _years() {
    final colors = KubusFamilyColors.of(context);
    final type = KubusFamilyType.of(context);
    final years = widget.last.year - widget.first.year + 1;
    return SizedBox(
      height: _weekdayHeight(context) + 6 * _rowHeight(context),
      child: GridView.builder(
        controller: _yearList,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _yearsAcross(context),
          mainAxisExtent: _rowHeight(context),
        ),
        itemCount: years,
        itemBuilder: (context, index) {
          final year = widget.first.year + index;
          final chosen = year == _month.year;
          return KubusPressable(
            key: ValueKey<int>(year),
            label: '$year',
            selected: chosen,
            focusGap: -2,
            onPressed: () => _openYear(year),
            child: ColoredBox(
              color: chosen ? colors.ink : Colors.transparent,
              child: Center(
                child: Text(
                  '$year',
                  style: (chosen ? type.control : type.body).copyWith(
                    color: chosen ? colors.ground : colors.ink,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The window of [showKubusTimePicker].
class KubusTimeWindow extends StatefulWidget {
  const KubusTimeWindow(
      {super.key, required this.title, required this.initial});

  final String title;
  final TimeOfDay initial;

  @override
  State<KubusTimeWindow> createState() => _TimeWindowState();
}

class _TimeWindowState extends State<KubusTimeWindow> {
  static String _two(int value) => value.toString().padLeft(2, '0');

  late final TextEditingController _hour =
      TextEditingController(text: _two(widget.initial.hour));
  late final TextEditingController _minute =
      TextEditingController(text: _two(widget.initial.minute));
  bool _wrong = false;

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  void _done() {
    final hour = int.tryParse(_hour.text);
    final minute = int.tryParse(_minute.text);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      setState(() => _wrong = true);
      return;
    }
    Navigator.of(context).pop(TimeOfDay(hour: hour, minute: minute));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final words = MaterialLocalizations.of(context);
    Widget box(Key key, String label, TextEditingController controller,
            {bool last = false}) =>
        Expanded(
          child: CreatorTextBox(
            key: key,
            label: label,
            controller: controller,
            keyboardType: TextInputType.number,
            textInputAction: last ? TextInputAction.done : TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              const _LastTwoDigits(),
            ],
            onChanged: (_) {
              if (_wrong) setState(() => _wrong = false);
            },
            onSubmitted: last ? (_) => _done() : null,
          ),
        );
    return KubusAlertDialog(
      size: KubusDialogSize.compact,
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box(const Key('time_hour'), words.timePickerHourLabel, _hour),
              const SizedBox(width: KubusSpace.s13),
              box(
                const Key('time_minute'),
                words.timePickerMinuteLabel,
                _minute,
                last: true,
              ),
            ],
          ),
          if (_wrong) ...[
            const SizedBox(height: KubusSpace.s13),
            KubusProblemLine(words.invalidTimeLabel),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(onPressed: _done, child: Text(l10n.commonOk)),
      ],
    );
  }
}

/// Typing goes on over a full box: the last two digits count.
class _LastTwoDigits extends TextInputFormatter {
  const _LastTwoDigits();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= 2) return newValue;
    return TextEditingValue(
      text: text.substring(text.length - 2),
      selection: const TextSelection.collapsed(offset: 2),
    );
  }
}
