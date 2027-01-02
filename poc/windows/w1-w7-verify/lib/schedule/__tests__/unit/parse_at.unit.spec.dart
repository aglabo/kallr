// src: lib/schedule/__tests__/unit/parse_at.unit.spec.dart
// @(#) : unit tests for parseAt
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:convert';

import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/schedule/parse_at.dart';

// internal helpers

// types

/// A UTC offset provider, as `offsetAt` of parseAt.
typedef _OffsetAt = Duration Function(DateTime utc);

/// An input that parseAt accepts at a fixed offset.
typedef _Accepted = ({
  String branch,
  String kind,
  String input,
  int hours,
  DateTime expected,
});

/// An input resolved in a zone with DST.
typedef _Resolved = ({
  String branch,
  String kind,
  String input,
  DateTime expected,
});

// constants

/// Accepted forms at a fixed offset (T-WDV-ATP-01).
final List<_Accepted> _acceptedForms = [
  (
    branch: '01',
    kind: 'Normal',
    input: '2026-11-22T09:30:00',
    hours: 9,
    expected: DateTime.utc(2026, 11, 22, 0, 30),
  ),
  // The offset in effect is used; JST is not assumed.
  (
    branch: '02',
    kind: 'Normal',
    input: '2026-11-22T09:30:00',
    hours: -5,
    expected: DateTime.utc(2026, 11, 22, 14, 30),
  ),
  // A date alone is local 00:00:00.
  (
    branch: '03',
    kind: 'Normal',
    input: '2026-11-22',
    hours: 9,
    expected: DateTime.utc(2026, 11, 21, 15),
  ),
  (
    branch: '04',
    kind: 'Normal',
    input: '2026-11-22',
    hours: -5,
    expected: DateTime.utc(2026, 11, 22, 5),
  ),
  (
    branch: '05',
    kind: 'Normal',
    input: '2026-11-22T09:30',
    hours: 0,
    expected: DateTime.utc(2026, 11, 22, 9, 30),
  ),
  (
    branch: '06',
    kind: 'Normal',
    input: '2026-11-22 09:30',
    hours: 0,
    expected: DateTime.utc(2026, 11, 22, 9, 30),
  ),
  (
    branch: '07',
    kind: 'Normal',
    input: '2026-11-22 09:30:15',
    hours: 0,
    expected: DateTime.utc(2026, 11, 22, 9, 30, 15),
  ),
];

/// Accepted values at the limits, at +00:00 (T-WDV-ATP-02).
final List<_Accepted> _acceptedLimits = [
  for (final (branch, input, expected) in [
    ('01', '2026-01-15T09:30:00', DateTime.utc(2026, 1, 15, 9, 30)),
    ('02', '2026-12-15T09:30:00', DateTime.utc(2026, 12, 15, 9, 30)),
    ('03', '2026-11-01T09:30:00', DateTime.utc(2026, 11, 1, 9, 30)),
    ('04', '2026-12-31T09:30:00', DateTime.utc(2026, 12, 31, 9, 30)),
    ('05', '2026-11-22T23:00:00', DateTime.utc(2026, 11, 22, 23)),
    ('06', '2026-11-22T09:59:00', DateTime.utc(2026, 11, 22, 9, 59)),
    ('07', '2026-11-22T09:30:59', DateTime.utc(2026, 11, 22, 9, 30, 59)),
    ('08', '2026-11-22T00:00', DateTime.utc(2026, 11, 22)),
    ('09', '2026-12-31T23:59:59', DateTime.utc(2026, 12, 31, 23, 59, 59)),
    // Leap days of leap years.
    ('10', '2024-02-29T09:30:00', DateTime.utc(2024, 2, 29, 9, 30)),
    ('11', '2000-02-29T09:30:00', DateTime.utc(2000, 2, 29, 9, 30)),
    // A time in the past is not rejected.
    ('12', '2000-01-01T00:00:00', DateTime.utc(2000)),
    // The lowest and highest 4-digit years.
    ('13', '0000-01-01', DateTime.utc(0)),
    ('14', '9999-12-31T23:59:59', DateTime.utc(9999, 12, 31, 23, 59, 59)),
  ])
    (branch: branch, kind: 'Edge', input: input, hours: 0, expected: expected),
];

/// Wall-clock times away from DST transitions and the same time in the system zone (T-WDV-ATP-03).
final _systemLocalInputs = [
  ('01', '2026-01-15T12:00:00', DateTime(2026, 1, 15, 12)),
  ('02', '2026-07-15T12:00:00', DateTime(2026, 7, 15, 12)),
];

