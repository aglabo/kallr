// src: lib/cli/__tests__/unit/args.unit.spec.dart
// @(#) : unit tests for parseArgs: accepted command lines
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:convert';

import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/cli/args.dart';

// helpers
import '../command_lines.dart';

// internal helpers

// types

/// One table row: an input of `parseArgs` and the expected result, with its test
/// ID branch.
typedef _ParseCase = ({
  String branch,
  List<String> args,
  Map<String, String> options,
});

/// One table row: an input of `parseArgs` and the expected value of one option,
/// the other options being those of the base line, with its test ID branch.
typedef _ValueCase = ({
  String branch,
  List<String> args,
  Map<String, String> base,
  String key,
  String value,
});

// constants

/// Options of [addLine].
const _addOptions = <String, String>{
  'batch': 'b1',
  'alarm': 'a1',
  'at': '2026-12-01T09:00:00',
  'title': 't',
  'aumid': 'app.x',
};

/// Options of [cancelLine].
const _cancelOptions = <String, String>{
  'batch': 'b1',
  'alarm': 'a1',
  'aumid': 'app.x',
};

/// Options of a line that gives `--aumid` only.
const _aumidOnly = <String, String>{'aumid': 'app.x'};

/// Each command with only its required options.
const _requiredOnlyCases = <_ParseCase>[
  (branch: '01', args: addLine, options: _addOptions),
  (branch: '02', args: cancelLine, options: _cancelOptions),
  (branch: '03', args: listLine, options: _aumidOnly),
  (branch: '04', args: reRegisterAllLine, options: _aumidOnly),
  (branch: '05', args: showLine, options: _aumidOnly),
  (
    branch: '06',
    args: registerRegLine,
    options: {'aumid': 'app.x', 'display-name': 'Kallr'},
  ),
  (branch: '07', args: unregisterRegLine, options: _aumidOnly),
  (branch: '08', args: w5CheckLine, options: _aumidOnly),
];

/// Each command that accepts `--db`, with `--db d.sqlite3`.
final _withDbCases = <_ParseCase>[
  (
    branch: '01',
    args: withDb(addLine, 'd.sqlite3'),
    options: {..._addOptions, 'db': 'd.sqlite3'},
  ),
  (
    branch: '02',
    args: withDb(cancelLine, 'd.sqlite3'),
    options: {..._cancelOptions, 'db': 'd.sqlite3'},
  ),
  (
    branch: '03',
    args: withDb(listLine, 'd.sqlite3'),
    options: {..._aumidOnly, 'db': 'd.sqlite3'},
  ),
  (
    branch: '04',
    args: withDb(reRegisterAllLine, 'd.sqlite3'),
    options: {..._aumidOnly, 'db': 'd.sqlite3'},
  ),
];

/// `cancel` command line giving the options of [cancelLine] in reverse order.
const _cancelReversed = <String>[
  'cancel',
  '--aumid',
  'app.x',
  '--alarm',
  'a1',
  '--batch',
  'b1',
];

/// Command lines giving one option in the `--name=value` form.
final _equalsFormCases = <_ValueCase>[
  (
    branch: '01',
    args: ['list', '--aumid=app.x'],
    base: _aumidOnly,
    key: 'aumid',
    value: 'app.x',
  ),
  (
    branch: '02',
    args: replacingOption(addLine, '--title', ['--title=a=b']),
    base: _addOptions,
    key: 'title',
    value: 'a=b',
  ),
  (
    branch: '03',
    args: replacingOption(addLine, '--title', ['--title==x']),
    base: _addOptions,
    key: 'title',
    value: '=x',
  ),
];

/// Returns a [_ValueCase] giving [option] (with `--`) of [addLine] the value
/// [input], expected to be stored as [value].
_ValueCase _addCase(String branch, String option, String input, String value) =>
    (
      branch: branch,
      args: withValue(addLine, option, input),
      base: _addOptions,
      key: option.substring(2),
      value: value,
    );

/// Returns a [_ValueCase] appending [option] (with `--`) and [input] to [line],
/// whose options are [base], expected to be stored as [value].
_ValueCase _appendedCase(
  String branch,
  List<String> line,
  Map<String, String> base,
  String option,
  String input,
  String value,
) => (
  branch: branch,
  args: [...line, option, input],
  base: base,
  key: option.substring(2),
  value: value,
);

/// Command lines giving one option a value with surrounding whitespace.
final _paddedValueCases = <_ValueCase>[
  _addCase('01', '--batch', ' b1 ', 'b1'),
  _addCase('02', '--alarm', ' a1 ', 'a1'),
  _addCase('03', '--aumid', ' app.x ', 'app.x'),
  _addCase('04', '--title', ' t ', 't'),
  _addCase('05', '--at', ' 2026-12-01T09:00:00 ', '2026-12-01T09:00:00'),
  _appendedCase('06', listLine, _aumidOnly, '--db', ' d.sqlite3 ', 'd.sqlite3'),
  (
    branch: '07',
    args: withValue(registerRegLine, '--display-name', ' Kallr '),
    base: {'aumid': 'app.x', 'display-name': 'Kallr'},
    key: 'display-name',
    value: 'Kallr',
  ),
  _appendedCase(
    '08',
    w5CheckLine,
    _aumidOnly,
    '--recorded-aumid',
    ' app.x ',
    'app.x',
  ),
  _appendedCase(
    '09',
    w5CheckLine,
    _aumidOnly,
    '--recorded-permission',
    ' user ',
    'user',
  ),
  _appendedCase(
    '10',
    w5CheckLine,
    _aumidOnly,
    '--recorded-install-method',
    ' unpackaged ',
    'unpackaged',
  ),
  (
    branch: '11',
    args: replacingOption(addLine, '--title', ['--title= t ']),
    base: _addOptions,
    key: 'title',
    value: 't',
  ),
];

