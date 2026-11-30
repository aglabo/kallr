// src: lib/cli/__tests__/unit/args.unit.spec.dart
// @(#) : unit tests for parseArgs
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/cli/args.dart';
import 'package:w1_w7_verify/errors.dart';

// internal helpers

/// `add` command line with every required option and no `--db`.
const _addWithRequiredOptions = <String>[
  'add',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--at',
  '2026-12-01T09:00:00+09:00',
  '--title',
  't',
  '--aumid',
  'app.x',
];

/// `add` command line with every required option and `--db`.
const _addWithAllOptions = <String>[
  ..._addWithRequiredOptions,
  '--db',
  'd.sqlite3',
];

/// `w5-check` command line with only the required `--aumid` and no `--recorded-*`.
const _w5CheckWithRequiredOnly = <String>['w5-check', '--aumid', 'app.x'];

/// `w5-check` command line with `--aumid` and `--recorded-aumid`.
const _w5CheckWithRecordedAumid = <String>[
  ..._w5CheckWithRequiredOnly,
  '--recorded-aumid',
  'app.x',
];

/// `w5-check` command line with `--aumid` and every `--recorded-*`.
const _w5CheckWithAllRecorded = <String>[
  ..._w5CheckWithRecordedAumid,
  '--recorded-permission',
  'user',
  '--recorded-install-method',
  'unpackaged',
];

/// `cancel` command line with every required option and no `--db`.
const _cancelWithRequiredOptions = <String>[
  'cancel',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--aumid',
  'app.x',
];

/// `cancel` command line giving the options of [_cancelWithRequiredOptions] in
/// the reverse order.
const _cancelWithReversedOptions = <String>[
  'cancel',
  '--aumid',
  'app.x',
  '--alarm',
  'a1',
  '--batch',
  'b1',
];

/// `list` command line with only the required `--aumid` and no `--db`.
const _listWithRequiredOptions = <String>['list', '--aumid', 'app.x'];

/// `list` command line with every required option and `--db`.
const _listWithAllOptions = <String>[
  ..._listWithRequiredOptions,
  '--db',
  'd.sqlite3',
];

/// `list` command line giving `--recorded-aumid`, an option of `w5-check` only.
const _listWithRecordedAumid = <String>[
  ..._listWithRequiredOptions,
  '--recorded-aumid',
  'app.x',
];

/// `re-register-all` command line with only the required `--aumid` and no `--db`.
const _reRegisterAllWithRequiredOptions = <String>[
  're-register-all',
  '--aumid',
  'app.x',
];

/// `show` command line with only the required `--aumid`.
const _showWithRequiredOptions = <String>['show', '--aumid', 'app.x'];

/// `register-reg` command line with every required option.
const _registerRegWithRequiredOptions = <String>[
  'register-reg',
  '--aumid',
  'app.x',
  '--display-name',
  'Kallr',
];

/// `unregister-reg` command line with every required option.
const _unregisterRegWithRequiredOptions = <String>[
  'unregister-reg',
  '--aumid',
  'app.x',
];

/// `cancel` command line with every required option and `--db`.
const _cancelWithAllOptions = <String>[
  ..._cancelWithRequiredOptions,
  '--db',
  'd.sqlite3',
];

/// `re-register-all` command line with every required option and `--db`.
const _reRegisterAllWithAllOptions = <String>[
  ..._reRegisterAllWithRequiredOptions,
  '--db',
  'd.sqlite3',
];

/// One table row: an input giving `--db d.sqlite3`, with its test ID branch.
typedef _DbCase = ({String branch, List<String> args});

/// `cancel` and `re-register-all` command lines, each giving `--db`.
const _linesWithDb = <_DbCase>[
  (branch: '01', args: _cancelWithAllOptions),
  (branch: '02', args: _reRegisterAllWithAllOptions),
];

/// One table row: the input of `parseArgs` and the expected result, with its test ID branch.
typedef _ParseCase = ({
  String branch,
  List<String> args,
  String command,
  Map<String, String> options,
});

