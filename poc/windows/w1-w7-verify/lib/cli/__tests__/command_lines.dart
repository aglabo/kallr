// src: lib/cli/__tests__/command_lines.dart
// @(#) : Base command lines shared by the parseArgs and run tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

/// `add` command line with every required option and no `--db`.
const addLine = <String>[
  'add',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--at',
  '2026-12-01T09:00:00',
  '--title',
  't',
  '--aumid',
  'app.x',
];

/// `cancel` command line with every required option and no `--db`.
const cancelLine = <String>[
  'cancel',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--aumid',
  'app.x',
];

/// `list` command line with every required option and no `--db`.
const listLine = <String>['list', '--aumid', 'app.x'];

/// `re-register-all` command line with every required option and no `--db`.
const reRegisterAllLine = <String>['re-register-all', '--aumid', 'app.x'];

/// `show` command line.
const showLine = <String>['show', '--aumid', 'app.x'];

/// `register-reg` command line.
const registerRegLine = <String>[
  'register-reg',
  '--aumid',
  'app.x',
  '--display-name',
  'Kallr',
];

/// `unregister-reg` command line.
const unregisterRegLine = <String>['unregister-reg', '--aumid', 'app.x'];

/// `w5-check` command line with only `--aumid` and no `--recorded-*`.
const w5CheckLine = <String>['w5-check', '--aumid', 'app.x'];

/// [w5CheckLine] with every `--recorded-*`; the values match the run fakes.
const w5CheckRecordedLine = <String>[
  ...w5CheckLine,
  '--recorded-aumid',
  'app.x',
  '--recorded-permission',
  'user',
  '--recorded-install-method',
  'unpackaged',
];

/// Returns [line] with `--db` [path] appended.
List<String> withDb(List<String> line, String path) => [...line, '--db', path];

/// Returns [line] with [option] (with `--`) and the value that follows it
/// replaced by [words], at the position [option] has in [line].
///
/// Throws [RangeError] when [option] is not in [line].
List<String> replacingOption(
  List<String> line,
  String option,
  List<String> words,
) {
  final position = line.indexOf(option);
  return [...line.take(position), ...words, ...line.skip(position + 2)];
}

/// Returns [line] without [option] (with `--`) and the value that follows it.
///
/// Throws [RangeError] when [option] is not in [line].
List<String> withoutOption(List<String> line, String option) =>
    replacingOption(line, option, const []);

/// Returns [line] giving [option] (with `--`) the value [value] in the
/// `--name value` form, at the position [option] has in [line].
///
/// Throws [RangeError] when [option] is not in [line].
List<String> withValue(List<String> line, String option, String value) =>
    replacingOption(line, option, [option, value]);