/// Times around the 2026 US Eastern transitions (T-WDV-ATP-04).
final List<_Resolved> _nyResolved = [
  (
    branch: '01',
    kind: 'Normal',
    input: '2026-07-01T12:00:00',
    expected: DateTime.utc(2026, 7, 1, 16),
  ),
  // A date alone on a transition day resolves with the offset in effect at 00:00.
  (
    branch: '02',
    kind: 'Normal',
    input: '2026-03-08',
    expected: DateTime.utc(2026, 3, 8, 5),
  ),
  (
    branch: '03',
    kind: 'Normal',
    input: '2026-11-01',
    expected: DateTime.utc(2026, 11, 1, 4),
  ),
  // Next to the skipped hour.
  (
    branch: '04',
    kind: 'Edge',
    input: '2026-03-08T01:59:59',
    expected: DateTime.utc(2026, 3, 8, 6, 59, 59),
  ),
  (
    branch: '05',
    kind: 'Edge',
    input: '2026-03-08T03:00:00',
    expected: DateTime.utc(2026, 3, 8, 7),
  ),
  // The repeated hour resolves to the earlier instant.
  (
    branch: '06',
    kind: 'Edge',
    input: '2026-11-01T00:59:59',
    expected: DateTime.utc(2026, 11, 1, 4, 59, 59),
  ),
  (
    branch: '07',
    kind: 'Edge',
    input: '2026-11-01T01:00:00',
    expected: DateTime.utc(2026, 11, 1, 5),
  ),
  (
    branch: '08',
    kind: 'Edge',
    input: '2026-11-01T01:30:00',
    expected: DateTime.utc(2026, 11, 1, 5, 30),
  ),
  (
    branch: '09',
    kind: 'Edge',
    input: '2026-11-01T01:59:59',
    expected: DateTime.utc(2026, 11, 1, 5, 59, 59),
  ),
  (
    branch: '10',
    kind: 'Edge',
    input: '2026-11-01T02:00:00',
    expected: DateTime.utc(2026, 11, 1, 7),
  ),
];

/// Times around the 2026 Central European transitions (T-WDV-ATP-06).
final List<_Resolved> _cetResolved = [
  for (final (branch, input, expected) in [
    // Next to the skipped hour.
    ('01', '2026-03-29T01:59:59', DateTime.utc(2026, 3, 29, 0, 59, 59)),
    ('02', '2026-03-29T03:00:00', DateTime.utc(2026, 3, 29, 1)),
    // The repeated hour resolves to the earlier instant.
    ('03', '2026-10-25T02:00:00', DateTime.utc(2026, 10, 25)),
    ('04', '2026-10-25T02:30:00', DateTime.utc(2026, 10, 25, 0, 30)),
    ('05', '2026-10-25T02:59:59', DateTime.utc(2026, 10, 25, 0, 59, 59)),
  ])
    (branch: branch, kind: 'Edge', input: input, expected: expected),
];

/// Local times skipped by the US Eastern DST start (T-WDV-ATP-05).
const _nyGapInputs = [
  ('01', '2026-03-08T02:00:00'),
  ('02', '2026-03-08T02:30:00'),
  ('03', '2026-03-08T02:59:59'),
];

/// Local times skipped by the Central European DST start (T-WDV-ATP-07).
const _cetGapInputs = [
  ('01', '2026-03-29T02:00:00'),
  ('02', '2026-03-29T02:30:00'),
  ('03', '2026-03-29T02:59:59'),
];

/// Texts that do not have an accepted form (T-WDV-ATP-09).
const _badFormInputs = [
  ('01', 'tomorrow'),
  ('02', ''),
  // Missing separators.
  ('03', '2026-1122'),
  ('04', '20261122'),
  ('05', '20261122T093000'),
  ('06', '2026-1122T09:30'),
  ('07', '202611-22T09:30'),
  ('08', '2026-11-22T0930'),
  ('09', '2026-11-22T09:3000'),
  // Fractional seconds.
  ('10', '2026-11-22T09:30:15.500'),
  ('11', '2026-11-22T09:30:15.123456'),
  ('12', '2026-11-22T09:30:15,5'),
  // Surrounding whitespace and other separators.
  ('13', ' 2026-11-22T09:30:00'),
  ('14', '2026-11-22T09:30:00  '),
  ('15', '2026-11-22T09:30:00\n'),
  ('16', '2026-11-22T09:30:00\r\n'),
  ('17', '2026-11-22T09:30:00\t'),
  ('18', '2026-11-22 '),
  ('19', '2026-11-22  09:30'),
  ('20', '2026-11-22t09:30'),
  // Signed years and years of 5 or more digits.
  ('21', '120026-11-22T09:30'),
  ('22', '12026-11-22T09:30'),
  ('23', '+002026-11-22T09:30'),
  ('24', '-2026-02-28T09:30'),
  ('25', '+0020261122T0930'),
  ('26', '100010-11-22'),
  ('27', '+2026-11-22T09:30'),
  // No minutes.
  ('28', '2026-11-22T00'),
  ('29', '2026-11-22 00'),
  ('30', '2026-11-22T00 '),
  ('31', '20261122T00'),
  // Offsets.
  ('32', '2026-11-22T09:30:00+09:00'),
  ('33', '2026-11-22T00:30:00Z'),
  ('34', '2026-11-22T09:30:00z'),
  ('35', '2026-11-22T09:30:00-05:00'),
  ('36', '2026-11-22 09:30:15+09:00'),
  ('37', '2026-11-22T09:30+0900'),
  ('38', '2026-11-22T09:30+09'),
  ('39', '2026-11-22T09:30 Z'),
  ('40', '2026-11-22Z'),
  ('41', '2026-11-22+09:00'),
  ('42', '2026-11-22T09:30+00:00'),
  ('43', '2026-11-22T09:30+99:99'),
  ('44', '2026-11-22T09:30 +09:00'),
  // Full-width digits.
  ('45', '２０２６-11-22'),
];