/// Commands other than `add`, each with only its required options.
const _requiredOptionCommands = <_ParseCase>[
  (
    branch: '01',
    args: _cancelWithRequiredOptions,
    command: 'cancel',
    options: {'batch': 'b1', 'alarm': 'a1', 'aumid': 'app.x'},
  ),
  (
    branch: '02',
    args: _listWithRequiredOptions,
    command: 'list',
    options: {'aumid': 'app.x'},
  ),
  (
    branch: '03',
    args: _reRegisterAllWithRequiredOptions,
    command: 're-register-all',
    options: {'aumid': 'app.x'},
  ),
  (
    branch: '04',
    args: _showWithRequiredOptions,
    command: 'show',
    options: {'aumid': 'app.x'},
  ),
  (
    branch: '05',
    args: _registerRegWithRequiredOptions,
    command: 'register-reg',
    options: {'aumid': 'app.x', 'display-name': 'Kallr'},
  ),
  (
    branch: '06',
    args: _unregisterRegWithRequiredOptions,
    command: 'unregister-reg',
    options: {'aumid': 'app.x'},
  ),
  (
    branch: '07',
    args: _w5CheckWithRequiredOnly,
    command: 'w5-check',
    options: {'aumid': 'app.x'},
  ),
];

/// `list` command line giving `--aumid` in the `--name=value` form.
const _listWithEqualsFormAumid = <String>['list', '--aumid=app.x'];

/// One table row: an input of `parseArgs`, with its test ID branch.
typedef _LineCase = ({String branch, List<String> args});

/// One table row: an input `parseArgs` rejects and the `reason` its message
/// contains, with its test ID branch.
typedef _ReasonCase = ({String branch, List<String> args, String reason});

/// Command lines whose command name is missing or unknown.
const _invalidCommandNames = <_ReasonCase>[
  (branch: '01', args: [], reason: 'missing command name'),
  (
    branch: '02',
    args: ['frobnicate', '--aumid', 'app.x'],
    reason: 'unknown command: frobnicate',
  ),
  (
    branch: '03',
    args: ['--aumid', 'app.x'],
    reason: 'unknown command: --aumid',
  ),
];

/// Command lines whose options are malformed.
///
/// In `05`, `xxaumid` reads as `--aumid` if its first two characters are
/// dropped without checking that they are `--`. In `08`, `--title` is the last
/// word, and every other required option of `add` is given.
final _malformedOptionLines = <_ReasonCase>[
  (
    branch: '01',
    args: ['list', '--aumid', 'app.x', '--unknown', 'x'],
    reason: 'unknown option: --unknown',
  ),
  (branch: '02', args: ['list', '--aumid'], reason: 'missing value: --aumid'),
  (
    branch: '03',
    args: ['list', '--aumid', 'a', '--aumid', 'b'],
    reason: 'duplicate option: --aumid',
  ),
  (
    branch: '04',
    args: ['list', '--aumid', 'app.x', 'extra'],
    reason: 'unexpected argument: extra',
  ),
  (
    branch: '05',
    args: ['list', 'xxaumid', 'app.x'],
    reason: 'unexpected argument: xxaumid',
  ),
  (
    branch: '06',
    args: ['list', '--aumid', 'app.x', '--unknown=x'],
    reason: 'unknown option: --unknown',
  ),
  (
    branch: '07',
    args: ['list', '--aumid', 'a', '--aumid=b'],
    reason: 'duplicate option: --aumid',
  ),
  (
    branch: '08',
    args: [..._addReplacing('--title', []), '--title'],
    reason: 'missing value: --title',
  ),
  (
    branch: '09',
    args: [..._listWithAllOptions, '--db', 'e.sqlite3'],
    reason: 'duplicate option: --db',
  ),
];

/// One table row: an input giving the option `unknown` (with `--`) to a command
/// that does not accept it, with its test ID branch.
typedef _UnknownOptionCase = ({
  String branch,
  List<String> args,
  String unknown,
});

/// Returns a table row with test ID branch [branch], whose `args` are [line]
/// followed by [option] (with `--`), which the command of [line] does not
/// accept, and [value].
_UnknownOptionCase _unknownOptionCase(
  String branch,
  List<String> line,
  String option,
  String value,
) => (branch: branch, args: [...line, option, value], unknown: option);

