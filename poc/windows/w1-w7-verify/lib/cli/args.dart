// src: lib/cli/args.dart
// @(#) : parse the command line of the PoC CLI
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';

/// Option names (without `--`) of one command: those in `mandatory` must be
/// given, those in `optional` are accepted without a presence check.
typedef _CommandOptions = ({Set<String> mandatory, Set<String> optional});

/// Command names [parseArgs] accepts, each with the options it accepts.
const _commandOptions = <String, _CommandOptions>{
  'add': (
    mandatory: {'batch', 'alarm', 'at', 'title', 'aumid'},
    optional: {'db'},
  ),
  'cancel': (mandatory: {'batch', 'alarm', 'aumid'}, optional: {'db'}),
  'list': (mandatory: {'aumid'}, optional: {'db'}),
  're-register-all': (mandatory: {'aumid'}, optional: {'db'}),
  'show': (mandatory: {'aumid'}, optional: {}),
  'register-reg': (mandatory: {'aumid', 'display-name'}, optional: {}),
  'unregister-reg': (mandatory: {'aumid'}, optional: {}),
  'w5-check': (
    mandatory: {'aumid'},
    optional: {
      'recorded-aumid',
      'recorded-permission',
      'recorded-install-method',
    },
  ),
};

/// Mandatory option names (without `--`) whose empty value counts as missing.
const _nonEmptyOptions = <String>{'batch', 'alarm', 'aumid', 'display-name'};

/// Command line split into the command name and its options.
final class ParsedArgs {
  const ParsedArgs(this.command, this.options);

  /// Command name (the first argument).
  final String command;

  /// Option values keyed by the option name without `--`. No value has
  /// surrounding whitespace; inner whitespace is as given.
  final Map<String, String> options;
}

/// Parses [args] into the command name and its options.
///
/// The arguments after the command name are read as `--name value` pairs or
/// as `--name=value`, which is split at the first `=`. The word after `--name`
/// is its value even if it starts with `--`. Every value is stored without
/// surrounding whitespace; inner whitespace is kept. Required options are
/// checked, per command, after all arguments are read; a required `--batch`,
/// `--alarm`, `--aumid` or `--display-name` that is empty once trimmed counts as
/// missing. `--db` may be omitted, but not given empty once trimmed.
///
/// Throws [UsageException] when [args] is empty or its first argument is not a
/// known command name, and for an option the command does not accept, a
/// repeated option, a missing value, an extra argument that does not start
/// with `--`, a missing required option, or a `--db` that is empty once
/// trimmed.
ParsedArgs parseArgs(List<String> args) {
  if (args.isEmpty) {
    throw const UsageException('missing command name');
  }
  final command = args.first;
  final spec = _commandOptions[command];
  if (spec == null) {
    throw UsageException('unknown command: $command');
  }
  final options = _parseOptions(args.skip(1), {
    ...spec.mandatory,
    ...spec.optional,
  });
  _checkMandatory(spec.mandatory, given: options);
  _checkDb(options['db']);
  return ParsedArgs(command, options);
}

/// Checks that every option of [mandatory] is in [given], the option values
/// keyed by name. An option of [_nonEmptyOptions] with an empty value is
/// missing too.
///
/// Throws [UsageException] naming the first one that is missing.
void _checkMandatory(
  Set<String> mandatory, {
  required Map<String, String> given,
}) {
  final missing = mandatory.where((name) {
    final value = given[name];
    return value == null || (value.isEmpty && _nonEmptyOptions.contains(name));
  });
  if (missing.isNotEmpty) {
    throw UsageException('missing required option: --${missing.first}');
  }
}

/// Checks that [db], the value of the optional `--db` or null when it is
/// omitted, is not empty.
///
/// Throws [UsageException] when it is empty.
void _checkDb(String? db) {
  if (db == '') {
    throw const UsageException('empty value: --db');
  }
}

/// Reads [words] as options, each named in [allowed] and given at most once,
/// and returns their values keyed by name, each without surrounding
/// whitespace.
///
/// Throws [UsageException] for a word in an option position that does not start
/// with `--`, an unknown or repeated option, or a missing value.
Map<String, String> _parseOptions(Iterable<String> words, Set<String> allowed) {
  final options = <String, String>{};
  final rest = words.iterator;
  while (rest.moveNext()) {
    final (name, inlineValue) = _splitOption(rest.current);
    _checkName(name, allowed: allowed, given: options.keys);
    final value = inlineValue ?? _takeValue(rest, name);
    options[name] = value.trim();
  }
  return options;
}

/// Splits the option [word] at its first `=` into the name without `--` and
/// the value, which is null when [word] has no `=`.
///
/// Throws [UsageException] when [word] does not start with `--`.
(String, String?) _splitOption(String word) {
  if (!word.startsWith('--')) {
    throw UsageException('unexpected argument: $word');
  }
  final option = word.substring(2);
  final separator = option.indexOf('=');
  return separator < 0
      ? (option, null)
      : (option.substring(0, separator), option.substring(separator + 1));
}

/// Checks that the option [name] is one of [allowed] and not yet in [given].
///
/// Throws [UsageException] when it is unknown or repeated.
void _checkName(
  String name, {
  required Set<String> allowed,
  required Iterable<String> given,
}) {
  if (!allowed.contains(name)) {
    throw UsageException('unknown option: --$name');
  }
  if (given.contains(name)) {
    throw UsageException('duplicate option: --$name');
  }
}

/// Consumes the word after `--[name]` from [words] and returns it as the value,
/// even if it starts with `--`.
///
/// Throws [UsageException] when no word is left.
String _takeValue(Iterator<String> words, String name) {
  if (!words.moveNext()) {
    throw UsageException('missing value: --$name');
  }
  return words.current;
}
