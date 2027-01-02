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

// helpers
import '../matchers.dart';

// internal helpers

// # constants

/// AUMIDs returned unchanged (branch, task, label, value).
const _unchanged = [
  ('01', '[T-24-02] ', 'ドット区切り', 'com.kallr.app'),
  ('02', '[T-24-04] ', '使える文字の範囲の端と記号', 'AZaz09_.-'),
  ('03', '[T-24-05] ', '1 文字', 'a'),
  ('04', '', 'ドットだけ', '.'),
  ('05', '', 'ハイフンだけ', '-'),
  ('06', '', 'アンダースコアだけ', '_'),
];

/// AUMIDs with surrounding whitespace and the value returned for them (branch,
/// task, label, input, expected).
const _trimmed = [
  ('01', '[T-24-06] ', '半角空白', ' com.kallr.app ', 'com.kallr.app'),
  ('02', '', '末尾の改行', 'abc\n', 'abc'),
  ('03', '', '全角空白', '\u3000com.kallr.app\u3000', 'com.kallr.app'),
];

/// AUMIDs with a disallowed character (branch, label, value).
const _disallowed = [
  ('01', 'ASCII 以外の文字', 'かるる.通知'),
  ('02', '内側の空白', 'Kallr App'),
  ('03', 'バックスラッシュ', r'Kallr\Notify'),
  ('04', 'A の直前の @', 'a@b'),
  ('05', 'Z の直後の [', 'a[b'),
  ('06', 'a の直前の `', 'a`b'),
  ('07', 'z の直後の {', 'a{b'),
  ('08', '0 の直前の /', 'a/b'),
  ('09', '9 の直後の :', 'a:b'),
  ('10', 'カンマ', 'a,b'),
  ('11', '感嘆符', 'a!'),
  ('12', '全角英字', 'Ａ'),
  ('13', '全角数字', '１'),
  ('14', '内側のタブ', 'a\tb'),
  ('15', '内側の改行', 'a\nb'),
  ('16', 'NUL', 'a\u0000b'),
];

/// AUMIDs that are empty once trimmed (branch, task, label, value).
const _empty = [
  ('01', '[T-24-03] ', '空文字', ''),
  ('02', '[T-24-07] ', '空白だけ', '   '),
  ('03', '', '全角空白だけ', '\u3000'),
];

/// An AUMID of the longest accepted length.
final _atLimit = 'a' * 128;

/// An AUMID one character over the longest accepted length.
final _overLimit = 'a' * 129;

// # functions

/// [value] with its control characters escaped, so a test name stays one line.
String _printable(String value) => value.replaceAllMapped(
  RegExp(r'[\x00-\x1f]'),
  (m) => '\\x${m[0]!.codeUnitAt(0).toRadixString(16).padLeft(2, '0')}',
);

void main() {
  group('requireAumid', () {
    /// Trims the AUMID and accepts only the allowed characters.
    group('T-WDV-RAU: requireAumid', () {
      group('Given: 使える文字だけの AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          for (final (branch, task, label, aumid) in _unchanged) {
            test(
              '[Normal] T-WDV-RAU-01-$branch: $task$label "$aumid" をそのまま返す',
              () {
                expect(requireAumid(aumid), aumid);
              },
            );
          }
        });
      });

      group('Given: 前後に空白がある AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          for (final (branch, task, label, aumid, expected) in _trimmed) {
            test(
              '[Edge] T-WDV-RAU-02-$branch: $task$labelを削除した "$expected" を返す',
              () {
                expect(requireAumid(aumid), expected);
              },
            );
          }
        });
      });

      group('Given: 長さが上限の 128 文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - そのまま返す', () {
            test('[Normal] T-WDV-RAU-05: 128 文字をそのまま返す', () {
              expect(requireAumid(_atLimit), _atLimit);
            });
          });
        });
      });

      group('Given: 上限を超える 129 文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - UsageException を投げる', () {
            test('[Error] T-WDV-RAU-06: 129 文字を拒否する', () {
              expect(
                () => requireAumid(_overLimit),
                throwsUsage('AUMID must be at most 128 characters: 129'),
              );
            });
          });
        });
      });

      group('Given: 前後に空白がある 128 文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - 空白を除いた長さで判定する', () {
            test('[Edge] T-WDV-RAU-07: 空白を削除した 128 文字を返す', () {
              expect(requireAumid(' $_atLimit '), _atLimit);
            });
          });
        });
      });

      group('Given: 前後に空白がある 129 文字の AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - 空白を除いた長さを報告する', () {
            test('[Edge] T-WDV-RAU-08: 空白を除いた長さ 129 を付けて拒否する', () {
              expect(
                () => requireAumid(' $_overLimit '),
                throwsUsage('AUMID must be at most 128 characters: 129'),
              );
            });
          });
        });
      });

      group('Given: 上限を超え、使えない文字も含む AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - 文字の検査を長さより先に行う', () {
            test('[Edge] T-WDV-RAU-09: 使えない文字として拒否する', () {
              expect(
                () => requireAumid('$_atLimit!'),
                throwsDisallowedAumid('$_atLimit!'),
              );
            });
          });
        });
      });

      group('Given: 128 文字を超える空白だけの AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [N-030-01] - 長さではなく空として扱う', () {
            test('[Edge] T-WDV-RAU-10: 空として拒否する', () {
              expect(() => requireAumid(' ' * 129), throwsEmptyAumid);
            });
          });
        });
      });

      group('Given: 使えない文字を含む AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          group('Then: [T-24-01] - UsageException を投げる', () {
            for (final (branch, label, aumid) in _disallowed) {
              test(
                '[Error] T-WDV-RAU-03-$branch: $label "${_printable(aumid)}" を拒否する',
                () {
                  expect(
                    () => requireAumid(aumid),
                    throwsDisallowedAumid(aumid),
                  );
                },
              );
            }
          });
        });
      });

      group('Given: 削除すると空になる AUMID', () {
        group('When: requireAumid を呼ぶ', () {
          for (final (branch, task, label, aumid) in _empty) {
            test('[Error] T-WDV-RAU-04-$branch: $task$labelは空として拒否する', () {
              expect(() => requireAumid(aumid), throwsEmptyAumid);
            });
          }
        });
      });
    });
  });
}