/// Command lines giving `--db` to a command that does not accept it.
final _linesWithUnacceptedDb = <_UnknownOptionCase>[
  _unknownOptionCase('01', _showWithRequiredOptions, '--db', 'x.db'),
  _unknownOptionCase('02', _registerRegWithRequiredOptions, '--db', 'x.db'),
  _unknownOptionCase('03', _unregisterRegWithRequiredOptions, '--db', 'x.db'),
  _unknownOptionCase('04', _w5CheckWithRequiredOnly, '--db', 'x.db'),
];

/// Command lines each giving a required option of another command.
final _linesWithForeignRequiredOption = <_UnknownOptionCase>[
  _unknownOptionCase('01', _listWithRequiredOptions, '--batch', 'b1'),
  _unknownOptionCase('02', _cancelWithRequiredOptions, '--title', 't'),
  _unknownOptionCase('03', _showWithRequiredOptions, '--alarm', 'a1'),
  _unknownOptionCase('04', _showWithRequiredOptions, '--display-name', 'N'),
];

/// One table row: an input in which the required option `missing` is absent or
/// counts as absent, with its test ID branch.
typedef _MissingOptionCase = ({
  String branch,
  List<String> args,
  String missing,
});

/// Returns the command line [line] without [option] (with `--`) and the value
/// that follows it.
///
/// Throws [RangeError] when [option] is not in [line].
List<String> _without(List<String> line, String option) {
  final position = line.indexOf(option);
  return [...line.take(position), ...line.skip(position + 2)];
}

/// Returns the command line [line] with [option] (with `--`) and the value that
/// follows it replaced by [words], at the position [option] has in [line].
///
/// Throws [RangeError] when [option] is not in [line].
List<String> _replacing(List<String> line, String option, List<String> words) {
  final position = line.indexOf(option);
  return [...line.take(position), ...words, ...line.skip(position + 2)];
}

/// Returns the `add` command line with every required option and no `--db`,
/// with [option] (with `--`) and its value replaced by [words], at the position
/// [option] has in that line.
///
/// Throws [RangeError] when [option] is not a required option of `add`.
List<String> _addReplacing(String option, List<String> words) =>
    _replacing(_addWithRequiredOptions, option, words);

/// Returns the command line [line] giving [option] (with `--`) the value [value]
/// in the `--name value` form, at the position [option] has in [line].
///
/// Throws [RangeError] when [option] is not in [line].
List<String> _withValue(List<String> line, String option, String value) =>
    _replacing(line, option, [option, value]);

/// Returns the `add` command line with every required option and no `--db`,
/// giving [option] (with `--`) the value [value] in the `--name value` form, at
/// the position [option] has in that line.
///
/// Throws [RangeError] when [option] is not a required option of `add`.
List<String> _addWithValue(String option, String value) =>
    _withValue(_addWithRequiredOptions, option, value);

/// `add` command line giving `--title` the value `a=b` in the `--name=value`
/// form.
final _addWithEqualsFormTitle = _addReplacing('--title', ['--title=a=b']);

/// `add` command line giving `--title` a value with surrounding whitespace in
/// the `--name=value` form.
final _addWithPaddedEqualsFormTitle = _addReplacing('--title', ['--title= t ']);

/// `add` command line giving `--title` the value `a=b` in the `--name value`
/// form.
final _addWithEqualsInTitle = _addWithValue('--title', 'a=b');

/// `add` command line giving `--batch` a value with surrounding whitespace.
final _addWithPaddedBatch = _addWithValue('--batch', ' b1 ');

/// `add` command line giving `--alarm` a value with surrounding whitespace.
final _addWithPaddedAlarm = _addWithValue('--alarm', ' a1 ');

/// `add` command line giving `--aumid` a value with surrounding whitespace.
final _addWithPaddedAumid = _addWithValue('--aumid', ' app.x ');

/// `add` command line giving `--title` a value that starts with `--`.
final _addWithDashedTitle = _addWithValue('--title', '--foo');

/// `add` command line giving `--batch` a value that starts with `--`.
final _addWithDashedBatch = _addWithValue('--batch', '--foo');

