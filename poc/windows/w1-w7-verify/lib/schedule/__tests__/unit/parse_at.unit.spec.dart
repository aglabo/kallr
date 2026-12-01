// src: lib/schedule/__tests__/unit/parse_at.unit.spec.dart
// @(#) : unit tests for parseAt
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/schedule/parse_at.dart';

// internal helpers

// constants

/// Inputs without an offset with an out-of-range field, keyed by branch (T-WDV-ATP-32).
const _outOfRangeLocalInputs = [
  ('01', '2026-00-15T09:30:00'),
  ('02', '2026-13-15T09:30:00'),
  ('03', '2026-11-00T09:30:00'),
  ('04', '2026-12-32T09:30:00'),
  ('05', '2026-11-22T24:00:00'),
  ('06', '2026-11-22T09:60:00'),
  ('07', '2026-11-22T09:30:60'),
];

/// Inputs without an offset at the valid field limits and their instant at +00:00, keyed by branch (T-WDV-ATP-33).
final _boundaryLocalInputs = [
  ('01', '2026-01-15T09:30:00', DateTime.utc(2026, 1, 15, 9, 30)),
  ('02', '2026-12-15T09:30:00', DateTime.utc(2026, 12, 15, 9, 30)),
  ('03', '2026-11-01T09:30:00', DateTime.utc(2026, 11, 1, 9, 30)),
  ('04', '2026-12-31T09:30:00', DateTime.utc(2026, 12, 31, 9, 30)),
  ('05', '2026-11-22T23:00:00', DateTime.utc(2026, 11, 22, 23)),
  ('06', '2026-11-22T09:59:00', DateTime.utc(2026, 11, 22, 9, 59)),
  ('07', '2026-11-22T09:30:59', DateTime.utc(2026, 11, 22, 9, 30, 59)),
  ('08', '2026-11-22T00:00', DateTime.utc(2026, 11, 22)),
  ('09', '2026-12-31T23:59:59', DateTime.utc(2026, 12, 31, 23, 59, 59)),
];

/// Leap days of leap years without an offset and their instant at +00:00, keyed by branch (T-WDV-ATP-34).
final _leapDayInputs = [
  ('01', '2024-02-29T09:30:00', DateTime.utc(2024, 2, 29, 9, 30)),
  ('02', '2000-02-29T09:30:00', DateTime.utc(2000, 2, 29, 9, 30)),
];

/// February 29 of non-leap years without an offset, keyed by branch (T-WDV-ATP-35).
const _nonLeapDayInputs = [
  ('01', '2026-02-29T09:30:00'),
  ('02', '2100-02-29T09:30:00'),
];

/// A `T`-separated `HH:mm` time without an offset and its instant at +00:00, keyed by branch (T-WDV-ATP-36).
final _localTimeFormatInputs = [
  ('01', '2026-11-22T09:30', DateTime.utc(2026, 11, 22, 9, 30)),
];

/// Date-times separated by a single space and their instant at +00:00, keyed by branch (T-WDV-ATP-52).
final _spaceSeparatedInputs = [
  ('01', '2026-11-22 09:30', DateTime.utc(2026, 11, 22, 9, 30)),
  ('02', '2026-11-22 09:30:15', DateTime.utc(2026, 11, 22, 9, 30, 15)),
];

/// Date-times missing a `-` or `:` separator that parseAt rejects, keyed by branch (T-WDV-ATP-47).
const _missingSeparatorInputs = [
  ('01', '20261122'),
  ('02', '20261122T093000'),
  ('03', '2026-1122T09:30'),
  ('04', '202611-22T09:30'),
  ('05', '2026-11-22T0930'),
  ('06', '2026-11-22T09:3000'),
];

/// Date-times with fractional seconds that parseAt rejects, keyed by branch (T-WDV-ATP-49).
const _fractionalSecondInputs = [
  ('01', '2026-11-22T09:30:15.500'),
  ('02', '2026-11-22T09:30:15.123456'),
  ('04', '2026-11-22T09:30:15,5'),
];

