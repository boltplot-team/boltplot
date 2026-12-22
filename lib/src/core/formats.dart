import 'dart:math' as math;

import 'ticks.dart';

/// Formats a value.
///
/// [step] is the distance between ticks for an axis label, and null where the
/// exact value is wanted, such as in a tooltip.
typedef ValueFormat = String Function(double value, double? step);

/// Formats a date on a time axis.
///
/// [unit] is the unit between ticks, and null where the full date is wanted.
typedef DateFormatter = String Function(DateTime date, TimeUnit? unit);

/// Short axis labels (`1.2M`) and exact grouped values (`1,234,567`).
///
/// ```dart
/// YAxisOptions(format: compactFormat(prefix: r'$'))
/// ```
ValueFormat compactFormat({String prefix = '', String suffix = '', int decimals = 2}) => (value, step) {
  final text = step == null ? _grouped(value.abs(), decimals) : _compact(value.abs(), step);
  final negative = value < 0 && text.contains(RegExp('[1-9]'));
  return '${negative ? '-' : ''}$prefix$text$suffix';
};

/// The default [ValueFormat].
final ValueFormat defaultValueFormat = compactFormat();

String _compact(double value, double step) {
  final (unit, suffix) = switch (math.max(value, step)) {
    >= 1e12 => (1e12, 'T'),
    >= 1e9 => (1e9, 'B'),
    >= 1e6 => (1e6, 'M'),
    >= 1e4 => (1e3, 'K'),
    _ => (1.0, ''),
  };
  if (value == 0) return '0';
  final scaled = step / unit;
  var decimals = 0;
  while (decimals < 8 && ((scaled * math.pow(10, decimals)) % 1 - 0.5).abs() < 0.5 - 1e-6) {
    decimals++;
  }
  return '${_trim((value / unit).toStringAsFixed(decimals))}$suffix';
}

String _grouped(double value, int decimals) {
  final parts = _trim(value.toStringAsFixed(decimals)).split('.');
  final whole = parts.first, out = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) out.write(',');
    out.write(whole[i]);
  }
  return parts.length > 1 ? '$out.${parts[1]}' : '$out';
}

String _trim(String text) => text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;

String _two(int v) => v.toString().padLeft(2, '0');

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// The default [DateFormatter], in English.
///
/// Labels show the part that changes between ticks, and the larger unit where it
/// rolls over: `Nov`, `Dec`, `2027`, `Feb`.
String defaultDateFormat(DateTime d, TimeUnit? unit) {
  final midnight = d.hour == 0 && d.minute == 0 && d.second == 0;
  return switch (unit) {
    null => '${d.day} ${_months[d.month - 1]} ${d.year}${midnight ? '' : ' ${_two(d.hour)}:${_two(d.minute)}'}',
    TimeUnit.year => '${d.year}',
    TimeUnit.month => d.month == 1 ? '${d.year}' : _months[d.month - 1],
    TimeUnit.day => '${d.day} ${_months[d.month - 1]}',
    TimeUnit.hour || TimeUnit.minute when midnight => '${d.day} ${_months[d.month - 1]}',
    TimeUnit.hour || TimeUnit.minute => '${_two(d.hour)}:${_two(d.minute)}',
    TimeUnit.second => '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}',
  };
}

/// First row of a two-row date axis: `14`, `15`, or `Jan`, `Feb`.
String shortDateFormat(DateTime d, TimeUnit? unit) => switch (unit) {
  TimeUnit.month => _months[d.month - 1],
  TimeUnit.day => _two(d.day),
  TimeUnit.hour || TimeUnit.minute => '${_two(d.hour)}:${_two(d.minute)}',
  _ => defaultDateFormat(d, unit),
};

/// Second row of a two-row date axis: `Dec 2026` under days, `2026` under months.
String headerDateFormat(DateTime d, TimeUnit? unit) => switch (unit) {
  TimeUnit.year => '',
  TimeUnit.month => '${d.year}',
  TimeUnit.day => '${_months[d.month - 1]} ${d.year}',
  _ => '${d.day} ${_months[d.month - 1]} ${d.year}',
};

/// Name of a whole period: `Thu 17 Dec 2026`, `Dec 2026` or `2026`.
String periodDateFormat(DateTime d, TimeUnit? unit) => switch (unit) {
  TimeUnit.year => '${d.year}',
  TimeUnit.month => '${_months[d.month - 1]} ${d.year}',
  TimeUnit.day => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}',
  _ => defaultDateFormat(d, null),
};

/// [share] of 1 as text, such as `31%` or `4.2%`.
String percentText(double share) => '${_trim((share * 100).toStringAsFixed(share > 0 && share < 0.1 ? 1 : 0))}%';