/// `add` command line omitting the value of `--title`, so `--at` follows it.
const _addWithTitleValueOmitted = <String>[
  'add',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--title',
  '--at',
  '2026-12-01T09:00:00+09:00',
  '--aumid',
  'app.x',
];

/// `add` command line giving `--title` a value with surrounding whitespace.
final _addWithPaddedTitle = _addWithValue('--title', ' t ');

/// `add` command line giving `--at` a value with surrounding whitespace.
final _addWithPaddedAt = _addWithValue('--at', ' 2026-12-01T09:00:00+09:00 ');

/// `add` command line giving `--title` a value of Japanese text and an emoji.
final _addWithNonAsciiTitle = _addWithValue('--title', '会議🔔');

/// `add` command line giving `--title` a value with inner whitespace.
final _addWithSpacedTitle = _addWithValue('--title', 'a b');

/// `list` command line giving `--db` a value with surrounding whitespace.
const _listWithPaddedDb = <String>[
  ..._listWithRequiredOptions,
  '--db',
  ' d.sqlite3 ',
];

/// `register-reg` command line giving `--display-name` a value with surrounding
/// whitespace.
const _registerRegWithPaddedDisplayName = <String>[
  'register-reg',
  '--aumid',
  'app.x',
  '--display-name',
  ' Kallr ',
];

/// `w5-check` command line giving `--recorded-aumid` a value with surrounding
/// whitespace.
const _w5CheckWithPaddedRecordedAumid = <String>[
  ..._w5CheckWithRequiredOnly,
  '--recorded-aumid',
  ' app.x ',
];

/// `w5-check` command line giving `--recorded-permission` a value with
/// surrounding whitespace.
const _w5CheckWithPaddedRecordedPermission = <String>[
  ..._w5CheckWithRequiredOnly,
  '--recorded-permission',
  ' user ',
];

/// `w5-check` command line giving `--recorded-install-method` a value with
/// surrounding whitespace.
const _w5CheckWithPaddedRecordedInstallMethod = <String>[
  ..._w5CheckWithRequiredOnly,
  '--recorded-install-method',
  ' unpackaged ',
];

/// `w5-check` command line giving `--recorded-aumid` a value of only
/// whitespace.
const _w5CheckWithBlankRecordedAumid = <String>[
  ..._w5CheckWithRequiredOnly,
  '--recorded-aumid',
  '   ',
];

/// Returns the command line [line] giving [option] (with `--`) an empty value in
/// the `--name=value` form, at the position [option] has in [line].
///
/// Throws [RangeError] when [option] is not in [line].
List<String> _withEmptyEqualsValue(List<String> line, String option) =>
    _replacing(line, option, ['$option=']);

/// Returns a table row with test ID branch [branch], whose `args` are [line]
/// without the required option [missing] (with `--`) and its value.
///
/// Throws [RangeError] when [missing] is not in [line].
_MissingOptionCase _missingOptionCase(
  String branch,
  List<String> line,
  String missing,
) => (branch: branch, args: _without(line, missing), missing: missing);

/// `add` command lines each lacking one required option, without `--db`.
final _addLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _addWithRequiredOptions, '--batch'),
  _missingOptionCase('02', _addWithRequiredOptions, '--alarm'),
  _missingOptionCase('03', _addWithRequiredOptions, '--at'),
  _missingOptionCase('04', _addWithRequiredOptions, '--title'),
  _missingOptionCase('05', _addWithRequiredOptions, '--aumid'),
];

/// `cancel` command lines each lacking one required option, without `--db`.
final _cancelLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _cancelWithRequiredOptions, '--batch'),
  _missingOptionCase('02', _cancelWithRequiredOptions, '--alarm'),
  _missingOptionCase('03', _cancelWithRequiredOptions, '--aumid'),
];

/// `list` command lines each lacking one required option, without `--db`.
final _listLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _listWithRequiredOptions, '--aumid'),
];

/// `re-register-all` command lines each lacking one required option, without `--db`.
final _reRegisterAllLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _reRegisterAllWithRequiredOptions, '--aumid'),
];

