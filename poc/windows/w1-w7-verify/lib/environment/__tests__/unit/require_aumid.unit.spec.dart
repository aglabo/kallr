// src: lib/environment/__tests__/unit/require_aumid.unit.spec.dart
// @(#) : unit tests for requireAumid
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/require_aumid.dart';
import 'package:w1_w7_verify/errors.dart';

// internal helpers

/// Matches a call rejected as a usage error.
final _throwsUsageException = throwsA(isA<UsageException>());

/// Matches a call rejected for an empty AUMID, not for its characters.
final _throwsEmptyAumid = throwsA(
  isA<UsageException>().having(
    (e) => e.message,
    'message',
    'AUMID must not be empty',
  ),
);

void main() {
  group('requireAumid', () {
    /// Trims the AUMID and accepts only the allowed characters.
    group('T-WDV-RAU: requireAumid', () {
      group('Given: 使える文字だけの AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-01-01] - そのまま返す', () {
            test('[Normal] T-WDV-RAU-01: ドット区切りの AUMID をそのまま返す', () {
              expect(requireAumid('com.kallr.app'), 'com.kallr.app');
            });
          });
        });
      });

      group('Given: 使える文字の範囲の端と記号を並べた AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-02-01] - そのまま返す', () {
            test('[Edge] T-WDV-RAU-02: AZaz09_.- をそのまま返す', () {
              expect(requireAumid('AZaz09_.-'), 'AZaz09_.-');
            });
          });
        });
      });

      group('Given: 1 文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-02-02] - そのまま返す', () {
            test('[Edge] T-WDV-RAU-03: 1 文字の AUMID をそのまま返す', () {
              expect(requireAumid('a'), 'a');
            });
          });
        });
      });

      group('Given: 前後に空白がある AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-02-03] - 空白を削除した値を返す', () {
            test('[Edge] T-WDV-RAU-04: 前後の空白を削除した AUMID を返す', () {
              expect(requireAumid(' com.kallr.app '), 'com.kallr.app');
            });
          });
        });
      });

      group('Given: 使えない文字を含む AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-01-01] - UsageException を投げる', () {
            test('[Error] T-WDV-RAU-05: ASCII 以外の文字を拒否する', () {
              expect(() => requireAumid('かるる.通知'), _throwsUsageException);
            });

            test('[Error] T-WDV-RAU-06: 内側の空白を拒否する', () {
              expect(() => requireAumid('Kallr App'), _throwsUsageException);
            });

            test('[Error] T-WDV-RAU-07: バックスラッシュを拒否する', () {
              expect(
                () => requireAumid(r'Kallr\Notify'),
                _throwsUsageException,
              );
            });
          });
        });
      });

      group('Given: 空文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-01-01] - 空として拒否する', () {
            test('[Error] T-WDV-RAU-08: 空文字を拒否する', () {
              expect(() => requireAumid(''), _throwsEmptyAumid);
            });
          });
        });
      });

      group('Given: 空白だけの AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-01-02-01] - 空として拒否する', () {
            test('[Edge] T-WDV-RAU-09: 空白だけの文字列を拒否する', () {
              expect(() => requireAumid('   '), _throwsEmptyAumid);
            });
          });
        });
      });
    });
  });
}
