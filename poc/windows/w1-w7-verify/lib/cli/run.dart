// src: lib/cli/run.dart
// @(#) : run one command of the PoC CLI
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../environment/notification_environment.dart';
import '../environment/permission_probe.dart';
import '../environment/require_aumid.dart';
import '../errors.dart';
import '../schedule/clock_provider.dart';
import '../schedule/toast_scheduler.dart';
import '../tag/providers.dart';
import 'args.dart';
import 'commands.dart';

export 'commands.dart' show SqliteStoreFactory;

/// Runs the command line [args] with its entry in [commands] and returns the
/// exit code: that of the report for `re-register-all` and `w5-check`, 3 for a
/// `show` whose check result is not ok, otherwise 0 when the command succeeds.
///
/// The `--aumid` of every command is checked with [requireAumid] right after
/// [parseArgs]: one it rejects is a [UsageException], thrown before [openStore],
/// [schedulerFor], [env] or [permissionProbe] is used. `--recorded-aumid` is not
/// checked here.
///
/// `add`, `cancel`, `list` and `re-register-all` open the store with
/// [openStore] and use the scheduler [schedulerFor] returns for `--aumid`; see
/// [CommandContext.openService] for the store path. `add` opens the store only
/// after [env] has reported that notifications can be shown. `show`,
/// `register-reg` and `unregister-reg` go to [env] only. `w5-check` observes
/// the permission with [permissionProbe]. [clock] and [random] are what `add`
/// builds a Tag from. A successful `add` writes the new Tag to [out] as one
/// line, `list` writes one tab separated line per schedule entry,
/// `re-register-all` writes four count lines followed by one tab separated line
/// per record of the report, `show` writes the check result as five
/// `name: value` lines, and `w5-check` writes one
/// `field: status (recorded=..., observed=...)` line per field of the report.
/// No other command writes to [out].
///
/// Nothing thrown by [parseArgs], [requireAumid] or the command, an [Error]
/// included, leaves this function: it is turned into the exit code, 1 for
/// [UsageException] and [ArgumentError], 3 for [UnavailableException], and 2
/// for anything else, including [RangeError] although it is an [ArgumentError].
/// It also writes one line to [err]: the message of a [UsageException],
/// [NotFoundException] or [StorageException] and of an [ArgumentError] that has
/// one and is not a [RangeError], `availability.reason` of an
/// [UnavailableException], and `toString()` of anything else. Nothing is written
/// to [err] when nothing is thrown, or when [err] is null.
Future<int> run(
  List<String> args, {
  required NotificationEnvironment env,
  required ToastScheduler Function(String aumid) schedulerFor,
  required PermissionProbe permissionProbe,
  required ClockProvider clock,
  required RandomSourceProvider random,
  required SqliteStoreFactory openStore,
  StringSink? out,
  StringSink? err,
}) async {
  try {
    final ParsedArgs(:command, :options) = parseArgs(args);
    // Every command requires --aumid, so parseArgs guarantees it.
    requireAumid(options['aumid']!);
    final context = CommandContext(
      options: options,
      env: env,
      schedulerFor: schedulerFor,
      permissionProbe: permissionProbe,
      clock: clock,
      random: random,
      openStore: openStore,
      out: out,
    );
    // parseArgs accepts only names that are keys of commands.
    return commands[command]!(context);
  } catch (error) {
    err?.writeln(_errorTextFor(error));
    return _exitCodeFor(error);
  }
}

/// Exit code of [error], a failure [run] caught: 1 for a usage error, 3 when
/// notifications are unavailable, and 2 for anything else, a [RangeError]
/// included.
int _exitCodeFor(Object error) => switch (error) {
  // An internal fault, unlike the other ArgumentErrors.
  RangeError() => 2,
  UsageException() || ArgumentError() => 1,
  UnavailableException() => 3,
  _ => 2,
};

/// Value [run] writes to its `err` for [error], a failure it caught: the reason
/// of the failed check when notifications are unavailable, the message of the
/// errors that have a plain one, and `toString()` of anything else, which covers
/// a [RangeError] and an [ArgumentError] without a message.
Object? _errorTextFor(Object error) => switch (error) {
  UsageException(:final message) ||
  NotFoundException(:final message) ||
  StorageException(:final message) => message,
  ArgumentError(:final Object message) when error is! RangeError => message,
  UnavailableException(:final availability) => availability.reason,
  _ => error.toString(),
};