/// Texts of an accepted form whose date or time field is out of range (T-WDV-ATP-10).
const _outOfRangeInputs = [
  ('01', '2026-00-15T09:30:00'),
  ('02', '2026-13-15T09:30:00'),
  ('03', '2026-11-00T09:30:00'),
  ('04', '2026-12-32T09:30:00'),
  ('05', '2026-11-22T24:00:00'),
  ('06', '2026-11-22T09:60:00'),
  ('07', '2026-11-22T09:30:60'),
  ('08', '2026-11-22 24:00'),
  // The 31st of a 30-day month.
  ('09', '2026-04-31'),
  ('10', '2026-11-31T00:00'),
  // Dates alone.
  ('11', '2026-13-01'),
  ('12', '2026-00-10'),
  ('13', '2026-11-00'),
  // February 29 and later of non-leap years.
  ('14', '2026-02-29T09:30:00'),
  ('15', '2100-02-29T09:30:00'),
  ('16', '2026-02-30'),
];

// functions

/// Builds a fixed UTC offset provider so the test does not depend on the machine's time zone.
///
/// - [offset]: the offset the provider returns (e.g. `Duration(hours: 9)` for +09:00).
///
/// Returns a provider that ignores its argument and always returns [offset].
_OffsetAt _fixedOffset(Duration offset) =>
    (_) => offset;

/// Offset provider of +00:00.
final _OffsetAt _utc = _fixedOffset(Duration.zero);

/// Builds the offset provider of a zone with one daylight period.
///
/// - [start], [end]: the instants the period starts (inclusive) and ends (exclusive).
/// - [standard], [daylight]: the offsets outside and inside the period, in hours.
///
/// Returns the provider.
_OffsetAt _dstZone(DateTime start, DateTime end, int standard, int daylight) =>
    (utc) => Duration(
      hours: !utc.isBefore(start) && utc.isBefore(end) ? daylight : standard,
    );

/// US Eastern offsets of 2026: 03-08 02:00 EST (07:00Z) to 11-01 02:00 EDT (06:00Z).
final _OffsetAt _nyOffsetAt = _dstZone(
  DateTime.utc(2026, 3, 8, 7),
  DateTime.utc(2026, 11, 1, 6),
  -5,
  -4,
);

/// Central European offsets of 2026 (a positive-offset DST zone):
/// 03-29 02:00 CET (01:00Z) to 10-25 03:00 CEST (01:00Z).
final _OffsetAt _cetOffsetAt = _dstZone(
  DateTime.utc(2026, 3, 29, 1),
  DateTime.utc(2026, 10, 25, 1),
  1,
  2,
);

/// A zone whose DST starts at local midnight: 2026-09-06 00:00 at -04:00 (04:00Z)
/// jumps to 01:00 at -03:00.
final _OffsetAt _midnightGapOffsetAt = _dstZone(
  DateTime.utc(2026, 9, 6, 4),
  DateTime.utc(2027, 4, 4, 3),
  -4,
  -3,
);

/// Returns [input] quoted, with control characters escaped, for a test name.
String _show(String input) => jsonEncode(input);

/// Matches a call that throws a [UsageException] with [message].
Matcher _throwsUsage(String message) =>
    throwsA(isA<UsageException>().having((e) => e.message, 'message', message));