/// `show` command lines each lacking one required option.
final _showLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _showWithRequiredOptions, '--aumid'),
];

/// `register-reg` command lines each lacking one required option.
final _registerRegLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _registerRegWithRequiredOptions, '--aumid'),
  _missingOptionCase('02', _registerRegWithRequiredOptions, '--display-name'),
];

/// `unregister-reg` command lines each lacking one required option.
final _unregisterRegLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _unregisterRegWithRequiredOptions, '--aumid'),
];

/// `w5-check` command lines each lacking one required option, with a
/// `--recorded-aumid` that does not stand in for `--aumid`.
final _w5CheckLinesMissingOption = <_MissingOptionCase>[
  _missingOptionCase('01', _w5CheckWithRecordedAumid, '--aumid'),
];

/// Command lines each giving one identifier or the display name a value that is
/// empty once surrounding whitespace is removed, in the `--name value` or the
/// `--name=value` form.
final _linesWithBlankValue = <_MissingOptionCase>[
  (branch: '01', args: _addWithValue('--batch', ''), missing: '--batch'),
  (branch: '02', args: _addWithValue('--batch', '   '), missing: '--batch'),
  (
    branch: '03',
    args: _withValue(_cancelWithRequiredOptions, '--alarm', '   '),
    missing: '--alarm',
  ),
  (
    branch: '04',
    args: _withValue(_listWithRequiredOptions, '--aumid', '   '),
    missing: '--aumid',
  ),
  (
    branch: '05',
    args: _withValue(_registerRegWithRequiredOptions, '--display-name', '   '),
    missing: '--display-name',
  ),
  (
    branch: '06',
    args: _withEmptyEqualsValue(_addWithRequiredOptions, '--batch'),
    missing: '--batch',
  ),
  (
    branch: '07',
    args: _withValue(_cancelWithRequiredOptions, '--alarm', ''),
    missing: '--alarm',
  ),
  (
    branch: '08',
    args: _withEmptyEqualsValue(_cancelWithRequiredOptions, '--alarm'),
    missing: '--alarm',
  ),
  (
    branch: '09',
    args: _withValue(_listWithRequiredOptions, '--aumid', ''),
    missing: '--aumid',
  ),
  (
    branch: '10',
    args: _withEmptyEqualsValue(_listWithRequiredOptions, '--aumid'),
    missing: '--aumid',
  ),
  (
    branch: '11',
    args: _withValue(_registerRegWithRequiredOptions, '--display-name', ''),
    missing: '--display-name',
  ),
  (
    branch: '12',
    args: _withEmptyEqualsValue(
      _registerRegWithRequiredOptions,
      '--display-name',
    ),
    missing: '--display-name',
  ),
];

/// `add` command lines giving `--title` an empty value, in the `--name value`
/// and the `--name=value` form.
final _addLinesWithEmptyTitle = <_LineCase>[
  (branch: '01', args: _addWithValue('--title', '')),
  (
    branch: '02',
    args: _withEmptyEqualsValue(_addWithRequiredOptions, '--title'),
  ),
];

/// `list` command lines giving the optional `--db` a value that is empty once
/// surrounding whitespace is removed.
final _linesWithBlankDb = <_LineCase>[
  (branch: '01', args: _withValue(_listWithAllOptions, '--db', '')),
  (branch: '02', args: _withValue(_listWithAllOptions, '--db', '   ')),
];

/// Returns a matcher for a call that throws [UsageException] whose message
/// contains [reason].
///
/// The message is checked too, so a rejection for another reason does not match.
Matcher _throwsUsageError(String reason) => throwsA(
  isA<UsageException>().having((e) => e.message, 'message', contains(reason)),
);

/// Returns a matcher for a call that throws [UsageException] reporting the
/// required option [missing] (with `--`) as missing.
///
/// A rejection for another reason does not match.
Matcher _throwsMissingOption(String missing) =>
    _throwsUsageError('missing required option: $missing');

/// Returns a matcher for a call that throws [UsageException] reporting the
/// option [unknown] (with `--`) as unknown.
///
/// A rejection for another reason does not match.
Matcher _throwsUnknownOption(String unknown) =>
    _throwsUsageError('unknown option: $unknown');

