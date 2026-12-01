// src: lib/schedule/parse_at.dart
// @(#) : parse the --at option string into an absolute time
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';

/// Returns the system UTC offset in effect at [utc].
Duration _systemOffsetAt(DateTime utc) => utc.toLocal().timeZoneOffset;

/// Matches the accepted forms as a whole.
///
/// Captures the year, month, day, hour, minute and second (groups 1-6).
final _accepted = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})'
  r'(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?$',
);

/// Whether the date and time fields captured by [match] differ from [wallClock], which was parsed from them.
///
/// `DateTime.parse` rolls out-of-range fields over (month 13 becomes January of the next year),
/// so the written fields are compared with the parsed ones to detect them.
/// A field that is not written counts as 0.
bool _isRolledOver(RegExpMatch match, DateTime wallClock) {
  final written = [for (var i = 1; i <= 6; i++) int.parse(match[i] ?? '0')];
  final parsed = [
    wallClock.year,
    wallClock.month,
    wallClock.day,
    wallClock.hour,
    wallClock.minute,
    wallClock.second,
  ];
  return written.indexed.any((f) => f.$2 != parsed[f.$1]);
}

/// Throws the error for a [text] that is not a date-time.
Never _cannotInterpret(String text) =>
    throw UsageException('cannot interpret --at value: "$text"');

/// Parses [text], a local date or date-time, into an absolute time (UTC).
///
/// [text] is always local time, resolved with [offsetAt],
/// which returns the UTC offset in effect at a given instant.
///
/// The accepted forms are:
///
/// - `yyyy-mm-dd` (local 00:00:00)
/// - `yyyy-mm-dd`, then `T` or one space, then `HH:mm` or `HH:mm:ss`
///
/// The year is an unsigned 4-digit year, and the `-` and `:` separators are required.
/// Offsets (`Z`, `+hh:mm`, `-hh:mm` and the like), fractional seconds
/// and surrounding whitespace are not accepted.
/// A text that does not have an accepted form,
/// or whose date or time fields are out of range,
/// throws [UsageException].
/// A local time that does not exist (skipped by a DST gap) throws [UsageException].
/// A local time that occurs twice (a DST overlap) resolves to the earlier instant.
/// A time in the past is not rejected.
DateTime parseAt(
  String text, {
  Duration Function(DateTime utc) offsetAt = _systemOffsetAt,
}) {
  final match = _accepted.firstMatch(text) ?? _cannotInterpret(text);
  final local = match[4] == null ? '${text}T00:00' : text;
  final wallClock = DateTime.parse('${local}Z');
  if (_isRolledOver(match, wallClock)) _cannotInterpret(text);
  final instant = _resolveLocal(wallClock, offsetAt);
  if (instant == null) {
    throw UsageException('local time does not exist: $text');
  }
  return instant;
}

/// Resolves [wallClock] (the local time read as a UTC value) to an absolute instant.
///
/// The offsets in effect a day before and after are the candidates; a candidate is valid
/// when [offsetAt] returns the same offset at the instant it produces.
/// Returns the earliest valid instant, or `null` when the local time does not exist.
DateTime? _resolveLocal(
  DateTime wallClock,
  Duration Function(DateTime utc) offsetAt,
) {
  // Assumes at most one offset transition within a day of the local time,
  // so the offsets a day before and after cover every offset that can apply.
  const day = Duration(days: 1);
  final candidates = {
    offsetAt(wallClock.subtract(day)),
    offsetAt(wallClock.add(day)),
  };
  final instants = [
    for (final o in candidates)
      if (offsetAt(wallClock.subtract(o)) == o) wallClock.subtract(o),
  ]..sort();
  return instants.isEmpty ? null : instants.first;
}
