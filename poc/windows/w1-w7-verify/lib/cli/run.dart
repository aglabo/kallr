// src: lib/cli/run.dart
// @(#) : run one command of the PoC CLI
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../environment/notification_environment.dart';
import '../environment/permission_probe.dart';
import '../schedule/clock_provider.dart';
import '../schedule/toast_scheduler.dart';
import '../tag/providers.dart';
import 'args.dart';
import 'commands.dart';

export 'commands.dart' show SqliteStoreFactory;

/// Runs the command line [args] with its entry in [commands] and returns the
/// exit code: that of the report for `re-register-all` and `w5-check`,
/// otherwise 0.
///
/// `add`, `cancel`, `list` and `re-register-all` open the store with
/// [openStore] and use the scheduler [schedulerFor] returns for `--aumid`; see
/// [CommandContext.openService] for the store path. `show`, `register-reg` and
/// `unregister-reg` go to [env] only. `w5-check` observes the permission with
/// [permissionProbe]. [clock] and [random] are what `add` builds a Tag from. A
/// successful `add` writes the new Tag to [out] as one line, `list` writes one
/// tab separated line per schedule entry, `show` writes the check result as
/// five `name: value` lines, and `w5-check` writes one
/// `field: status (recorded=..., observed=...)` line per field of the report.
/// No other command writes to [out] yet, and nothing is written to [err] yet.
///
/// Errors are not turned into exit codes: those of [parseArgs] and of the
/// command propagate.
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
  final ParsedArgs(:command, :options) = parseArgs(args);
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
}
