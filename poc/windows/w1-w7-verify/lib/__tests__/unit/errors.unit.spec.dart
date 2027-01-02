// src: lib/__tests__/unit/errors.unit.spec.dart
// @(#) : unit tests for the exception types and Hresult codes in errors.dart
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';

// helpers
import 'package:w1_w7_verify/environment/notification_environment.dart';

// internal helpers

/// Attempt count passed to DuplicateTagException.
const int _attempts = 5;

/// Message passed to UsageException, StorageException and NotFoundException.
const String _message = 'bad input';

/// Reason of a registry failure that has a Win32 error (RegistryException normal cases).
const String _accessDeniedReason = 'access denied';

/// Win32 error code ERROR_ACCESS_DENIED (RegistryException normal cases).
const int _accessDeniedCode = 5;

/// Reason of a registry failure that is not an OS error (RegistryException without a code).
const String _unknownSettingReason = 'unknown notification setting: 99';

/// Reason carried by the failed availability in the toString case.
const String _reason = 'not registered';

/// Failed availability with a reason (UnavailableException cases).
const Availability _unavailable = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: _reason,
);

/// Failed availability without a reason (UnavailableException edge case).
const Availability _unavailableWithoutReason = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
);

/// RegistryException with a Win32 code, shared by the toString and retention tables.
const RegistryException _accessDenied = RegistryException(
  _accessDeniedReason,
  win32Code: _accessDeniedCode,
);

/// toString cases: (ID branch, title, exception, expected whole string).
const List<(String, String, Object, String)> _toStringCases = [
  (
    '01',
    'DuplicateTagException(attempts: 5) は試行回数を含む',
    DuplicateTagException(attempts: _attempts),
    'DuplicateTagException: Tag was duplicated in all 5 attempts',
  ),
  (
    '02',
    'UsageException("bad input") は型名とメッセージである',
    UsageException(_message),
    'UsageException: bad input',
  ),
  (
    '03',
    'StorageException("bad input") は型名とメッセージである',
    StorageException(_message),
    'StorageException: bad input',
  ),
  (
    '04',
    'NotFoundException("bad input") は型名とメッセージである',
    NotFoundException(_message),
    'NotFoundException: bad input',
  ),
  (
    '05',
    'RegistryException("access denied", win32Code: 5) は型名と理由と Win32 コードである',
    _accessDenied,
    'RegistryException: access denied (Win32 code 5)',
  ),
  (
    '06',
    'ScheduleException(0x80070057) は小文字 16 進の HRESULT を含む',
    ScheduleException(Hresult.invalidArgument),
    'ScheduleException: 0x80070057',
  ),
  (
    '07',
    'UnavailableException(reason: "not registered") は availability の reason を含む',
    UnavailableException(_unavailable),
    'UnavailableException: not registered',
  ),
];

/// toString boundary cases: (ID branch, title, exception, expected whole string).
const List<(String, String, Object, String)> _toStringEdgeCases = [
  (
    '01',
    'RegistryException("unknown notification setting: 99") はコードが無ければ型名と理由だけである',
    RegistryException(_unknownSettingReason),
    'RegistryException: unknown notification setting: 99',
  ),
  (
    '02',
    'RegistryException("access denied", win32Code: 0) はコード 0 も省略せずに含む',
    RegistryException(_accessDeniedReason, win32Code: 0),
    'RegistryException: access denied (Win32 code 0)',
  ),
  (
    '03',
    'UnavailableException(reason: null) は reason が null なら文字列 null を含む',
    UnavailableException(_unavailableWithoutReason),
    'UnavailableException: null',
  ),
];