/// Date-times with surrounding whitespace that parseAt rejects, keyed by branch (T-WDV-ATP-37).
const _rejectedWhitespaceInputs = [
  ('01', ' 2026-11-22T09:30:00'),
  ('02', '2026-11-22T09:30:00  '),
  ('03', '2026-11-22T09:30:00\n'),
];

/// Inputs with a rejected separator or trailing space, keyed by branch (T-WDV-ATP-51).
const _rejectedSeparatorInputs = [
  ('01', '2026-11-22T09:30 '),
  ('02', '2026-11-22 '),
  ('03', '2026-11-22  09:30'),
  ('04', '2026-11-22t09:30'),
];

/// Wall-clock times away from DST transitions and the same time in the system zone, keyed by branch (T-WDV-ATP-39).
final _systemLocalInputs = [
  ('01', '2026-01-15T12:00:00', DateTime(2026, 1, 15, 12)),
  ('02', '2026-07-15T12:00:00', DateTime(2026, 7, 15, 12)),
];

/// Local times skipped by the Central European DST start, keyed by branch (T-WDV-ATP-40).
const _cetGapInputs = [
  ('01', '2026-03-29T02:00:00'),
  ('02', '2026-03-29T02:30:00'),
  ('03', '2026-03-29T02:59:59'),
];

/// Valid local times next to the Central European DST start and their instant, keyed by branch (T-WDV-ATP-41).
final _cetGapNeighbourInputs = [
  ('01', '2026-03-29T01:59:59', DateTime.utc(2026, 3, 29, 0, 59, 59)),
  ('02', '2026-03-29T03:00:00', DateTime.utc(2026, 3, 29, 1)),
];

/// Local times repeated by the Central European DST end and their earlier instant, keyed by branch (T-WDV-ATP-42).
final _cetOverlapInputs = [
  ('01', '2026-10-25T02:00:00', DateTime.utc(2026, 10, 25)),
  ('02', '2026-10-25T02:30:00', DateTime.utc(2026, 10, 25, 0, 30)),
  ('03', '2026-10-25T02:59:59', DateTime.utc(2026, 10, 25, 0, 59, 59)),
];

/// Inputs with a signed year or a year of 5 or more digits, keyed by branch (T-WDV-ATP-45).
const _longYearInputs = [
  ('02', '120026-11-22T09:30'),
  ('05', '12026-11-22T09:30'),
  ('07', '+002026-11-22T09:30'),
  ('08', '-2026-02-28T09:30'),
  ('09', '+0020261122T0930'),
  ('11', '100010-11-22'),
  ('12', '+2026-11-22T09:30'),
];

/// Inputs without an offset whose time has no minutes, keyed by branch (T-WDV-ATP-46).
const _localHourOnlyInputs = [
  ('01', '2026-11-22T00'),
  ('02', '2026-11-22 00'),
  ('03', '2026-11-22T00 '),
  ('04', '20261122T00'),
  ('05', '2026-11-22T09'),
];

/// Date-times and dates with an offset, all of which parseAt rejects, keyed by branch (T-WDV-ATP-54).
const _offsetInputs = [
  ('01', '2026-11-22T09:30:00+09:00'),
  ('02', '2026-11-22T00:30:00Z'),
  ('03', '2026-11-22T09:30:00z'),
  ('04', '2026-11-22T09:30:00-05:00'),
  ('05', '2026-11-22 09:30:15+09:00'),
  ('06', '2026-11-22T09:30+0900'),
  ('07', '2026-11-22T09:30+09'),
  ('08', '2026-11-22T09:30 Z'),
  ('09', '2026-11-22Z'),
  ('10', '2026-11-22+09:00'),
  ('11', '2026-11-22T09:30+00:00'),
  ('12', '2026-11-22T09:30+99:99'),
  ('13', '2026-11-22T09:30 +09:00'),
];

// functions