/// Command lines giving one option a value that starts with `--` or holds `=`.
final _syntaxLikeValueCases = <_ValueCase>[
  _addCase('01', '--title', '--foo', '--foo'),
  _addCase('02', '--batch', '--foo', '--foo'),
  _addCase('03', '--title', 'a=b', 'a=b'),
];

/// Command lines giving one option a value that is stored as it is or as the
/// empty string, and is accepted by `parseArgs`.
final _keptValueCases = <_ValueCase>[
  _addCase('01', '--title', '会議🔔', '会議🔔'),
  _addCase('02', '--title', 'a b', 'a b'),
  _addCase('03', '--title', '', ''),
  (
    branch: '04',
    args: replacingOption(addLine, '--title', ['--title=']),
    base: _addOptions,
    key: 'title',
    value: '',
  ),
  _appendedCase('05', w5CheckLine, _aumidOnly, '--recorded-aumid', '   ', ''),
  _addCase('06', '--at', '', ''),
  (
    branch: '07',
    args: replacingOption(addLine, '--at', ['--at=']),
    base: _addOptions,
    key: 'at',
    value: '',
  ),
];

// functions

/// Asserts that `parseArgs` of [c] gives the options of its base line with the
/// option [c] names replaced by its expected value.
void _expectValue(_ValueCase c) {
  expect(parseArgs(c.args).options, {...c.base, c.key: c.value});
}

// test body

/// `parseArgs` splits a command line into the command name and its options.
void main() {
  /// Accepted command lines: which command and option values they give.
  group('T-WDV-ARG: parseArgs', () {
    group('Given: 各コマンドを必須オプションだけで指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: コマンド名と指定したオプションだけを返す', () {
          for (final c in _requiredOnlyCases) {
            test(
              '[Normal] T-WDV-ARG-01-${c.branch}: ${jsonEncode(c.args)} -> ${c.options}',
              () {
                final result = parseArgs(c.args);

                expect(result.command, c.args.first);
                expect(result.options, c.options);
              },
            );
          }
        });
      });
    });

    group('Given: --db を受け付けるコマンドに --db を指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: options に db が加わる', () {
          for (final c in _withDbCases) {
            test(
              '[Normal] T-WDV-ARG-02-${c.branch}: ${jsonEncode(c.args)} -> ${c.options}',
              () {
                final result = parseArgs(c.args);

                expect(result.command, c.args.first);
                expect(result.options, c.options);
              },
            );
          }
        });
      });
    });

    group('Given: w5-check の --recorded-* をすべて指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: options は recorded-* の指定値を持つ', () {
          test('[Normal] T-WDV-ARG-03: recorded-* 3 つ -> 指定値をそのまま持つ', () {
            final result = parseArgs(w5CheckRecordedLine);

            expect(result.command, 'w5-check');
            expect(result.options, {
              'aumid': 'app.x',
              'recorded-aumid': 'app.x',
              'recorded-permission': 'user',
              'recorded-install-method': 'unpackaged',
            });
          });
        });
      });
    });

    group('Given: cancel のオプションを逆の順に指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 順序によらず同じ options になる', () {
          test(
            '[Edge] T-WDV-ARG-04: --aumid, --alarm, --batch の順 -> 同じ options',
            () {
              expect(parseArgs(_cancelReversed).options, _cancelOptions);
            },
          );
        });
      });
    });

    group('Given: --name=value 形式でオプションを指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 最初の = で名前と値に分ける', () {
          for (final c in _equalsFormCases) {
            test(
              '[Normal] T-WDV-ARG-05-${c.branch}: ${jsonEncode(c.args)} -> ${c.key}=${jsonEncode(c.value)}',
              () => _expectValue(c),
            );
          }
        });
      });
    });

    group('Given: オプション 1 つの値の前後に空白がある引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 前後の空白を除いた値を持つ', () {
          for (final c in _paddedValueCases) {
            test(
              '[Edge] T-WDV-ARG-06-${c.branch}: ${jsonEncode(c.args)} -> ${c.key}=${jsonEncode(c.value)}',
              () => _expectValue(c),
            );
          }
        });
      });
    });

    group('Given: オプションの値が -- で始まるか = を含む引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 値として扱い、後続のオプションも読む', () {
          for (final c in _syntaxLikeValueCases) {
            test(
              '[Edge] T-WDV-ARG-07-${c.branch}: ${jsonEncode(c.args)} -> ${c.key}=${jsonEncode(c.value)}',
              () => _expectValue(c),
            );
          }
        });
      });
    });

    group('Given: 非 ASCII、内部の空白、空の値を指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 受理して値をそのまま (空白だけは空文字で) 持つ', () {
          for (final c in _keptValueCases) {
            test(
              '[Edge] T-WDV-ARG-08-${c.branch}: ${jsonEncode(c.args)} -> ${c.key}=${jsonEncode(c.value)}',
              () => _expectValue(c),
            );
          }
        });
      });
    });
  });
}
