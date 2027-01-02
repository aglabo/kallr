// src: lib/cli/__tests__/run_harness.dart
// @(#) : Runs the CLI against fakes, for the run tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:w1_w7_verify/cli/run.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/environment/permission_probe.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';
import 'package:w1_w7_verify/tag/providers.dart';

import '../../environment/__tests__/fakes.dart';
import '../../environment/__tests__/mock_notification_environment.dart';
import '../../schedule/__tests__/fakes.dart';

/// Runs the CLI with [args] against fakes only: the environment [env] (one that
/// can show notifications when omitted), a `user` permission, a scheduler that
/// holds [toasts] (none when omitted), and a store backed by [table] (an empty
/// table when omitted). Standard output goes to [out] (a discarded buffer when
/// omitted); [withoutOut] passes a null `out` to `run` instead. Standard error
/// goes to [err] (a discarded buffer when omitted); [withoutErr] passes a null
/// `err` to `run` instead. Each path `openStore` receives is appended to
/// [openedPaths], and each AUMID `schedulerFor` receives to
/// [schedulerAumidLog], both in call order. [random] replaces the fixed random
/// source. With [addHresult], the first `add` of each scheduler fails with that
/// HRESULT; [removeHresult] does the same for the first `remove`, and
/// [listHresult] for the first `list`. [openStore] replaces the whole store
/// factory, so that [table] and [openedPaths] are then unused. The calls of the
/// schedulers and of the default table are appended to [log] (a discarded list
/// when omitted). [probe] replaces the fixed permission probe.
///
/// Returns the exit code.
Future<int> runCli(
  List<String> args, {
  NotificationEnvironment? env,
  FakeMappingTable? table,
  List<ScheduledToast> toasts = const [],
  StringSink? out,
  bool withoutOut = false,
  List<String>? openedPaths,
  List<String>? schedulerAumidLog,
  RandomSourceProvider? random,
  int? addHresult,
  int? removeHresult,
  int? listHresult,
  SqliteStoreFactory? openStore,
  StringSink? err,
  bool withoutErr = false,
  List<String>? log,
  PermissionProbe? probe,
}) {
  final callLog = log ?? <String>[];
  final mappingTable = table ?? FakeMappingTable(callLog);
  return run(
    args,
    env: env ?? MockNotificationEnvironment.ok(),
    schedulerFor: (aumid) {
      schedulerAumidLog?.add(aumid);
      final scheduler = MockToastScheduler(callLog);
      toasts.forEach(scheduler.seed);
      if (addHresult != null) scheduler.failNext(ToastOp.add, addHresult);
      if (removeHresult != null) {
        scheduler.failNext(ToastOp.remove, removeHresult);
      }
      if (listHresult != null) scheduler.failNext(ToastOp.list, listHresult);
      return scheduler;
    },
    permissionProbe: probe ?? const FakePermissionProbe('user'),
    clock: FixedClock(DateTime(2026, 11, 30, 12)),
    random: random ?? FixedRandom('0123456789abcdef'),
    openStore:
        openStore ??
        (path) {
          openedPaths?.add(path);
          return (table: mappingTable, machineId: FixedMachineId('0a1b2c3d'));
        },
    out: withoutOut ? null : out ?? StringBuffer(),
    err: withoutErr ? null : err ?? StringBuffer(),
  );
}

/// Runs the CLI with [args] through [runCli]. [env], [table], [toasts] and
/// [addHresult] are passed on to it, with the same defaults.
///
/// Returns everything written to standard output.
Future<String> stdOutput(
  List<String> args, {
  NotificationEnvironment? env,
  FakeMappingTable? table,
  List<ScheduledToast> toasts = const [],
  int? addHresult,
}) async {
  final out = StringBuffer();
  await runCli(
    args,
    env: env,
    table: table,
    toasts: toasts,
    addHresult: addHresult,
    out: out,
  );
  return out.toString();
}

/// Runs the CLI with [args] through [runCli] and returns the paths `openStore`
/// received, in call order. [table] backs the store (an empty table when
/// omitted).
Future<List<String>> openedPathsOf(
  List<String> args, {
  FakeMappingTable? table,
}) async {
  final openedPaths = <String>[];
  await runCli(args, table: table, openedPaths: openedPaths);
  return openedPaths;
}
