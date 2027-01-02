// src: lib/__tests__/unit/map_toast_key.unit.spec.dart
// @(#) : unit tests for mapToastKey
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/map_toast_key.dart';

// internal helpers

/// Returns [count] long ids that differ only in their leading part.
List<String> _distinctLongIds(int count) =>
    List.generate(count, (i) => 'batch-$i-' + 'x' * 100);

/// Independent FNV-1a 64-bit (BigInt arithmetic, explicit 64-bit mask) as unsigned lowercase hex.
String _referenceFnv1a64Hex(String text) {
  final mask = (BigInt.one << 64) - BigInt.one;
  final prime = BigInt.parse('100000001b3', radix: 16);
  final hash = text.codeUnits.fold<BigInt>(
    BigInt.parse('cbf29ce484222325', radix: 16),
    (acc, unit) => ((acc ^ BigInt.from(unit)) * prime) & mask,
  );
  return hash.toRadixString(16).padLeft(16, '0');
}

/// One mapToastKey call with its ID branch, label, condition and the id as
/// written in the test name.
typedef _Case = ({
  String branch,
  String label,
  String name,
  String input,
  String id,
  int maxLength,
});

/// An invalid call with the argument name and message of its ArgumentError.
typedef _ErrorCase = ({
  String branch,
  String name,
  String input,
  String id,
  int maxLength,
  String argument,
  String message,
});

/// Ids that fit in maxLength and must come back unchanged.
final List<_Case> _unchangedCases = [
  (
    branch: '01',
    label: 'Normal',
    name: '上限より短い通常の ID',
    input: "'batch-001'",
    id: 'batch-001',
    maxLength: 64,
  ),
  (
    branch: '02',
    label: 'Edge',
    name: '長さが maxLength ちょうど (64)',
    input: "'a' * 64",
    id: 'a' * 64,
    maxLength: 64,
  ),
  (
    branch: '03',
    label: 'Edge',
    name: '極小の maxLength に収まる',
    input: "'a'",
    id: 'a',
    maxLength: 1,
  ),
  (
    branch: '04',
    label: 'Edge',
    name: '16 未満の maxLength ちょうど (15)',
    input: "'a' * 15",
    id: 'a' * 15,
    maxLength: 15,
  ),
  (
    branch: '05',
    label: 'Edge',
    name: 'ハッシュ長と同じ maxLength ちょうど (16)',
    input: "'a' * 16",
    id: 'a' * 16,
    maxLength: 16,
  ),
  (
    branch: '06',
    label: 'Edge',
    name: 'サロゲートペアで 16 units ちょうど',
    input: "'😀' * 8",
    id: '😀' * 8,
    maxLength: 16,
  ),
];

/// Ids longer than maxLength, which are replaced by their hash. Includes ids
/// whose hash has the top bit set, which would print as a negative number if
/// the unsigned conversion were missing.
final List<_Case> _hashedCases = [
  (
    branch: '01',
    label: 'Edge',
    name: 'maxLength + 1 (17 units)',
    input: "'a' * 17",
    id: 'a' * 17,
    maxLength: 16,
  ),
  (
    branch: '02',
    label: 'Edge',
    name: 'maxLength + 1 (65 units)',
    input: "'a' * 65",
    id: 'a' * 65,
    maxLength: 64,
  ),
  (
    branch: '03',
    label: 'Edge',
    name: 'サロゲートペアで 18 units',
    input: "'😀' * 9",
    id: '😀' * 9,
    maxLength: 16,
  ),
  (
    branch: '04',
    label: 'Normal',
    name: 'batch 形式の長い ID',
    input: "'batch-001-' + 'x' * 40",
    id: 'batch-001-' + 'x' * 40,
    maxLength: 16,
  ),
  (
    branch: '05',
    label: 'Normal',
    name: '20 units の ID',
    input: "'foobar-foobar-foobar'",
    id: 'foobar-foobar-foobar',
    maxLength: 16,
  ),
  (
    branch: '06',
    label: 'Edge',
    name: 'サロゲートペアで 40 units',
    input: "'😀' * 20",
    id: '😀' * 20,
    maxLength: 16,
  ),
  for (var i = 0; i < 6; i++)
    (
      branch: '${i + 7}'.padLeft(2, '0'),
      label: 'Normal',
      name: 'sample-$i',
      input: "'sample-$i-' + 'y' * 20",
      id: 'sample-$i-' + 'y' * 20,
      maxLength: 16,
    ),
];

/// Invalid arguments that must raise ArgumentError (no fallback value).
final List<_ErrorCase> _invalidArgumentCases = [
  (
    branch: '01',
    name: 'maxLength が 0',
    input: "'batch-001'",
    id: 'batch-001',
    maxLength: 0,
    argument: 'maxLength',
    message: 'must be positive',
  ),
  (
    branch: '02',
    name: 'maxLength が負数',
    input: "'batch-001'",
    id: 'batch-001',
    maxLength: -1,
    argument: 'maxLength',
    message: 'must be positive',
  ),
  (
    branch: '03',
    name: '空文字の ID',
    input: "''",
    id: '',
    maxLength: 64,
    argument: 'id',
    message: 'must not be empty',
  ),
  (
    branch: '04',
    name: '16 units の短縮に maxLength 15',
    input: "'a' * 16",
    id: 'a' * 16,
    maxLength: 15,
    argument: 'maxLength',
    message: 'must be at least 16 to shorten',
  ),
  (
    branch: '05',
    name: 'サロゲートペアで 16 units の短縮に maxLength 15',
    input: "'😀' * 8",
    id: '😀' * 8,
    maxLength: 15,
    argument: 'maxLength',
    message: 'must be at least 16 to shorten',
  ),
];

