import 'package:intl/intl.dart';

String formatCompactCount(num value, {required String locale}) =>
    NumberFormat.compact(locale: locale).format(value);