/// Tests for parseAt.
void main() {
  /// parseAt contract: a date or date-time is resolved as local time, and a value with an offset is rejected.
  group('T-WDV-ATP: parseAt', () {
    /// The offset is injected and constant.
    group('Given: the local offset is fixed', () {
      group('When: an accepted form is parsed', () {
        group('Then: it is resolved as local time', () {
          for (final (:branch, :kind, :input, :hours, :expected)
              in _acceptedForms) {
            test(
              '[$kind] T-WDV-ATP-01-$branch: parseAt(${_show(input)}) at ${hours}h -> $expected',
              () {
                expect(
                  parseAt(
                    input,
                    offsetAt: _fixedOffset(Duration(hours: hours)),
                  ),
                  expected,
                );
              },
            );
          }
        });
      });

      group('When: a value at a limit is parsed', () {
        group('Then: it is accepted', () {
          for (final (:branch, :kind, :input, :hours, :expected)
              in _acceptedLimits) {
            test(
              '[$kind] T-WDV-ATP-02-$branch: parseAt(${_show(input)}) at ${hours}h -> $expected',
              () {
                expect(
                  parseAt(
                    input,
                    offsetAt: _fixedOffset(Duration(hours: hours)),
                  ),
                  expected,
                );
              },
            );
          }
        });
      });

      group('When: a text without an accepted form is parsed', () {
        group('Then: it is rejected as uninterpretable', () {
          for (final (branch, input) in _badFormInputs) {
            test(
              '[Error] T-WDV-ATP-09-$branch: parseAt(${_show(input)}) -> UsageException',
              () {
                expect(
                  () => parseAt(input, offsetAt: _utc),
                  _throwsUsage('cannot interpret --at value: "$input"'),
                );
              },
            );
          }
        });
      });

      group('When: a field is out of range', () {
        group('Then: it is rejected as uninterpretable', () {
          for (final (branch, input) in _outOfRangeInputs) {
            test(
              '[Error] T-WDV-ATP-10-$branch: parseAt(${_show(input)}) -> UsageException',
              () {
                expect(
                  () => parseAt(input, offsetAt: _utc),
                  _throwsUsage('cannot interpret --at value: "$input"'),
                );
              },
            );
          }
        });
      });
    });

    /// offsetAt is omitted.
    group('Given: offsetAt is omitted', () {
      group('When: a time away from DST transitions is parsed', () {
        group('Then: the system local time is used', () {
          for (final (branch, input, local) in _systemLocalInputs) {
            test(
              '[Normal] T-WDV-ATP-03-$branch: parseAt($input) -> ${local.toUtc()}',
              () {
                expect(parseAt(input), local.toUtc());
              },
            );
          }
        });
      });
    });

    /// A negative-offset zone with DST.
    group('Given: the US Eastern zone', () {
      group('When: an existing local time is parsed', () {
        group('Then: it resolves to one instant, the earlier one when it is repeated', () {
          for (final (:branch, :kind, :input, :expected) in _nyResolved) {
            test(
              '[$kind] T-WDV-ATP-04-$branch: parseAt($input) -> $expected',
              () {
                expect(parseAt(input, offsetAt: _nyOffsetAt), expected);
              },
            );
          }
        });
      });

      group('When: a skipped local time is parsed', () {
        group('Then: it is rejected as not existing', () {
          for (final (branch, input) in _nyGapInputs) {
            test(
              '[Error] T-WDV-ATP-05-$branch: parseAt($input) -> UsageException',
              () {
                expect(
                  () => parseAt(input, offsetAt: _nyOffsetAt),
                  _throwsUsage('local time does not exist: $input'),
                );
              },
            );
          }
        });
      });
    });

    /// A positive-offset zone with DST.
    group('Given: the Central European zone', () {
      group('When: an existing local time is parsed', () {
        group('Then: it resolves to one instant, the earlier one when it is repeated', () {
          for (final (:branch, :kind, :input, :expected) in _cetResolved) {
            test(
              '[$kind] T-WDV-ATP-06-$branch: parseAt($input) -> $expected',
              () {
                expect(parseAt(input, offsetAt: _cetOffsetAt), expected);
              },
            );
          }
        });
      });

      group('When: a skipped local time is parsed', () {
        group('Then: it is rejected as not existing', () {
          for (final (branch, input) in _cetGapInputs) {
            test(
              '[Error] T-WDV-ATP-07-$branch: parseAt($input) -> UsageException',
              () {
                expect(
                  () => parseAt(input, offsetAt: _cetOffsetAt),
                  _throwsUsage('local time does not exist: $input'),
                );
              },
            );
          }
        });
      });
    });

    /// The gap starts at 00:00, the time a date alone stands for.
    group('Given: a zone whose DST starts at local midnight', () {
      group('When: the date of the transition is parsed', () {
        group('Then: it is rejected as not existing', () {
          test('[Error] T-WDV-ATP-08: a date alone whose 00:00 is skipped is reported with the text as written', () {
            expect(
              () => parseAt('2026-09-06', offsetAt: _midnightGapOffsetAt),
              _throwsUsage('local time does not exist: 2026-09-06'),
            );
          });
        });
      });
    });
  });
}