/// mapToastKey keeps an id that fits and hashes a longer one.
void main() {
  /// Key mapping: unchanged within maxLength, FNV-1a 64-bit hex beyond it,
  /// ArgumentError for arguments that allow neither.
  group('T-WDV-MTK: mapToastKey', () {
    group('Given: 上限以内の ID', () {
      group('When: mapToastKey を呼ぶ', () {
        group('Then: ID を無変更で返す', () {
          for (final c in _unchangedCases) {
            test('[${c.label}] T-WDV-MTK-01-${c.branch}: ${c.name} '
                'id=${c.input}, maxLength=${c.maxLength} -> 無変更', () {
              expect(mapToastKey(c.id, maxLength: c.maxLength), c.id);
            });
          }
        });
      });
    });

    group('Given: 上限を超える ID', () {
      group('When: mapToastKey を呼ぶ', () {
        group('Then: FNV-1a 64bit の 16 桁小文字 16 進を返す', () {
          for (final c in _hashedCases) {
            test('[${c.label}] T-WDV-MTK-02-${c.branch}: ${c.name} '
                'id=${c.input}, maxLength=${c.maxLength} '
                '-> ${_referenceFnv1a64Hex(c.id)}', () {
              expect(
                mapToastKey(c.id, maxLength: c.maxLength),
                _referenceFnv1a64Hex(c.id),
              );
            });
          }
        });
      });
    });

    group('Given: ハッシュの先頭が 0 になる長い ID', () {
      group('When: mapToastKey を呼ぶ', () {
        group('Then: ゼロ埋めして 16 桁で返す', () {
          test('[Edge] T-WDV-MTK-03: 15 桁のハッシュに 0 を補う', () {
            final id = 'sample-15-' + 'y' * 20;
            // Literal computed outside Dart; the hex without zero padding has only 15 digits.
            expect(mapToastKey(id, maxLength: 16), '0a1e73668ad27d33');
          });
        });
      });
    });

    group('Given: 同じ長い ID', () {
      group('When: mapToastKey を 2 回呼ぶ', () {
        group('Then: 同じ結果を返す', () {
          test('[Normal] T-WDV-MTK-04: 2 回とも同じハッシュになる', () {
            final id = 'a' * 100;
            final expected = _referenceFnv1a64Hex(id);

            expect(mapToastKey(id, maxLength: 32), expected);
            expect(mapToastKey(id, maxLength: 32), expected);
          });
        });
      });
    });

    group('Given: 先頭が異なる 1000 個の長い ID', () {
      group('When: それぞれに mapToastKey を呼ぶ', () {
        group('Then: 結果は衝突しない', () {
          test('[Normal] T-WDV-MTK-05: 1000 個の異なるハッシュを返す', () {
            final ids = _distinctLongIds(1000);

            final results = [
              for (final id in ids) mapToastKey(id, maxLength: 32),
            ];

            expect(results, ids.map(_referenceFnv1a64Hex).toList());
            expect(results.toSet(), hasLength(1000));
          });
        });
      });
    });

    group('Given: 末尾だけが異なる 2 つの長い ID', () {
      group('When: それぞれに mapToastKey を呼ぶ', () {
        group('Then: 異なる結果を返す', () {
          test('[Normal] T-WDV-MTK-06: 末尾の 1 unit がハッシュに反映される', () {
            final idA = 'p' * 100 + 'A';
            final idB = 'p' * 100 + 'B';

            final a = mapToastKey(idA, maxLength: 32);
            final b = mapToastKey(idB, maxLength: 32);

            expect(a, _referenceFnv1a64Hex(idA));
            expect(b, _referenceFnv1a64Hex(idB));
            expect(a, isNot(b));
          });
        });
      });
    });

    group('Given: 不正な引数', () {
      group('When: mapToastKey を呼ぶ', () {
        group('Then: 引数名と理由を持つ ArgumentError を投げる', () {
          for (final c in _invalidArgumentCases) {
            test('[Error] T-WDV-MTK-07-${c.branch}: ${c.name} '
                'id=${c.input}, maxLength=${c.maxLength} '
                '-> ArgumentError(${c.argument}: ${c.message})', () {
              expect(
                () => mapToastKey(c.id, maxLength: c.maxLength),
                throwsA(
                  isA<ArgumentError>()
                      .having((e) => e.name, 'name', c.argument)
                      .having((e) => e.message, 'message', c.message),
                ),
              );
            });
          }
        });
      });
    });
  });
}