/// Builds a fixed UTC offset provider so the test does not depend on the machine's time zone.
///
/// - [offset]: the offset the provider returns (e.g. `Duration(hours: 9)` for +09:00).
///
/// Returns a provider that ignores its argument and always returns [offset].
Duration Function(DateTime) _fixedOffset(Duration offset) =>
    (_) => offset;

/// The instant US Eastern time switches to daylight time (2026-03-08 02:00 EST = 07:00Z).
final _nyDstStart = DateTime.utc(2026, 3, 8, 7);

/// The instant US Eastern time switches back to standard time (2026-11-01 02:00 EDT = 06:00Z).
final _nyDstEnd = DateTime.utc(2026, 11, 1, 6);

/// US Eastern UTC offset provider covering the 2026 transitions.
///
/// - [utc]: the instant to look up.
///
/// Returns -04:00 from [_nyDstStart] up to (not including) [_nyDstEnd], otherwise -05:00.
Duration _nyOffsetAt(DateTime utc) =>
    !utc.isBefore(_nyDstStart) && utc.isBefore(_nyDstEnd)
    ? const Duration(hours: -4)
    : const Duration(hours: -5);

/// The instant Central European time switches to summer time (2026-03-29 02:00 CET = 01:00Z).
final _cetDstStart = DateTime.utc(2026, 3, 29, 1);

/// The instant Central European time switches back to standard time (2026-10-25 03:00 CEST = 01:00Z).
final _cetDstEnd = DateTime.utc(2026, 10, 25, 1);

/// Central European UTC offset provider (a positive-offset DST zone) covering the 2026 transitions.
///
/// - [utc]: the instant to look up.
///
/// Returns +02:00 from [_cetDstStart] up to (not including) [_cetDstEnd], otherwise +01:00.
Duration _cetOffsetAt(DateTime utc) =>
    !utc.isBefore(_cetDstStart) && utc.isBefore(_cetDstEnd)
    ? const Duration(hours: 2)
    : const Duration(hours: 1);

