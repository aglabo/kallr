// src: lib/cli/commands.dart
// @(#) : command table of the PoC CLI
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'dart:io';

import '../environment/notification_environment.dart';
import '../environment/permission_probe.dart';
import '../environment/w5_check.dart';
import '../models.dart';
import '../schedule/clock_provider.dart';
import '../schedule/parse_at.dart';
import '../schedule/scheduling_service.dart';
import '../schedule/toast_scheduler.dart';
import '../store/default_db_path.dart';
import '../store/mapping_table.dart';
import '../tag/providers.dart';
import 'format.dart';

/// Opens the store at `path` and returns its mapping table and machine id
/// provider.
typedef SqliteStoreFactory = _Store Function(String path);

/// What one command runs with: the parsed options and the injected
/// dependencies.
final class CommandContext {
  /// Creates the context from its field values.
  const CommandContext({
    required this.options,
    required this.env,
    required this.schedulerFor,
    required this.permissionProbe,
    required this.clock,
    required this.random,
    required this.openStore,
    this.out,
  });

  /// Option values keyed by the option name without `--`.
  final Map<String, String> options;

  /// Notification environment of the OS.
  final NotificationEnvironment env;

  /// Returns the scheduler for an AUMID.
  final ToastScheduler Function(String aumid) schedulerFor;

  /// Observes the permission for `w5-check`.
  final PermissionProbe permissionProbe;

  /// Clock `add` builds a Tag from.
  final ClockProvider clock;

  /// Random source `add` builds a Tag from.
  final RandomSourceProvider random;

  /// Opens the store of a command that uses one.
  final SqliteStoreFactory openStore;

  /// Sink of the command output, or null to write nothing.
  final StringSink? out;

  /// Value of `--aumid`.
  // Every command requires --aumid, so parseArgs guarantees it.
  String get aumid => options['aumid']!;

  /// Opens the store at `--db` and builds the service on it for `--aumid`.
  ///
  /// The store is the one at the [defaultDbPath] of [Platform.environment]
  /// when `--db` is omitted. Every call opens the store anew.
  SchedulingService openService() => _serviceOn(_openStore());

  /// Builds the service of [openService], but opens the store only when the
  /// service first uses the mapping table or the machine id, and then once.
  SchedulingService deferredService() {
    final store = _DeferredStore(_openStore);
    return _serviceOn((table: store, machineId: store));
  }

  /// Opens the store at the path described at [openService].
  _Store _openStore() =>
      openStore(options['db'] ?? defaultDbPath(Platform.environment));

  /// Builds the service on [store] for `--aumid`.
  SchedulingService _serviceOn(_Store store) => SchedulingService(
    env: env,
    scheduler: schedulerFor(aumid),
    table: store.table,
    clock: clock,
    random: random,
    machineId: store.machineId,
  );
}

/// Mapping table and machine id provider of an opened store.
typedef _Store = ({MappingTable table, MachineIdProvider machineId});

/// Store that is opened on the first call of any of its members; every call
/// is passed on to that one opened store.
final class _DeferredStore implements MappingTable, MachineIdProvider {
  /// Creates the store that [_open] opens.
  _DeferredStore(this._open);

  final _Store Function() _open;

  late final _Store _store = _open();

  @override
  String machineId() => _store.machineId.machineId();

  @override
  MappingRecord? get(String batchId, String alarmId) =>
      _store.table.get(batchId, alarmId);

  @override
  void put(MappingRecord record) => _store.table.put(record);

  @override
  int replace(MappingRecord record) => _store.table.replace(record);

  @override
  List<PendingRemoval> pendingRemovals() => _store.table.pendingRemovals();

  @override
  void completeRemoval(int queueId) => _store.table.completeRemoval(queueId);

  @override
  void abortReplacement(int queueId) => _store.table.abortReplacement(queueId);

  @override
  int purgeCompletedQueue() => _store.table.purgeCompletedQueue();

  @override
  void remove(String batchId, String alarmId) =>
      _store.table.remove(batchId, alarmId);

  @override
  List<MappingRecord> all() => _store.table.all();

  @override
  Set<String> tags() => _store.table.tags();
}

/// Runs one command with [context] and returns the exit code.
typedef Command = int Function(CommandContext context);

/// Commands keyed by name: one for every name `parseArgs` accepts.
const commands = <String, Command>{
  'add': _add,
  'cancel': _cancel,
  'list': _list,
  're-register-all': _reRegisterAll,
  'show': _show,
  'register-reg': _registerReg,
  'unregister-reg': _unregisterReg,
  'w5-check': _w5Check,
};

/// `add`: registers the notification and writes the new Tag to
/// [CommandContext.out] as one line. Returns 0.
///
/// `--at` is parsed before the store is opened, and the store is opened only
/// after the service has found notifications available.
int _add(CommandContext context) {
  final options = context.options;
  final at = parseAt(options['at']!);
  final record = context.deferredService().add(
    batchId: options['batch']!,
    alarmId: options['alarm']!,
    at: at,
    title: options['title']!,
    aumid: context.aumid,
  );
  context.out?.writeln(record.tag);
  return 0;
}

/// `cancel`: cancels the notification of `--batch` and `--alarm`. Returns 0.
int _cancel(CommandContext context) {
  context.openService().cancel(
    batchId: context.options['batch']!,
    alarmId: context.options['alarm']!,
  );
  return 0;
}

/// `list`: writes every schedule entry to [CommandContext.out] as one line of
/// [formatListLine]. Returns 0.
int _list(CommandContext context) {
  for (final line in context.openService().list().map(formatListLine)) {
    context.out?.writeln(line);
  }
  return 0;
}

/// `re-register-all`: registers the stored records again, writes the report to
/// [CommandContext.out] as the lines of [formatReRegisterReport], and returns
/// the exit code of the report.
int _reRegisterAll(CommandContext context) {
  final report = context.openService().reRegisterAll(aumid: context.aumid);
  context.out?.writeln(formatReRegisterReport(report));
  return report.exitCode;
}

/// `show`: checks the environment for `--aumid`, without opening the store, and
/// writes the result to [CommandContext.out] as the lines of
/// [formatAvailability]. Returns 0 when notifications can be shown, otherwise
/// 3, without throwing.
int _show(CommandContext context) {
  final availability = context.env.check(context.aumid);
  context.out?.writeln(formatAvailability(availability));
  return availability.ok ? 0 : 3;
}

/// `register-reg`: registers `--aumid` with `--display-name`, without opening
/// the store. Returns 0.
int _registerReg(CommandContext context) {
  context.env.register(context.aumid, context.options['display-name']!);
  return 0;
}

/// `unregister-reg`: unregisters `--aumid`, without opening the store.
/// Returns 0.
int _unregisterReg(CommandContext context) {
  context.env.unregister(context.aumid);
  return 0;
}

/// `w5-check`: checks the `--recorded-*` values with [w5Check], without
/// opening the store, writes the report to [CommandContext.out] as the lines of
/// [formatW5Report], and returns the exit code of the report.
int _w5Check(CommandContext context) {
  final options = context.options;
  final input = W5Input(
    recordedAumid: options['recorded-aumid'],
    recordedPermission: options['recorded-permission'],
    recordedInstallMethod: options['recorded-install-method'],
  );
  final report = w5Check(input, context.env, context.permissionProbe);
  context.out?.writeln(formatW5Report(report));
  return report.exitCode;
}
