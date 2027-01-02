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

// internal helpers

/// One input with its ID branch, label, condition (title) and expected id.
typedef _Case = ({
  String branch,
  String label,
  String name,
  String raw,
  String expected,
});

/// Inputs whose surrounding whitespace is removed.
const List<_Case> _trimmedCases = [
  (
    branch: '01',
    label: 'Normal',
    name: '[T-12-01] 前後の半角空白',
    raw: ' b1 ',
    expected: 'b1',
  ),
  (
    branch: '02',
    label: 'Edge',
    name: '[T-12-04] タブと改行',
    raw: '\t b1 \n',
    expected: 'b1',
  ),
  (
    branch: '03',
    label: 'Edge',
    name: '[T-12-07] 全角空白',
    raw: '\u3000b1\u3000',
    expected: 'b1',
  ),
  (branch: '04', label: 'Edge', name: '先頭だけの半角空白', raw: ' b1', expected: 'b1'),
  (branch: '05', label: 'Edge', name: '末尾だけの半角空白', raw: 'b1 ', expected: 'b1'),
  (
    branch: '06',
    label: 'Edge',
    name: 'CRLF',
    raw: '\r\nb1\r\n',
    expected: 'b1',
  ),
  (
    branch: '07',
    label: 'Edge',
    name: 'U+00A0',
    raw: '\u00A0b1\u00A0',
    expected: 'b1',
  ),
  (
    branch: '08',
    label: 'Edge',
    name: 'U+FEFF',
    raw: '\uFEFFb1\uFEFF',
    expected: 'b1',
  ),
];

/// Inputs that keep their value, or keep their inner whitespace.
const List<_Case> _keptCases = [
  (
    branch: '01',
    label: 'Normal',
    name: '[T-12-02] 空白のない値は変えない',
    raw: 'b1',
    expected: 'b1',
  ),
  (
    branch: '02',
    label: 'Edge',
    name: '[T-12-05] 内側の空白は変えない',
    raw: ' b 1 ',
    expected: 'b 1',
  ),
  (
    branch: '03',
    label: 'Edge',
    name: '空白ではない不可視文字 U+200B は残す',
    raw: '\u200Bb1\u200B',
    expected: '\u200Bb1\u200B',
  ),
];

/// Inputs that normalize to the empty string without an exception.
const List<_Case> _emptiedCases = [
  (
    branch: '01',
    label: 'Edge',
    name: '[T-12-03] 空白だけの値',
    raw: '   ',
    expected: '',
  ),
  (branch: '02', label: 'Edge', name: '[T-12-06] 空文字', raw: '', expected: ''),
];

/// [value] quoted for a test name, with control, whitespace-like and invisible
/// characters written as Dart escapes.
String _show(String value) {
  final escaped = value.runes.map((rune) {
    return switch (rune) {
      0x09 => r'\t',
      0x0A => r'\n',
      0x0D => r'\r',
      >= 0x20 && <= 0x7E => String.fromCharCode(rune),
      _ => '\\u${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}',
    };
  }).join();
  return '"$escaped"';
}

/// normalizeId trims the whitespace around an identifier.
void main() {
  /// Identifier normalization: the surrounding whitespace is removed,
  /// the inner whitespace is kept, and an empty result is not an error.
  group('T-WDV-NID: normalizeId', () {
    group('Given: 前後に空白文字がある値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: 前後の空白を削除した値を返す', () {
          for (final c in _trimmedCases) {
            test('[${c.label}] T-WDV-NID-01-${c.branch}: ${c.name} '
                '${_show(c.raw)} -> ${_show(c.expected)}', () {
              expect(normalizeId(c.raw), c.expected);
            });
          }
        });
      });
    });

    group('Given: 削除しない文字を持つ値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: 削除しない文字を残して返す', () {
          for (final c in _keptCases) {
            test('[${c.label}] T-WDV-NID-02-${c.branch}: ${c.name} '
                '${_show(c.raw)} -> ${_show(c.expected)}', () {
              expect(normalizeId(c.raw), c.expected);
            });
          }
        });
      });
    });

    group('Given: 空文字か空白だけの値', () {
      group('When: normalizeId を呼ぶ', () {
        group('Then: 例外にせず空文字を返す', () {
          for (final c in _emptiedCases) {
            test('[${c.label}] T-WDV-NID-03-${c.branch}: ${c.name} '
                '${_show(c.raw)} -> ${_show(c.expected)}', () {
              expect(normalizeId(c.raw), c.expected);
            });
          }
        });
      });
    });
  });
}