/// Tests for parseAt.
void main() {
  group('parseAt', () {
    /// parseAt contract: a date or date-time is resolved as local time, and a value with an offset is rejected.
    group('T-WDV-ATP: parseAt', () {
      group('When: 正常系', () {
        test('[Normal] T-WDV-ATP-05: オフセット無しの文字列をローカル時刻として解決する', () {
          final at = parseAt(
            '2026-11-22T09:30:00',
            offsetAt: _fixedOffset(const Duration(hours: 9)),
          );
          expect(at, DateTime.utc(2026, 11, 22, 0, 30));
        });

        test('[Normal] T-WDV-ATP-06: ローカルのオフセットに従い、JST を仮定しない', () {
          final at = parseAt(
            '2026-11-22T09:30:00',
            offsetAt: _fixedOffset(const Duration(hours: -5)),
          );
          expect(at, DateTime.utc(2026, 11, 22, 14, 30));
        });

        test(
          '[Normal] T-WDV-ATP-07: 日付のみは、ローカルの 00:00:00 として解決する (+09:00)',
          () {
            final at = parseAt(
              '2026-11-22',
              offsetAt: _fixedOffset(const Duration(hours: 9)),
            );
            expect(at, DateTime.utc(2026, 11, 21, 15));
          },
        );

        test('[Normal] T-WDV-ATP-08: 日付のみは、ローカルのオフセットに従う (-05:00)', () {
          final at = parseAt(
            '2026-11-22',
            offsetAt: _fixedOffset(const Duration(hours: -5)),
          );
          expect(at, DateTime.utc(2026, 11, 22, 5));
        });

        test('[Normal] T-WDV-ATP-24: 切り替えと無関係な夏の時刻は 1 つの瞬間に決まる (-04:00)', () {
          final at = parseAt('2026-07-01T12:00:00', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 7, 1, 16));
        });

        test('[Normal] T-WDV-ATP-27: 進みの日の日付のみは、標準時の 00:00:00 になる', () {
          final at = parseAt('2026-03-08', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 3, 8, 5));
        });

        test('[Normal] T-WDV-ATP-28: 戻りの日の日付のみは、夏時間の 00:00:00 になる', () {
          final at = parseAt('2026-11-01', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 4));
        });

        for (final (branch, input, expected) in _localTimeFormatInputs) {
          test(
            '[Normal] T-WDV-ATP-36-$branch: parseAt($input) -> $expected',
            () {
              expect(
                parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                expected,
              );
            },
          );
        }

        for (final (branch, input, expected) in _spaceSeparatedInputs) {
          test(
            '[Normal] T-WDV-ATP-52-$branch: parseAt($input) -> $expected',
            () {
              expect(
                parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                expected,
              );
            },
          );
        }

        for (final (branch, input, local) in _systemLocalInputs) {
          test(
            '[Normal] T-WDV-ATP-39-$branch: offsetAt の省略時は $input をシステムのローカル時刻として解決する',
            () {
              expect(parseAt(input), local.toUtc());
            },
          );
        }
      });

      group('When: 異常系', () {
        test('[Error] T-WDV-ATP-09: 解釈できない文字列は UsageException を投げる', () {
          expect(() => parseAt('tomorrow'), throwsA(isA<UsageException>()));
        });

        test('[Error] T-WDV-ATP-10: 空文字は UsageException を投げる', () {
          expect(() => parseAt(''), throwsA(isA<UsageException>()));
        });

        test('[Error] T-WDV-ATP-11: 13 月 45 日は UsageException を投げる', () {
          expect(
            () => parseAt(
              '2026-13-45T09:30:00',
              offsetAt: _fixedOffset(const Duration(hours: 9)),
            ),
            throwsA(isA<UsageException>()),
          );
        });

        test(
          '[Error] T-WDV-ATP-12: 存在しない時刻 (夏時間の飛び越し) は UsageException を投げる',
          () {
            expect(
              () => parseAt('2026-03-08T02:30:00', offsetAt: _nyOffsetAt),
              throwsA(
                isA<UsageException>().having(
                  (e) => e.message,
                  'message',
                  'local time does not exist: 2026-03-08T02:30:00',
                ),
              ),
            );
          },
        );

        test(
          '[Error] T-WDV-ATP-21: 存在しない時間帯の先頭 02:00:00 は UsageException を投げる',
          () {
            expect(
              () => parseAt('2026-03-08T02:00:00', offsetAt: _nyOffsetAt),
              throwsA(isA<UsageException>()),
            );
          },
        );

        test(
          '[Error] T-WDV-ATP-22: 存在しない時間帯の末尾 02:59:59 は UsageException を投げる',
          () {
            expect(
              () => parseAt('2026-03-08T02:59:59', offsetAt: _nyOffsetAt),
              throwsA(isA<UsageException>()),
            );
          },
        );

        test('[Error] T-WDV-ATP-25: 存在しない暦の日付のみは UsageException を投げる', () {
          expect(
            () => parseAt(
              '2026-02-30',
              offsetAt: _fixedOffset(const Duration(hours: 9)),
            ),
            throwsA(isA<UsageException>()),
          );
        });

        test(
          '[Error] T-WDV-ATP-31: 末尾がオフセットに見える 2026-1122 は UsageException を投げる',
          () {
            expect(() => parseAt('2026-1122'), throwsA(isA<UsageException>()));
          },
        );

        for (final (branch, input) in _outOfRangeLocalInputs) {
          test(
            '[Error] T-WDV-ATP-32-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _nonLeapDayInputs) {
          test(
            '[Error] T-WDV-ATP-35-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _rejectedSeparatorInputs) {
          test(
            '[Error] T-WDV-ATP-51-$branch: parseAt(${Uri.encodeComponent(input)}) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _rejectedWhitespaceInputs) {
          test(
            '[Error] T-WDV-ATP-37-$branch: parseAt(${Uri.encodeComponent(input)}) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _longYearInputs) {
          test(
            '[Error] T-WDV-ATP-45-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _localHourOnlyInputs) {
          test(
            '[Error] T-WDV-ATP-46-$branch: parseAt(${Uri.encodeComponent(input)}) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _missingSeparatorInputs) {
          test(
            '[Error] T-WDV-ATP-47-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _fractionalSecondInputs) {
          test(
            '[Error] T-WDV-ATP-49-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }

        for (final (branch, input) in _offsetInputs) {
          test(
            '[Error] T-WDV-ATP-54-$branch: parseAt(${Uri.encodeComponent(input)}) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
                throwsA(
                  isA<UsageException>().having(
                    (e) => e.message,
                    'message',
                    'cannot interpret --at value: "$input"',
                  ),
                ),
              );
            },
          );
        }

        for (final (branch, input) in _cetGapInputs) {
          test(
            '[Error] T-WDV-ATP-40-$branch: parseAt($input) -> UsageException',
            () {
              expect(
                () => parseAt(input, offsetAt: _cetOffsetAt),
                throwsA(isA<UsageException>()),
              );
            },
          );
        }
      });

      group('When: エッジケース', () {
        test('[Edge] T-WDV-ATP-13: 夏時間の戻りで曖昧な時刻は早いほうの瞬間を使う', () {
          final at = parseAt('2026-11-01T01:30:00', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 5, 30));
        });

        test('[Edge] T-WDV-ATP-15: 過去の時刻を検査せず同じ瞬間を返す', () {
          final at = parseAt(
            '2000-01-01T00:00:00',
            offsetAt: _fixedOffset(Duration.zero),
          );
          expect(at, DateTime.utc(2000, 1, 1));
        });

        test('[Edge] T-WDV-ATP-16: 曖昧になる直前の 00:59:59 は曖昧でない', () {
          final at = parseAt('2026-11-01T00:59:59', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 4, 59, 59));
        });

        test('[Edge] T-WDV-ATP-17: 曖昧な時間帯の先頭 01:00:00 は早いほうを使う', () {
          final at = parseAt('2026-11-01T01:00:00', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 5));
        });

        test('[Edge] T-WDV-ATP-18: 曖昧な時間帯の末尾 01:59:59 は早いほうを使う', () {
          final at = parseAt('2026-11-01T01:59:59', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 5, 59, 59));
        });

        test('[Edge] T-WDV-ATP-19: 曖昧でなくなる 02:00:00 は標準時の瞬間になる', () {
          final at = parseAt('2026-11-01T02:00:00', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 11, 1, 7));
        });

        test('[Edge] T-WDV-ATP-20: 存在しなくなる直前の 01:59:59 は有効である', () {
          final at = parseAt('2026-03-08T01:59:59', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 3, 8, 6, 59, 59));
        });

        test('[Edge] T-WDV-ATP-23: 存在し直す 03:00:00 は有効である', () {
          final at = parseAt('2026-03-08T03:00:00', offsetAt: _nyOffsetAt);
          expect(at, DateTime.utc(2026, 3, 8, 7));
        });

        for (final (branch, input, expected) in _boundaryLocalInputs) {
          test('[Edge] T-WDV-ATP-33-$branch: parseAt($input) -> $expected', () {
            expect(
              parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
              expected,
            );
          });
        }

        for (final (branch, input, expected) in _leapDayInputs) {
          test('[Edge] T-WDV-ATP-34-$branch: parseAt($input) -> $expected', () {
            expect(
              parseAt(input, offsetAt: _fixedOffset(Duration.zero)),
              expected,
            );
          });
        }

        for (final (branch, input, expected) in _cetGapNeighbourInputs) {
          test('[Edge] T-WDV-ATP-41-$branch: parseAt($input) -> $expected', () {
            expect(parseAt(input, offsetAt: _cetOffsetAt), expected);
          });
        }

        for (final (branch, input, expected) in _cetOverlapInputs) {
          test('[Edge] T-WDV-ATP-42-$branch: parseAt($input) -> $expected', () {
            expect(parseAt(input, offsetAt: _cetOffsetAt), expected);
          });
        }
      });
    });
  });
}
