// src: lib/cli/__tests__/unit/args_errors.unit.spec.dart
// @(#) : unit tests for parseArgs: rejected command lines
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
import 'package:w1_w7_verify/errors.dart';

import '../command_lines.dart';

// internal helpers

// types

/// One table row: an input `parseArgs` rejects and the message of the rejection,
/// with its test ID branch.
typedef _RejectCase = ({String branch, List<String> args, String message});

// functions and tables

/// Returns a row whose rejection reports the required [option] as missing.
_RejectCase _missing(String branch, List<String> args, String option) =>
    (branch: branch, args: args, message: 'missing required option: $option');

/// Returns a row whose command does not accept [option].
_RejectCase _unknownOption(
  String branch,
  List<String> line,
  String option,
  String value,
) => (
  branch: branch,
  args: [...line, option, value],
  message: 'unknown option: $option',
);

/// Returns a row for [line] giving an empty `--db` as [words].
_RejectCase _emptyDb(String branch, List<String> line, List<String> words) =>
    (branch: branch, args: [...line, ...words], message: 'empty value: --db');

/// Command lines whose command name is missing or unknown.
const _commandNameCases = <_RejectCase>[
  (branch: '01', args: [], message: 'missing command name'),
  (
    branch: '02',
    args: ['bogus', '--aumid', 'app.x'],
    message: 'unknown command: bogus',
  ),
  (
    branch: '03',
    args: ['--aumid', 'app.x'],
    message: 'unknown command: --aumid',
  ),
  (
    branch: '04',
    args: ['LIST', '--aumid', 'app.x'],
    message: 'unknown command: LIST',
  ),
  (
    branch: '05',
    args: [' list ', '--aumid', 'app.x'],
    message: 'unknown command:  list ',
  ),
  (branch: '06', args: [''], message: 'unknown command: '),
];

/// Command lines whose options are malformed.
///
/// In `05`, `++aumid` reads as `--aumid` if its first two characters are
/// dropped without checking that they are `--`. In `08`, `--title` is the last
/// word, and every other required option of `add` is given. In `10`, the value
/// of `--title` is omitted, so `--at` is taken as its value.
final _malformedCases = <_RejectCase>[
  (
    branch: '01',
    args: [...listLine, '--unknown', 'x'],
    message: 'unknown option: --unknown',
  ),
  (branch: '02', args: ['list', '--aumid'], message: 'missing value: --aumid'),
  (
    branch: '03',
    args: ['list', '--aumid', 'a', '--aumid', 'b'],
    message: 'duplicate option: --aumid',
  ),
  (
    branch: '04',
    args: [...listLine, 'extra'],
    message: 'unexpected argument: extra',
  ),
  (
    branch: '05',
    args: ['list', '++aumid', 'app.x'],
    message: 'unexpected argument: ++aumid',
  ),
  (
    branch: '06',
    args: [...listLine, '--unknown=x'],
    message: 'unknown option: --unknown',
  ),
  (
    branch: '07',
    args: ['list', '--aumid', 'a', '--aumid=b'],
    message: 'duplicate option: --aumid',
  ),
  (
    branch: '08',
    args: [...withoutOption(addLine, '--title'), '--title'],
    message: 'missing value: --title',
  ),
  (
    branch: '09',
    args: [...withDb(listLine, 'd.sqlite3'), '--db', 'e.sqlite3'],
    message: 'duplicate option: --db',
  ),
  (
    branch: '10',
    args: replacingOption(withoutOption(addLine, '--at'), '--title', [
      '--title',
      '--at',
      '2026-12-01T09:00:00',
    ]),
    message: 'unexpected argument: 2026-12-01T09:00:00',
  ),
  (branch: '11', args: [...listLine, '--'], message: 'unknown option: --'),
  (branch: '12', args: [...listLine, '--=x'], message: 'unknown option: --'),
  (
    branch: '13',
    args: ['list', '-aumid', 'app.x'],
    message: 'unexpected argument: -aumid',
  ),
  (branch: '14', args: [...listLine, ''], message: 'unexpected argument: '),
  (
    branch: '15',
    args: ['list', '--AUMID', 'app.x'],
    message: 'unknown option: --AUMID',
  ),
  // The name is checked before the value is taken.
  (
    branch: '16',
    args: ['list', '--unknown'],
    message: 'unknown option: --unknown',
  ),
  (
    branch: '17',
    args: [...listLine, '--aumid'],
    message: 'duplicate option: --aumid',
  ),
];

/// Command lines giving an option the command does not accept.
final _unacceptedOptionCases = <_RejectCase>[
  _unknownOption('01', showLine, '--db', 'x.db'),
  _unknownOption('02', registerRegLine, '--db', 'x.db'),
  _unknownOption('03', unregisterRegLine, '--db', 'x.db'),
  _unknownOption('04', w5CheckLine, '--db', 'x.db'),
  _unknownOption('05', listLine, '--batch', 'b1'),
  _unknownOption('06', cancelLine, '--title', 't'),
  _unknownOption('07', showLine, '--alarm', 'a1'),
  _unknownOption('08', showLine, '--display-name', 'N'),
  _unknownOption('09', listLine, '--recorded-aumid', 'app.x'),
];

