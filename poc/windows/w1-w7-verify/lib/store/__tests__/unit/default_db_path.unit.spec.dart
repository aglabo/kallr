// src: lib/store/__tests__/unit/default_db_path.unit.spec.dart
// @(#) : unit tests for defaultDbPath
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/store/default_db_path.dart';

// helpers
import 'package:w1_w7_verify/errors.dart';

// internal helpers

// constants

/// Accepted LOCALAPPDATA values, joined as they are:
/// (ID branch, category, title, value, expected path).
const List<(String, String, String, String, String)> _acceptedCases = [
  (
    '01',
    'Normal',
    'LOCALAPPDATA 配下の既定の DB パスを返す',
    r'C:\Users\tester\AppData\Local',
    r'C:\Users\tester\AppData\Local/kallr/w1-w7-verify/mappings.sqlite3',
  ),
  (
    '02',
    'Edge',
    '末尾の区切りは取り除かずに連結する',
    'C:\\Local\\',
    'C:\\Local\\/kallr/w1-w7-verify/mappings.sqlite3',
  ),
  (
    '03',
    'Edge',
    '非 ASCII と空白を含むユーザー名はそのまま連結する',
    r'C:\Users\山田 太郎\AppData\Local',
    r'C:\Users\山田 太郎\AppData\Local/kallr/w1-w7-verify/mappings.sqlite3',
  ),
  (
    '04',
    'Edge',
    '前後の空白は取り除かずに連結する',
    r'  C:\Local  ',
    r'  C:\Local  /kallr/w1-w7-verify/mappings.sqlite3',
  ),
];

/// Environments without a usable LOCALAPPDATA: (ID branch, title, environment).
const List<(String, String, Map<String, String>)> _rejectedCases = [
  ('01', '環境が空', {}),
  ('02', 'LOCALAPPDATA が空文字列', {'LOCALAPPDATA': ''}),
  ('03', 'APPDATA だけがある', {'APPDATA': r'C:\Users\tester\AppData\Roaming'}),
  ('04', 'USERPROFILE だけがある', {'USERPROFILE': r'C:\Users\tester'}),
  ('05', 'LOCALAPPDATA が空白だけ', {'LOCALAPPDATA': '   '}),
];

// test body

/// defaultDbPath
///
/// Resolves the default storage path of the mapping table from the given
/// environment, so the tests never read the real environment.
void main() {
  /// defaultDbPath: when `--db` is absent, the path is under LOCALAPPDATA.
  group('T-WDV-DDP: defaultDbPath', () {
    group('Given: LOCALAPPDATA がある環境', () {
      group('When: 正常系 (defaultDbPath を呼ぶ)', () {
        group('Then: [N-032-01] - 値を加工せず連結したパスを返す', () {
          for (final (branch, category, title, value, expected)
              in _acceptedCases) {
            test(
              '[$category] T-WDV-DDP-01-$branch: $title ("$value" -> "$expected")',
              () {
                expect(defaultDbPath({'LOCALAPPDATA': value}), expected);
              },
            );
          }
        });
      });
    });

    /// LOCALAPPDATA is absent or blank: fail first, no fallback path.
    group('Given: LOCALAPPDATA が使えない環境', () {
      group('When: 異常系 (defaultDbPath を呼ぶ)', () {
        group('Then: [N-032-01] - StorageException を投げる', () {
          for (final (branch, title, environment) in _rejectedCases) {
            test(
              '[Error] T-WDV-DDP-02-$branch: $title -> LOCALAPPDATA を示す StorageException を投げる',
              () {
                expect(
                  () => defaultDbPath(environment),
                  throwsA(
                    isA<StorageException>().having(
                      (StorageException e) => e.message,
                      'message',
                      'LOCALAPPDATA is not set or blank; cannot resolve the default DB path',
                    ),
                  ),
                );
              },
            );
          }
        });
      });
    });
  });
}