/// Retention cases: (ID branch, title, exception, retained value(s), matcher for them).
final List<(String, String, Object, Object?, Matcher)> _retentionCases = () {
  const duplicate = DuplicateTagException(attempts: _attempts);
  const usage = UsageException(_message);
  const storage = StorageException(_message);
  const notFound = NotFoundException(_message);
  const schedule = ScheduleException(Hresult.tooManyToasts);
  const unavailable = UnavailableException(_unavailable);
  return <(String, String, Object, Object?, Matcher)>[
    (
      '01',
      'DuplicateTagException(attempts: 5) は attempts 5 を保持する',
      duplicate,
      duplicate.attempts,
      equals(_attempts),
    ),
    (
      '02',
      'UsageException("bad input") は message "bad input" を保持する',
      usage,
      usage.message,
      equals(_message),
    ),
    (
      '03',
      'StorageException("bad input") は message "bad input" を保持する',
      storage,
      storage.message,
      equals(_message),
    ),
    (
      '04',
      'NotFoundException("bad input") は message "bad input" を保持する',
      notFound,
      notFound.message,
      equals(_message),
    ),
    (
      '05',
      'RegistryException("access denied", win32Code: 5) は message "access denied" と win32Code 5 を保持する',
      _accessDenied,
      [_accessDenied.message, _accessDenied.win32Code],
      equals([_accessDeniedReason, _accessDeniedCode]),
    ),
    (
      '06',
      'ScheduleException(0x80070718) は hresult 0x80070718 を保持する',
      schedule,
      schedule.hresult,
      equals(Hresult.tooManyToasts),
    ),
    (
      '07',
      'UnavailableException(availability) は渡した availability と同一のオブジェクトを保持する',
      unavailable,
      unavailable.availability,
      same(_unavailable),
    ),
  ];
}();

/// Hresult cases: (ID branch, constant name, constant, expected HRESULT value).
const List<(String, String, int, int)> _hresultCases = [
  ('01', 'invalidArgument', Hresult.invalidArgument, 0x80070057),
  ('02', 'tooManyToasts', Hresult.tooManyToasts, 0x80070718),
];

/// Tests for the exception types and Hresult codes of errors.dart.
void main() {
  /// The shared exception types: toString formats, retained values, the Exception
  /// interface, and the HRESULT constants.
  group('T-WDV-ERR: errors', () {
    group('Given: 内容を持つ例外', () {
      group('When: toString を呼ぶ', () {
        group('Then: [N-025-01] - 型名と内容を返す', () {
          for (final (branch, title, error, expected) in _toStringCases) {
            test('[Normal] T-WDV-ERR-01-$branch: $title -> "$expected"', () {
              expect(error.toString(), expected);
            });
          }
        });
      });
    });

    group('Given: コードが無いか 0、または reason が null の例外', () {
      group('When: toString を呼ぶ', () {
        group('Then: [N-025-01] - 型名と内容を返す', () {
          for (final (branch, title, error, expected) in _toStringEdgeCases) {
            test('[Edge] T-WDV-ERR-02-$branch: $title -> "$expected"', () {
              expect(error.toString(), expected);
            });
          }
        });
      });
    });

    group('Given: 値を指定して作った例外', () {
      group('When: 保持する値を読む', () {
        group('Then: [N-025-01] - Exception を実装し指定した値を返す', () {
          for (final (branch, title, error, retained, matcher)
              in _retentionCases) {
            test('[Normal] T-WDV-ERR-03-$branch: $title', () {
              expect(error, isA<Exception>());
              expect(retained, matcher);
            });
          }
        });
      });
    });

    group('Given: win32Code を省略して作った RegistryException', () {
      group('When: 保持する値を読む', () {
        group('Then: [N-025-01] - win32Code が null である', () {
          test('[Edge] T-WDV-ERR-04: message を保持し win32Code は null である', () {
            const error = RegistryException(_unknownSettingReason);
            expect(error.message, _unknownSettingReason);
            expect(error.win32Code, isNull);
          });
        });
      });
    });

    group('Given: Hresult の定数', () {
      group('When: 値を参照する', () {
        group('Then: [N-025-01] - OS の HRESULT の値である', () {
          for (final (branch, name, actual, expected) in _hresultCases) {
            test('[Normal] T-WDV-ERR-05-$branch: $name の値は HRESULT と一致する '
                '(-> 0x${expected.toRadixString(16)})', () {
              expect(actual, expected);
            });
          }
        });
      });
    });
  });
}