/// Returns a row for [line] without its required [option].
_RejectCase _without(String branch, List<String> line, String option) =>
    _missing(branch, withoutOption(line, option), option);

/// Command lines lacking a required option.
///
/// `w5-check` has a `--recorded-aumid` that does not stand in for `--aumid`.
/// `16` lacks every option of `add` and reports the first one; `17` lacks
/// `--aumid` and reports it before its empty `--db`.
final _missingOptionCases = <_RejectCase>[
  _without('01', addLine, '--batch'),
  _without('02', addLine, '--alarm'),
  _without('03', addLine, '--at'),
  _without('04', addLine, '--title'),
  _without('05', addLine, '--aumid'),
  _without('06', cancelLine, '--batch'),
  _without('07', cancelLine, '--alarm'),
  _without('08', cancelLine, '--aumid'),
  _without('09', listLine, '--aumid'),
  _without('10', reRegisterAllLine, '--aumid'),
  _without('11', showLine, '--aumid'),
  _without('12', registerRegLine, '--aumid'),
  _without('13', registerRegLine, '--display-name'),
  _without('14', unregisterRegLine, '--aumid'),
  _missing('15', ['w5-check', '--recorded-aumid', 'app.x'], '--aumid'),
  _missing('16', ['add'], '--batch'),
  _missing('17', ['list', '--db', ''], '--aumid'),
];

/// Returns a row giving [option] of [line] the blank value [value].
_RejectCase _blank(
  String branch,
  List<String> line,
  String option,
  String value,
) => _missing(branch, withValue(line, option, value), option);

/// Returns a row giving [option] of [line] an empty value as `--name=`.
_RejectCase _emptyEquals(String branch, List<String> line, String option) =>
    _missing(branch, replacingOption(line, option, ['$option=']), option);

/// Command lines giving an identifier or the display name a value that is empty
/// once surrounding whitespace is removed.
final _blankValueCases = <_RejectCase>[
  _blank('01', addLine, '--batch', ''),
  _blank('02', addLine, '--batch', '   '),
  _blank('03', cancelLine, '--alarm', '   '),
  _blank('04', listLine, '--aumid', '   '),
  _blank('05', registerRegLine, '--display-name', '   '),
  _emptyEquals('06', addLine, '--batch'),
  _blank('07', cancelLine, '--alarm', ''),
  _emptyEquals('08', cancelLine, '--alarm'),
  _blank('09', listLine, '--aumid', ''),
  _emptyEquals('10', listLine, '--aumid'),
  _blank('11', registerRegLine, '--display-name', ''),
  _emptyEquals('12', registerRegLine, '--display-name'),
  _blank('13', listLine, '--aumid', '\t\n'),
  // Full-width space (U+3000).
  _blank('14', listLine, '--aumid', '\u3000'),
];

/// Command lines giving the optional `--db` a value that is empty once
/// surrounding whitespace is removed.
final _emptyDbCases = <_RejectCase>[
  _emptyDb('01', listLine, ['--db', '']),
  _emptyDb('02', listLine, ['--db', '   ']),
  _emptyDb('03', listLine, ['--db=']),
  _emptyDb('04', listLine, ['--db= ']),
  _emptyDb('05', addLine, ['--db', '']),
  _emptyDb('06', cancelLine, ['--db', '']),
  _emptyDb('07', reRegisterAllLine, ['--db', '']),
];

// functions

/// Asserts that `parseArgs` rejects the input of [c] with a [UsageException]
/// carrying exactly its message.
void _expectRejected(_RejectCase c) {
  expect(
    () => parseArgs(c.args),
    throwsA(
      isA<UsageException>().having((e) => e.message, 'message', c.message),
    ),
  );
}

// test body

/// `parseArgs` rejects a command line it cannot read.
void main() {
  /// Rejected command lines, by what is wrong with them.
  group('T-WDV-ARE: parseArgs', () {
    group('Given: コマンド名が無いか未知の引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: UsageException になる', () {
          for (final c in _commandNameCases) {
            test(
              '[Error] T-WDV-ARE-01-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });

    group('Given: オプションの形式が不正な引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: UsageException になる', () {
          for (final c in _malformedCases) {
            test(
              '[Error] T-WDV-ARE-02-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });

    group('Given: コマンドが受け付けないオプションを指定した引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: unknown option になる', () {
          for (final c in _unacceptedOptionCases) {
            test(
              '[Error] T-WDV-ARE-03-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });

    group('Given: 必須オプションが欠けた引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: 最初に欠けたオプションを missing として報告する', () {
          for (final c in _missingOptionCases) {
            test(
              '[Error] T-WDV-ARE-04-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });

    group('Given: 識別子か表示名の値が空か空白だけの引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: そのオプションを missing として報告する', () {
          for (final c in _blankValueCases) {
            test(
              '[Error] T-WDV-ARE-05-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });

    group('Given: --db の値が空か空白だけの引数列', () {
      group('When: parseArgs を呼ぶ', () {
        group('Then: empty value になる', () {
          for (final c in _emptyDbCases) {
            test(
              '[Error] T-WDV-ARE-06-${c.branch}: ${jsonEncode(c.args)} -> ${jsonEncode(c.message)}',
              () => _expectRejected(c),
            );
          }
        });
      });
    });
  });
}
