// src: lib/__tests__/unit/ids.unit.spec.dart
// @(#) : unit tests for normalizeId
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/ids.dart';

/// normalizeId trims the whitespace around an identifier.
void main() {
  /// Identifier normalization: the surrounding whitespace is removed,
  /// the inner whitespace is kept, and an empty result is not an error.
  group('T-WDV-NID: normalizeId', () {
    group('Given: 前後に半角空白がある値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-01] - 前後の空白を削除した値を返す', () {
          test('[Normal] T-WDV-NID-01: " b1 " は "b1" になる', () {
            expect(normalizeId(' b1 '), 'b1');
          });
        });
      });
    });

    group('Given: 空白のない値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-02] - 値を変えずに返す', () {
          test('[Normal] T-WDV-NID-02: "b1" は "b1" のまま返る', () {
            expect(normalizeId('b1'), 'b1');
          });
        });
      });
    });

    group('Given: 空白だけの値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-03] - 例外にせず空文字を返す', () {
          test('[Error] T-WDV-NID-03: "   " は例外を投げず "" になる', () {
            expect(() => normalizeId('   '), returnsNormally);
            expect(normalizeId('   '), '');
          });
        });
      });
    });

    group('Given: タブと改行で囲まれた値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-04] - タブと改行も削除する', () {
          test('[Edge] T-WDV-NID-04: "\\t b1 \\n" は "b1" になる', () {
            expect(normalizeId('\t b1 \n'), 'b1');
          });
        });
      });
    });

    group('Given: 内側に空白がある値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-05] - 内側の空白は変えない', () {
          test('[Edge] T-WDV-NID-05: " b 1 " は "b 1" になる', () {
            expect(normalizeId(' b 1 '), 'b 1');
          });
        });
      });
    });

    group('Given: 空文字', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-06] - 空文字のまま返す', () {
          test('[Edge] T-WDV-NID-06: "" は例外を投げず "" のまま返る', () {
            expect(() => normalizeId(''), returnsNormally);
            expect(normalizeId(''), '');
          });
        });
      });
    });

    group('Given: 全角空白で囲まれた値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: [T-12-07] - 全角空白も削除する', () {
          test('[Edge] T-WDV-NID-07: "\\u3000b1\\u3000" は "b1" になる', () {
            expect(normalizeId('\u3000b1\u3000'), 'b1');
          });
        });
      });
    });
  });
}