void main() {
  group('parseArgs', () {
    group('T-WDV-ARG: parseArgs', () {
      group('Given: add の必須オプションと --db をすべて指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-01: command が add になる', () {
            final result = parseArgs(_addWithAllOptions);

            expect(result.command, 'add');
          });

          test('[Normal] T-WDV-ARG-02: options は -- を除いた名前をキーに指定値を持つ', () {
            final result = parseArgs(_addWithAllOptions);

            expect(result.options, {
              'batch': 'b1',
              'alarm': 'a1',
              'at': '2026-12-01T09:00:00+09:00',
              'title': 't',
              'aumid': 'app.x',
              'db': 'd.sqlite3',
            });
          });
        });
      });

      group('Given: add 以外の各コマンドを必須オプションだけで指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          for (final row in _requiredOptionCommands) {
            test(
              '[Normal] T-WDV-ARG-03-${row.branch}: ${row.args.join(' ')} -> ${row.command} ${row.options}',
              () {
                final result = parseArgs(row.args);

                expect(result.command, row.command);
                expect(result.options, row.options);
              },
            );
          }
        });
      });

      group('Given: --name=value 形式でオプションを指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-04: --aumid=app.x は --aumid app.x と同じ options になる', () {
            final result = parseArgs(_listWithEqualsFormAumid);

            expect(result.options, {'aumid': 'app.x'});
          });

          test('[Normal] T-WDV-ARG-22: --title=a=b の options は a=b になる', () {
            final result = parseArgs(_addWithEqualsFormTitle);

            expect(result.options['title'], 'a=b');
          });

          test('[Normal] T-WDV-ARG-45: "--title= t " の options は t になる', () {
            final result = parseArgs(_addWithPaddedEqualsFormTitle);

            expect(result.options['title'], 't');
          });
        });
      });

      group('Given: add を --db なしで指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-07: options は指定した必須オプションだけを持つ', () {
            final result = parseArgs(_addWithRequiredOptions);

            expect(result.options, {
              'batch': 'b1',
              'alarm': 'a1',
              'at': '2026-12-01T09:00:00+09:00',
              'title': 't',
              'aumid': 'app.x',
            });
          });
        });
      });

      group('Given: list の --aumid と --db を指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-14: options は aumid と db だけを持つ', () {
            final result = parseArgs(_listWithAllOptions);

            expect(result.options, {'aumid': 'app.x', 'db': 'd.sqlite3'});
          });
        });
      });

      group('Given: --db を受け付けるコマンドに --db を指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          for (final row in _linesWithDb) {
            test(
              '[Normal] T-WDV-ARG-15-${row.branch}: ${row.args.join(' ')} -> db d.sqlite3',
              () {
                final result = parseArgs(row.args);

                expect(result.options['db'], 'd.sqlite3');
              },
            );
          }
        });
      });

      group('Given: w5-check の --recorded-* をすべて指定した引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-16: options の recorded-* は指定値を持つ', () {
            final result = parseArgs(_w5CheckWithAllRecorded);

            expect(result.options['recorded-aumid'], 'app.x');
            expect(result.options['recorded-permission'], 'user');
            expect(result.options['recorded-install-method'], 'unpackaged');
          });
        });
      });

      group('Given: add の識別子オプション 1 つの値の前後に空白がある引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-18: --batch " b1 " の options は b1 になる', () {
            final result = parseArgs(_addWithPaddedBatch);

            expect(result.options['batch'], 'b1');
          });

          test('[Normal] T-WDV-ARG-19: --alarm " a1 " の options は a1 になる', () {
            final result = parseArgs(_addWithPaddedAlarm);

            expect(result.options['alarm'], 'a1');
          });

          test(
            '[Normal] T-WDV-ARG-20: --aumid " app.x " の options は app.x になる',
            () {
              final result = parseArgs(_addWithPaddedAumid);

              expect(result.options['aumid'], 'app.x');
            },
          );
        });
      });

      group('Given: 識別子以外のオプション 1 つの値の前後に空白がある引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-24: --title " t " の options は t になる', () {
            final result = parseArgs(_addWithPaddedTitle);

            expect(result.options['title'], 't');
          });

          test('[Normal] T-WDV-ARG-25: --at " 2026-12-01T09:00:00+09:00 " の options は 2026-12-01T09:00:00+09:00 になる', () {
            final result = parseArgs(_addWithPaddedAt);

            expect(result.options['at'], '2026-12-01T09:00:00+09:00');
          });

          test('[Normal] T-WDV-ARG-26: --db " d.sqlite3 " の options は d.sqlite3 になる', () {
            final result = parseArgs(_listWithPaddedDb);

            expect(result.options['db'], 'd.sqlite3');
          });

          test('[Normal] T-WDV-ARG-27: --display-name " Kallr " の options は Kallr になる', () {
            final result = parseArgs(_registerRegWithPaddedDisplayName);

            expect(result.options['display-name'], 'Kallr');
          });

          test('[Normal] T-WDV-ARG-28: --recorded-aumid " app.x " の options は app.x になる', () {
            final result = parseArgs(_w5CheckWithPaddedRecordedAumid);

            expect(result.options['recorded-aumid'], 'app.x');
          });

          test('[Normal] T-WDV-ARG-29: --recorded-permission " user " の options は user になる', () {
            final result = parseArgs(_w5CheckWithPaddedRecordedPermission);

            expect(result.options['recorded-permission'], 'user');
          });

          test('[Normal] T-WDV-ARG-30: --recorded-install-method " unpackaged " の options は unpackaged になる', () {
            final result = parseArgs(_w5CheckWithPaddedRecordedInstallMethod);

            expect(result.options['recorded-install-method'], 'unpackaged');
          });
        });
      });

      group('Given: add の --title の値が -- で始まる引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test(
            '[Normal] T-WDV-ARG-21: --title --foo の options は --foo になる',
            () {
              final result = parseArgs(_addWithDashedTitle);

              expect(result.options['title'], '--foo');
              expect(result.options['aumid'], 'app.x');
            },
          );
        });
      });

      group('Given: add の --batch の値が -- で始まる引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test(
            '[Normal] T-WDV-ARG-40: --batch --foo の options は --foo になる',
            () {
              final result = parseArgs(_addWithDashedBatch);

              expect(result.options['batch'], '--foo');
            },
          );
        });
      });

      group('Given: add の --title の値が = を含む引数列', () {
        group('When: parseArgs を呼ぶ', () {
          test('[Normal] T-WDV-ARG-23: --title a=b の options は a=b になる', () {
            final result = parseArgs(_addWithEqualsInTitle);

            expect(result.options['title'], 'a=b');
          });
        });
      });

      group('Given: add の --title の値が非 ASCII の文字を含む引数列', () {
        group('When: エッジケース', () {
          test('[Edge] T-WDV-ARG-36: --title 会議🔔 の options は 会議🔔 になる', () {
            final result = parseArgs(_addWithNonAsciiTitle);

            expect(result.options['title'], '会議🔔');
          });
        });
      });

      group('Given: add の --title の値が内部に空白を含む引数列', () {
        group('When: エッジケース', () {
          test('[Edge] T-WDV-ARG-37: --title "a b" の options は a b になる', () {
            final result = parseArgs(_addWithSpacedTitle);

            expect(result.options['title'], 'a b');
          });
        });
      });

      group('Given: add の --title の値が空の引数列', () {
        group('When: エッジケース', () {
          for (final row in _addLinesWithEmptyTitle) {
            test(
              '[Edge] T-WDV-ARG-46-${row.branch}: ${row.args} -> title は空文字',
              () {
                final result = parseArgs(row.args);

                expect(result.options['title'], '');
              },
            );
          }
        });
      });

      group('Given: w5-check の任意オプションの値が空白だけの引数列', () {
        group('When: エッジケース', () {
          test(
            '[Edge] T-WDV-ARG-38: --recorded-aumid "   " の options は空文字になる',
            () {
              final result = parseArgs(_w5CheckWithBlankRecordedAumid);

              expect(result.options['recorded-aumid'], '');
            },
          );
        });
      });

      group('Given: cancel のオプションを逆の順に指定した引数列', () {
        group('When: エッジケース', () {
          test('[Edge] T-WDV-ARG-39: --aumid, --alarm, --batch の順でも options は同じになる', () {
            final result = parseArgs(_cancelWithReversedOptions);

            expect(result.options, {
              'batch': 'b1',
              'alarm': 'a1',
              'aumid': 'app.x',
            });
          });
        });
      });

      group('Given: add の --title の値を省略して --at を続けた引数列', () {
        group('When: エッジケース', () {
          test('[Edge] T-WDV-ARG-41: --title --at 日時 は日時が余分な引数でエラーになる', () {
            expect(
              () => parseArgs(_addWithTitleValueOmitted),
              _throwsUsageError(
                'unexpected argument: 2026-12-01T09:00:00+09:00',
              ),
            );
          });
        });
      });

      group('Given: コマンド名が無いか未知の引数列', () {
        group('When: 異常系', () {
          for (final row in _invalidCommandNames) {
            test(
              '[Error] T-WDV-ARG-08-${row.branch}: ${row.args} -> UsageException (${row.reason})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsUsageError(row.reason),
                );
              },
            );
          }
        });
      });

      group('Given: オプションの形式が不正な引数列', () {
        group('When: 異常系', () {
          for (final row in _malformedOptionLines) {
            test(
              '[Error] T-WDV-ARG-09-${row.branch}: ${row.args} -> UsageException (${row.reason})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsUsageError(row.reason),
                );
              },
            );
          }
        });
      });

      group('Given: --db を受け付けないコマンドに --db を指定した引数列', () {
        group('When: 異常系', () {
          for (final row in _linesWithUnacceptedDb) {
            test(
              '[Error] T-WDV-ARG-17-${row.branch}: ${row.args} -> UsageException (unknown ${row.unknown})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsUnknownOption(row.unknown),
                );
              },
            );
          }
        });
      });

      group('Given: 他のコマンド用の必須オプションを指定した引数列', () {
        group('When: 異常系', () {
          for (final row in _linesWithForeignRequiredOption) {
            test(
              '[Error] T-WDV-ARG-42-${row.branch}: ${row.args} -> UsageException (unknown ${row.unknown})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsUnknownOption(row.unknown),
                );
              },
            );
          }
        });
      });

      group('Given: list に --recorded-aumid を指定した引数列', () {
        group('When: 異常系', () {
          test('[Error] T-WDV-ARG-43: list --recorded-aumid -> UsageException (unknown --recorded-aumid)', () {
            expect(
              () => parseArgs(_listWithRecordedAumid),
              _throwsUnknownOption('--recorded-aumid'),
            );
          });
        });
      });

      group('Given: add の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _addLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-10-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: cancel の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _cancelLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-11-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: list の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _listLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-12-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: re-register-all の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _reRegisterAllLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-13-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: show の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _showLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-31-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: register-reg の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _registerRegLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-32-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: unregister-reg の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _unregisterRegLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-33-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: w5-check の必須オプションが 1 つ欠けた引数列', () {
        group('When: 異常系', () {
          for (final row in _w5CheckLinesMissingOption) {
            test(
              '[Error] T-WDV-ARG-34-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: 識別子か表示名のオプション 1 つの値が空か空白だけの引数列', () {
        group('When: エッジケース', () {
          for (final row in _linesWithBlankValue) {
            test(
              '[Edge] T-WDV-ARG-35-${row.branch}: ${row.args} -> UsageException (missing ${row.missing})',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsMissingOption(row.missing),
                );
              },
            );
          }
        });
      });

      group('Given: list の --db の値が空か空白だけの引数列', () {
        group('When: エッジケース', () {
          for (final row in _linesWithBlankDb) {
            test(
              '[Edge] T-WDV-ARG-44-${row.branch}: ${row.args} -> UsageException (empty value: --db)',
              () {
                expect(
                  () => parseArgs(row.args),
                  _throwsUsageError('empty value: --db'),
                );
              },
            );
          }
        });
      });
    });
  });
}
