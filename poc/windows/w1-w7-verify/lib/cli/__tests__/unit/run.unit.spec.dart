// src: lib/cli/__tests__/unit/run.unit.spec.dart
// @(#) : unit tests for run
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:io';

import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/cli/run.dart';

// helpers
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/parse_at.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';
import 'package:w1_w7_verify/store/default_db_path.dart';
import 'package:w1_w7_verify/tag/providers.dart';

import '../../../environment/__tests__/fakes.dart';
import '../../../environment/__tests__/mock_notification_environment.dart';
import '../../../schedule/__tests__/fakes.dart';

// internal helpers

/// `add` command line with every required option and no `--db`.
const _addWithoutDb = <String>[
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

/// `add` command line with every required option and `--db`.
const _add = <String>[..._addWithoutDb, '--db', 'd1.sqlite3'];

/// `list` command line with every required option and no `--db`.
const _listWithoutDb = <String>['list', '--aumid', 'app.x'];

/// `list` command line with every required option and `--db`.
const _list = <String>[..._listWithoutDb, '--db', 'd3.sqlite3'];

/// [_add] without `--batch` and its value, for the usage error case.
final _addWithoutBatch = <String>['add', ..._add.skip(3)];

/// [_add] with a `--at` value that is not a date, for the usage error cases.
final _addWithUnparsableAt = <String>[
  for (final word in _add) word == '2026-12-01T09:00:00' ? 'not-a-date' : word,
];

/// [ArgumentError] with a message, thrown by [_ThrowingRandom].
final _randomError = ArgumentError('bad tag');

/// [ArgumentError] without a message, thrown by [_ThrowingRandom].
final _bareArgumentError = ArgumentError();

/// Internal fault thrown by [_ThrowingRandom], an [ArgumentError] subclass.
final _rangeError = RangeError('index out of range');

/// Check result that is not ok, with a reason of its own: for the unavailable
/// `add` reason case and the `show` cases.
const _unregisteredAvailability = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID is not registered',
);

/// Failure of `register`, for the registry error case.
const _registryError = RegistryException('write failed', win32Code: 5);

/// Failure of `check`, for the case of a failing `show`: a registry read error.
const _checkError = RegistryException('read failed', win32Code: 5);

/// Failure of `unregister`, for the not found case.
const _notFound = NotFoundException('not registered: app.x');

/// Failure of `openStore`, for the storage error cases.
const _storageError = StorageException('db is corrupted');

/// Failure of `openStore` that has no exit code of its own, an [Error].
final _unexpectedError = StateError('boom');

/// [_add] without `--batch` and its value, for the usage error case.
final _addWithoutBatch = <String>['add', ..._add.skip(3)];

/// [_add] with a `--at` value that is not a date, for the usage error cases.
final _addWithUnparsableAt = <String>[
  for (final word in _add) word == '2026-12-01T09:00:00' ? 'not-a-date' : word,
];

/// [ArgumentError] with a message, thrown by [_ThrowingRandom].
final _randomError = ArgumentError('bad tag');

/// [ArgumentError] without a message, thrown by [_ThrowingRandom].
final _bareArgumentError = ArgumentError();

/// Internal fault thrown by [_ThrowingRandom], an [ArgumentError] subclass.
final _rangeError = RangeError('index out of range');

/// Check result that is not ok, with a reason of its own: for the unavailable
/// `add` reason case and the `show` cases.
const _unregisteredAvailability = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID is not registered',
);

/// Failure of `register`, for the registry error case.
const _registryError = RegistryException('write failed', win32Code: 5);

/// Failure of `check`, for the case of a failing `show`: a registry read error.
const _checkError = RegistryException('read failed', win32Code: 5);

/// Failure of `unregister`, for the not found case.
const _notFound = NotFoundException('not registered: app.x');

/// Failure of `openStore`, for the storage error cases.
const _storageError = StorageException('db is corrupted');

/// Failure of `openStore` that has no exit code of its own, an [Error].
final _unexpectedError = StateError('boom');

/// [_add] without `--batch` and its value, for the usage error case.
final _addWithoutBatch = <String>['add', ..._add.skip(3)];

/// [_add] with a `--at` value that is not a date, for the usage error cases.
final _addWithUnparsableAt = <String>[
  for (final word in _add) word == '2026-12-01T09:00:00' ? 'not-a-date' : word,
];

/// [ArgumentError] with a message, thrown by [_ThrowingRandom].
final _randomError = ArgumentError('bad tag');

/// [ArgumentError] without a message, thrown by [_ThrowingRandom].
final _bareArgumentError = ArgumentError();

/// Internal fault thrown by [_ThrowingRandom], an [ArgumentError] subclass.
final _rangeError = RangeError('index out of range');

/// Check result that is not ok, with a reason of its own: for the unavailable
/// `add` reason case and the `show` cases.
const _unregisteredAvailability = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID is not registered',
);

/// Failure of `register`, for the registry error case.
const _registryError = RegistryException('write failed', win32Code: 5);

/// Failure of `check`, for the case of a failing `show`: a registry read error.
const _checkError = RegistryException('read failed', win32Code: 5);

/// Failure of `unregister`, for the not found case.
const _notFound = NotFoundException('not registered: app.x');

/// Failure of `openStore`, for the storage error cases.
const _storageError = StorageException('db is corrupted');

/// Failure of `openStore` that has no exit code of its own, an [Error].
final _unexpectedError = StateError('boom');

/// Tag built from the clock, machine id and random of [_run]: that of
/// [_storedRecord] and the one `add` is expected to print.
const _tag = '20261130120000-0a1b2c3d-0123456789abcdef';

/// One mapping record, due after the clock of [_run], already stored when
/// `list`, `cancel` or `re-register-all` runs.
final _storedRecord = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _tag,
  at: DateTime.utc(2026, 12, 1, 9),
  title: 't',
  registeredAt: DateTime(2026, 11, 30, 12),
);

/// `cancel` command line for the key of [_storedRecord], without `--db`.
const _cancelWithoutDb = <String>[
  'cancel',
  '--batch',
  'b1',
  '--alarm',
  'a1',
  '--aumid',
  'app.x',
];

/// `cancel` command line for the key of [_storedRecord], with `--db`.
const _cancel = <String>[..._cancelWithoutDb, '--db', 'd2.sqlite3'];

/// `re-register-all` command line with every required option and `--db`.
const _reRegisterAll = <String>[
  're-register-all',
  '--aumid',
  'app.x',
  '--db',
  'd4.sqlite3',
];

/// `show` command line.
const _show = <String>['show', '--aumid', 'app.x'];

/// `show` command line with no option, for the usage error case.
const _showWithoutAumid = <String>['show'];

/// `register-reg` command line.
const _registerReg = <String>[
  'register-reg',
  '--aumid',
  'app.x',
  '--display-name',
  'Kallr',
];

/// [_registerReg] without `--display-name` and its value, for the usage error
/// case.
final _registerRegWithoutDisplayName = _registerReg.sublist(0, 3);

/// [_registerReg] with a `--display-name` of whitespace only, for the usage
/// error case.
final _registerRegWithBlankDisplayName = <String>[
  ..._registerRegWithoutDisplayName,
  '--display-name',
  '   ',
];

/// `unregister-reg` command line.
const _unregisterReg = <String>['unregister-reg', '--aumid', 'app.x'];

/// `w5-check` command line whose recorded values all match the fakes.
const _w5Check = <String>[
  'w5-check',
  '--aumid',
  'app.x',
  '--recorded-aumid',
  'app.x',
  '--recorded-permission',
  'user',
  '--recorded-install-method',
  'unpackaged',
];

/// `w5-check` command line of [_w5Check] without `--recorded-aumid`.
const _w5CheckWithoutRecordedAumid = <String>[
  'w5-check',
  '--aumid',
  'app.x',
  '--recorded-permission',
  'user',
  '--recorded-install-method',
  'unpackaged',
];

/// Returns [_w5Check] with [value] as the value of [option], which must be one
/// of its options. The other recorded values still match the fakes.
///
/// Returns a new list on every call.
List<String> _w5CheckWith(String option, String value) {
  final args = [..._w5Check];
  args[args.indexOf(option) + 1] = value;
  return args;
}

/// Builds a mapping table that holds [records], put in their order.
///
/// Returns a new table on every call.
FakeMappingTable _tableOf(List<MappingRecord> records) {
  final table = FakeMappingTable([]);
  records.forEach(table.put);
  return table;
}

/// Builds a mapping table that holds [_storedRecord] only.
///
/// Returns a new table on every call.
FakeMappingTable _storedTable() => _tableOf([_storedRecord]);

/// Notification time of the `list` cases: 09:00 local time.
final _localNine = DateTime(2026, 12, 1, 9);

/// Mapping record due at [_localNine], stored for the `list` cases.
final _listRecord = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: 'T1',
  at: _localNine.toUtc(),
  title: 't',
  registeredAt: DateTime(2026, 11, 30, 12),
);

/// Scheduled toast of [_listRecord].
final _listToast = ScheduledToast(
  tag: _listRecord.tag,
  group: kGroup,
  at: _listRecord.at,
);

/// [_listRecord] with a table time one hour before that of [_listToast], for
/// the `ok` entry whose two times differ.
final _earlierRecord = MappingRecord(
  batchId: _listRecord.batchId,
  alarmId: _listRecord.alarmId,
  tag: _listRecord.tag,
  at: _listRecord.at.subtract(const Duration(hours: 1)),
  title: _listRecord.title,
  registeredAt: _listRecord.registeredAt,
);

/// [_localNine] as `list` writes it: ISO 8601 followed by the local offset of
/// that time, whatever the time zone of the host is.
String _localNineText() {
  final offset = _localNine.timeZoneOffset;
  final hhmm = offset.abs().toString().padLeft(15, '0').substring(0, 5);
  return '2026-12-01T09:00:00.000${offset.isNegative ? '-' : '+'}$hhmm';
}

/// `add` command line of the stored record cases: every value differs from the
/// others, and `--at` is a local date-time.
const _addDistinct = <String>[
  'add',
  '--batch',
  'batch-7',
  '--alarm',
  'alarm-3',
  '--at',
  '2026-12-02T18:45:00',
  '--title',
  'Wake up',
  '--aumid',
  'app.x',
  '--db',
  'd1.sqlite3',
];

/// Fields of the record `add` stores for [_addDistinct], one row per field that
/// comes from an option: ID branch, field name, how to read it, expected value.
final _storedFields =
    <(String, String, Object Function(MappingRecord), Object)>[
      ('01', 'batchId', (r) => r.batchId, 'batch-7'),
      ('02', 'alarmId', (r) => r.alarmId, 'alarm-3'),
      ('03', 'title', (r) => r.title, 'Wake up'),
      ('04', 'at', (r) => r.at, parseAt('2026-12-02T18:45:00')),
    ];

/// Command lines that write to standard output, one row per command: ID branch,
/// command line, records the table holds before the run. `list` needs a record
/// to have a line to write.
final _writingCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', _add, const []),
  ('02', _list, [_storedRecord]),
  ('03', _show, const []),
  ('04', _w5Check, const []),
];

/// Command lines that must succeed without checking the environment, one row per
/// command: ID branch, command line, records the table holds before the run.
/// Each row is used twice: for the missing `env.check` call and for exit code
/// 0, which shows that the command did not stop before it could check. The
/// record of `cancel` is the one its command line names, for when
/// `SchedulingService.cancel`, an empty stub now, is implemented.
final _nonCheckingCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', _cancelWithoutDb, [_storedRecord]),
  ('02', _listWithoutDb, const []),
  ('03', _registerReg, const []),
  ('04', _unregisterReg, const []),
];

/// Random source whose [randomHex64] always throws, for the cases of an error
/// raised while `add` runs.
class _ThrowingRandom implements RandomSourceProvider {
  /// Creates the source throwing [error].
  const _ThrowingRandom(this.error);

  /// Failure thrown by [randomHex64].
  final Object error;

  /// Throws [error].
  @override
  String randomHex64() => throw error;
}

/// Environment whose [check], [register] and [unregister] always throw, for the
/// cases of a failing environment command.
class _ThrowingEnvironment extends MockNotificationEnvironment {
  /// Creates the environment throwing [error].
  _ThrowingEnvironment(this.error) : super(const Availability.ok());

  /// Failure thrown by [check], [register] and [unregister].
  final Object error;

  /// Throws [error].
  @override
  Availability check(String aumid) => throw error;

  /// Throws [error].
  @override
  void register(String aumid, String displayName) => throw error;

  /// Throws [error].
  @override
  void unregister(String aumid) => throw error;
}

/// Environment that has registered the AUMID `app.x` only, for the case of a
/// recorded AUMID that is not registered.
class _SingleAumidEnvironment extends MockNotificationEnvironment {
  /// Creates the environment; [check] reports ok.
  _SingleAumidEnvironment() : super(const Availability.ok());

  /// Records the call and returns true for `app.x` only.
  @override
  bool isRegistered(String aumid) {
    super.isRegistered(aumid);
    return aumid == 'app.x';
  }
}

/// Runs the CLI with [args] against fakes only: the environment [env] (one that
/// can show notifications when omitted), a `user` permission, a scheduler that
/// holds [toasts] (none when omitted), and a store backed by [table] (an empty
/// table when omitted). Standard output goes to [out] (a discarded buffer when
/// omitted); [withoutOut] passes a null `out` to `run` instead. Standard error
/// goes to [err] (a discarded buffer when omitted); [withoutErr] passes a null
/// `err` to `run` instead. Each path
/// `openStore` receives is appended to [openedPaths], and each AUMID
/// `schedulerFor` receives to [schedulerAumids], both in call order. [random]
/// replaces the fixed random source. With [addHresult], the first `add` of each
/// scheduler fails with that HRESULT. [openStore] replaces the whole store
/// factory, so that [table] and [openedPaths] are then unused. The calls of the
/// schedulers and of the default table are appended to [log] (a discarded list
/// when omitted).
///
/// Returns the exit code.
Future<int> _run(
  List<String> args, {
  NotificationEnvironment? env,
  FakeMappingTable? table,
  List<ScheduledToast> toasts = const [],
  StringBuffer? out,
  bool withoutOut = false,
  List<String>? openedPaths,
  List<String>? schedulerAumids,
  RandomSourceProvider? random,
  int? addHresult,
  SqliteStoreFactory? openStore,
  StringBuffer? err,
  bool withoutErr = false,
  List<String>? log,
}) {
  final callLog = log ?? <String>[];
  final mappingTable = table ?? FakeMappingTable(callLog);
  return run(
    args,
    env: env ?? MockNotificationEnvironment.ok(),
    schedulerFor: (aumid) {
      schedulerAumids?.add(aumid);
      final scheduler = MockToastScheduler(callLog);
      toasts.forEach(scheduler.seed);
      if (addHresult != null) scheduler.failNext(ToastOp.add, addHresult);
      return scheduler;
    },
    permissionProbe: const FakePermissionProbe('user'),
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

/// Runs the CLI with [args] through [_run]. [env], [table], [random],
/// [addHresult] and [openStore] are passed on to it, with the same defaults.
///
/// Returns everything written to standard error.
Future<String> _errorOutput(
  List<String> args, {
  NotificationEnvironment? env,
  FakeMappingTable? table,
  RandomSourceProvider? random,
  int? addHresult,
  SqliteStoreFactory? openStore,
}) async {
  final err = StringBuffer();
  await _run(
    args,
    env: env,
    table: table,
    random: random,
    addHresult: addHresult,
    openStore: openStore,
    err: err,
  );
  return err.toString();
}

/// Runs the CLI with [args] through [_run] and returns the paths `openStore`
/// received, in call order. [table] backs the store (an empty table when
/// omitted).
Future<List<String>> _openedPaths(
  List<String> args, {
  FakeMappingTable? table,
}) async {
  final openedPaths = <String>[];
  await _run(args, table: table, openedPaths: openedPaths);
  return openedPaths;
}

/// Runs the CLI with [args] through [_run]. [env], [table] and [toasts] are
/// passed on to it, with the same defaults.
///
/// Returns everything written to standard output.
Future<String> _output(
  List<String> args, {
  NotificationEnvironment? env,
  FakeMappingTable? table,
  List<ScheduledToast> toasts = const [],
}) async {
  final out = StringBuffer();
  await _run(args, env: env, table: table, toasts: toasts, out: out);
  return out.toString();
}

/// Runs the CLI with [args] and the environment [env] through [_output].
///
/// Returns standard output split at newlines.
Future<List<String>> _outputLines(
  List<String> args, {
  NotificationEnvironment? env,
}) async => (await _output(args, env: env)).split('\n');

/// Runs `list` through [_output] with a table that holds [records] and a
/// scheduler that holds [toasts] (both empty when omitted).
///
/// Returns everything written to standard output.
Future<String> _listOutput({
  List<MappingRecord> records = const [],
  List<ScheduledToast> toasts = const [],
}) => _output(_list, table: _tableOf(records), toasts: toasts);

/// Splits the first line of [output] into its tab separated fields.
List<String> _fields(String output) => output.split('\n').first.split('\t');

// test body

/// `run` executes one CLI command line and returns its exit code.
void main() {
  /// Each command that succeeds returns exit code 0, and each failure is turned
  /// into its exit code and written to standard error.
  group('T-WDV-CLI: run', () {
    test('[Normal] T-WDV-CLI-01: add -> exit code 0', () async {
      expect(await _run(_add), 0);
    });

    test('[Normal] T-WDV-CLI-02: list -> exit code 0', () async {
      expect(await _run(_list, table: _storedTable()), 0);
    });

    test('[Normal] T-WDV-CLI-03: show with ok true -> exit code 0', () async {
      expect(await _run(_show), 0);
    });

    test('[Normal] T-WDV-CLI-04: register-reg -> exit code 0', () async {
      expect(await _run(_registerReg), 0);
    });

    test('[Normal] T-WDV-CLI-05: unregister-reg -> exit code 0', () async {
      expect(await _run(_unregisterReg), 0);
    });

    test('[Normal] T-WDV-CLI-06: w5-check with every field matching -> exit code 0', () async {
      expect(await _run(_w5Check), 0);
    });

    test(
      '[Normal] T-WDV-CLI-07: add -> out has only the new Tag line',
      () async {
        expect(await _output(_add), '$_tag\n');
      },
    );

    test('[Normal] T-WDV-CLI-08: cancel -> exit code 0', () async {
      expect(await _run(_cancel, table: _storedTable()), 0);
    });

    test(
      '[Normal] T-WDV-CLI-09: re-register-all with no failure -> exit code 0',
      () async {
        expect(await _run(_reRegisterAll, table: _storedTable()), 0);
      },
    );

    test(
      '[Normal] T-WDV-CLI-10: add with --db -> opens the store at it',
      () async {
        expect(await _openedPaths(_add), ['d1.sqlite3']);
      },
    );

    test(
      '[Normal] T-WDV-CLI-11: add without --db -> opens the default path',
      () async {
        expect(await _openedPaths(_addWithoutDb), [
          defaultDbPath(Platform.environment),
        ]);
      },
    );

    test(
      '[Normal] T-WDV-CLI-12: cancel with --db -> opens the store at it',
      () async {
        expect(await _openedPaths(_cancel, table: _storedTable()), [
          'd2.sqlite3',
        ]);
      },
    );

    test(
      '[Normal] T-WDV-CLI-13: list with --db -> opens the store at it',
      () async {
        expect(await _openedPaths(_list, table: _storedTable()), [
          'd3.sqlite3',
        ]);
      },
    );

    test(
      '[Normal] T-WDV-CLI-14: re-register-all with --db -> opens it',
      () async {
        expect(await _openedPaths(_reRegisterAll, table: _storedTable()), [
          'd4.sqlite3',
        ]);
      },
    );

    test('[Normal] T-WDV-CLI-15: show -> only checks --aumid, once', () async {
      // FakeEnvironment throws UnimplementedError on register / unregister.
      final env = FakeEnvironment(<String>[]);
      await _run(_show, env: env);
      expect(env.checked, ['app.x']);
    });

    test(
      '[Normal] T-WDV-CLI-16: register-reg -> only registers the arguments',
      () async {
        final env = MockNotificationEnvironment.ok();
        await _run(_registerReg, env: env);
        expect(env.registerCalls, [(aumid: 'app.x', displayName: 'Kallr')]);
        expect(env.unregisterCalls, isEmpty);
      },
    );

    test(
      '[Normal] T-WDV-CLI-17: unregister-reg -> only unregisters --aumid',
      () async {
        final env = MockNotificationEnvironment.ok();
        await _run(_unregisterReg, env: env);
        expect(env.unregisterCalls, ['app.x']);
        expect(env.registerCalls, isEmpty);
      },
    );

    test('[Normal] T-WDV-CLI-18: add -> calls env.check once', () async {
      // check reports ok by default, so add runs to completion (IDX-R-001).
      final env = FakeEnvironment(<String>[]);
      await _run(_add, env: env);
      expect(env.checked, hasLength(1));
    });

    test(
      '[Normal] T-WDV-CLI-19: add -> calls schedulerFor with --aumid',
      () async {
        final schedulerAumids = <String>[];
        await _run(_add, schedulerAumids: schedulerAumids);
        expect(schedulerAumids, ['app.x']);
      },
    );

    test(
      '[Normal] T-WDV-CLI-20: list with an ok entry -> one line of 6 fields',
      () async {
        final output = await _listOutput(
          records: [_listRecord],
          toasts: [_listToast],
        );
        expect(output.split('\n'), [isNotEmpty, isEmpty]);
        // The 4th field, the notification time, is that of T-WDV-CLI-21.
        expect(_fields(output), ['b1', 'a1', 'T1', anything, 't', 'ok']);
      },
    );

    test(
      '[Normal] T-WDV-CLI-21: list -> time is local ISO 8601 with offset',
      () async {
        final output = await _listOutput(
          records: [_listRecord],
          toasts: [_listToast],
        );
        expect(_fields(output)[3], _localNineText());
      },
    );

    test(
      '[Error] T-WDV-CLI-22: list with an orphan -> no table values, orphan',
      () async {
        final output = await _listOutput(toasts: [_listToast]);
        expect(output.split('\n'), [isNotEmpty, isEmpty]);
        expect(_fields(output), [
          '-',
          '-',
          'T1',
          _localNineText(),
          '-',
          'orphan',
        ]);
      },
    );

    test(
      '[Edge] T-WDV-CLI-23: list with a stale entry -> time of the table',
      () async {
        final output = await _listOutput(records: [_listRecord]);
        expect(output.split('\n'), [isNotEmpty, isEmpty]);
        expect(_fields(output), [
          'b1',
          'a1',
          'T1',
          _localNineText(),
          't',
          'stale',
        ]);
      },
    );

    test('[Normal] T-WDV-CLI-24: show -> writes 5 lines in order', () async {
      expect(
        await _output(_show),
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: enabled\n'
        'ok: true\n'
        'reason: -\n',
      );
    });

    test(
      '[Normal] T-WDV-CLI-25: show with disabledForUser -> 5 lines, ok false',
      () async {
        expect(
          await _output(
            _show,
            env: MockNotificationEnvironment.disabledForUser(),
          ),
          'registered: true\n'
          'displayNameSet: true\n'
          'setting: disabledForUser\n'
          'ok: false\n'
          'reason: disabledForUser\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-28: w5-check unregistered -> mismatch with values',
      () async {
        final lines = await _outputLines(
          _w5Check,
          env: MockNotificationEnvironment.unregistered(),
        );
        expect(
          lines,
          contains('aumid: mismatch (recorded=app.x, observed=登録なし)'),
        );
      },
    );

    test(
      '[Edge] T-WDV-CLI-29: w5-check without a record -> unclear, - values',
      () async {
        expect(
          await _outputLines(_w5CheckWithoutRecordedAumid),
          contains('aumid: unclear (recorded=-, observed=-)'),
        );
      },
    );

    test(
      '[Edge] T-WDV-CLI-30: show with empty DisplayName -> not evaluated',
      () async {
        expect(
          await _output(
            _show,
            env: MockNotificationEnvironment.displayNameEmpty(),
          ),
          'registered: true\n'
          'displayNameSet: false\n'
          'setting: (not evaluated)\n'
          'ok: false\n'
          'reason: DisplayName が空\n',
        );
      },
    );

    test(
      '[Normal] T-WDV-CLI-31: w5-check -> writes 3 lines in order',
      () async {
        expect(
          await _output(_w5Check),
          'aumid: match (recorded=app.x, observed=-)\n'
          'permission: match (recorded=user, observed=-)\n'
          'install-method: not checked (recorded=unpackaged, observed=-)\n',
        );
      },
    );

    for (final (branch, field, read, expected) in _storedFields) {
      test(
        '[Normal] T-WDV-CLI-32-$branch: add -> stored $field is that of the option',
        () async {
          final table = FakeMappingTable([]);
          await _run(_addDistinct, table: table);
          expect(read(table.all().single), expected);
        },
      );
    }

    for (final (branch, args, records) in _writingCommands) {
      test(
        '[Edge] T-WDV-CLI-33-$branch: ${args.first} with out null -> exit code 0',
        () async {
          final table = _tableOf(records);
          expect(await _run(args, table: table, withoutOut: true), 0);
        },
      );
    }

    test(
      '[Edge] T-WDV-CLI-34: list with an ok entry of two times -> toast time',
      () async {
        final output = await _listOutput(
          records: [_earlierRecord],
          toasts: [_listToast],
        );
        expect(_fields(output)[3], _localNineText());
      },
    );

    test(
      '[Normal] T-WDV-CLI-35: show with spaced --aumid -> checks it trimmed',
      () async {
        final env = FakeEnvironment(<String>[]);
        await _run(const ['show', '--aumid', ' app.x '], env: env);
        expect(env.checked, ['app.x']);
      },
    );

    test('[Error] T-WDV-CLI-36: add without --batch -> exit code 1', () async {
      expect(await _run(_addWithoutBatch), 1);
    });

    test(
      '[Error] T-WDV-CLI-37: add with ArgumentError -> exit code 1',
      () async {
        expect(await _run(_add, random: _ThrowingRandom(_randomError)), 1);
      },
    );

    test('[Error] T-WDV-CLI-38: add when unavailable -> exit code 3', () async {
      final env = MockNotificationEnvironment.disabledForUser();
      expect(await _run(_add, env: env), 3);
    });

    test(
      '[Error] T-WDV-CLI-39: unregister-reg not found -> exit code 2',
      () async {
        final env = _ThrowingEnvironment(_notFound);
        expect(await _run(_unregisterReg, env: env), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-40: add with only duplicate Tags -> exit code 2',
      () async {
        // The stored record already holds the one Tag the fakes can build.
        expect(await _run(_add, table: _storedTable()), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-41: add rejected by the OS -> exit code 2',
      () async {
        expect(await _run(_add, addHresult: Hresult.invalidArgument), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-42: register-reg registry error -> exit code 2',
      () async {
        final env = _ThrowingEnvironment(_registryError);
        expect(await _run(_registerReg, env: env), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-43: list with a storage error -> exit code 2',
      () async {
        expect(await _run(_list, openStore: (_) => throw _storageError), 2);
      },
    );

    test(
      '[Edge] T-WDV-CLI-44: list with a StateError -> exit code 2',
      () async {
        expect(await _run(_list, openStore: (_) => throw _unexpectedError), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-45: add without --batch -> err has the message',
      () async {
        expect(
          await _errorOutput(_addWithoutBatch),
          'missing required option: --batch\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-46: add with ArgumentError -> err has the message',
      () async {
        final random = _ThrowingRandom(_randomError);
        expect(await _errorOutput(_add, random: random), 'bad tag\n');
      },
    );

    test(
      '[Error] T-WDV-CLI-47: add when unavailable -> err has the reason',
      () async {
        final env = MockNotificationEnvironment(_unregisteredAvailability);
        expect(await _errorOutput(_add, env: env), 'AUMID is not registered\n');
      },
    );

    test(
      '[Error] T-WDV-CLI-48: unregister-reg not found -> err has the message',
      () async {
        final env = _ThrowingEnvironment(_notFound);
        expect(
          await _errorOutput(_unregisterReg, env: env),
          'not registered: app.x\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-49: add with only duplicate Tags -> err has toString',
      () async {
        expect(
          await _errorOutput(_add, table: _storedTable()),
          'DuplicateTagException: Tag was duplicated in all 4 attempts\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-50: add rejected by the OS -> err has the HRESULT',
      () async {
        expect(
          await _errorOutput(_add, addHresult: Hresult.invalidArgument),
          'ScheduleException: 0x80070057\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-51: register-reg registry error -> err has the code',
      () async {
        final env = _ThrowingEnvironment(_registryError);
        expect(
          await _errorOutput(_registerReg, env: env),
          'RegistryException: write failed (Win32 code 5)\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-52: list with a storage error -> err has the message',
      () async {
        expect(
          await _errorOutput(_list, openStore: (_) => throw _storageError),
          'db is corrupted\n',
        );
      },
    );

    test(
      '[Edge] T-WDV-CLI-53: list with a StateError -> err has toString',
      () async {
        expect(
          await _errorOutput(_list, openStore: (_) => throw _unexpectedError),
          '$_unexpectedError\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-54: add when unavailable -> adds no toast',
      () async {
        final env = MockNotificationEnvironment.disabledForUser();
        final log = <String>[];
        await _run(_add, env: env, log: log);
        expect(log, isNot(contains('scheduler.add')));
      },
    );

    test(
      '[Error] T-WDV-CLI-55: add when unavailable -> registers nothing',
      () async {
        final env = MockNotificationEnvironment.disabledForUser();
        await _run(_add, env: env);
        expect(env.registerCalls, isEmpty);
      },
    );

    test(
      '[Error] T-WDV-CLI-56: add when unavailable -> writes nothing to out',
      () async {
        final env = MockNotificationEnvironment.disabledForUser();
        expect(await _output(_add, env: env), '');
      },
    );

    test(
      '[Error] T-WDV-CLI-57: add when unavailable -> opens no store',
      () async {
        final env = MockNotificationEnvironment.disabledForUser();
        final openedPaths = <String>[];
        await _run(_add, env: env, openedPaths: openedPaths);
        expect(openedPaths, isEmpty);
      },
    );

    test('[Error] T-WDV-CLI-58: add with RangeError -> exit code 2', () async {
      expect(await _run(_add, random: _ThrowingRandom(_rangeError)), 2);
    });

    test(
      '[Error] T-WDV-CLI-59: add with RangeError -> err has toString',
      () async {
        final random = _ThrowingRandom(_rangeError);
        expect(await _errorOutput(_add, random: random), '$_rangeError\n');
      },
    );

    test('[Error] T-WDV-CLI-60: show with ok false -> exit code 3', () async {
      final env = MockNotificationEnvironment(_unregisteredAvailability);
      expect(await _run(_show, env: env), 3);
    });

    test(
      '[Error] T-WDV-CLI-61: show with ok false -> writes the 5 lines',
      () async {
        final env = MockNotificationEnvironment(_unregisteredAvailability);
        expect(
          await _output(_show, env: env),
          'registered: false\n'
          'displayNameSet: false\n'
          'setting: (not evaluated)\n'
          'ok: false\n'
          'reason: AUMID is not registered\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-62: show with ok false -> writes nothing to err',
      () async {
        final env = MockNotificationEnvironment(_unregisteredAvailability);
        expect(await _errorOutput(_show, env: env), '');
      },
    );

    test(
      '[Error] T-WDV-CLI-63: show with a check failure -> exit code 2',
      () async {
        final env = _ThrowingEnvironment(_checkError);
        expect(await _run(_show, env: env), 2);
      },
    );

    test('[Edge] T-WDV-CLI-64: add -> writes nothing to err', () async {
      expect(await _errorOutput(_add), '');
    });

    test(
      '[Edge] T-WDV-CLI-65: add without --batch, err null -> exit code 1',
      () async {
        expect(await _run(_addWithoutBatch, withoutErr: true), 1);
      },
    );

    test(
      '[Edge] T-WDV-CLI-66: add with a bare ArgumentError -> err has toString',
      () async {
        final random = _ThrowingRandom(_bareArgumentError);
        expect(
          await _errorOutput(_add, random: random),
          '$_bareArgumentError\n',
        );
      },
    );

    for (final (branch, args, records) in _nonCheckingCommands) {
      test(
        '[Edge] T-WDV-CLI-67-$branch: ${args.first} -> env.check is never called',
        () async {
          final env = MockNotificationEnvironment.ok();
          await _run(args, env: env, table: _tableOf(records));
          expect(env.checkCalls, isEmpty);
        },
      );
    }

    for (final (branch, args, records) in _nonCheckingCommands) {
      test(
        '[Edge] T-WDV-CLI-68-$branch: ${args.first} -> exit code 0',
        () async {
          expect(await _run(args, table: _tableOf(records)), 0);
        },
      );
    }

    test(
      '[Error] T-WDV-CLI-69: re-register-all when unavailable -> adds no toast',
      () async {
        final env = MockNotificationEnvironment.disabledForUser();
        final log = <String>[];
        await _run(_reRegisterAll, env: env, table: _storedTable(), log: log);
        expect(log, isNot(contains('scheduler.add')));
      },
    );

    test(
      '[Error] T-WDV-CLI-70: add without --batch -> opens no store',
      () async {
        expect(await _openedPaths(_addWithoutBatch), isEmpty);
      },
    );

    test(
      '[Error] T-WDV-CLI-71: add without --batch -> adds no toast',
      () async {
        final log = <String>[];
        await _run(_addWithoutBatch, log: log);
        expect(log, isNot(contains('scheduler.add')));
      },
    );

    test(
      '[Error] T-WDV-CLI-72: add with an unparsable --at -> exit code 1',
      () async {
        expect(await _run(_addWithUnparsableAt), 1);
      },
    );

    test(
      '[Error] T-WDV-CLI-73: add with an unparsable --at -> adds no toast',
      () async {
        final log = <String>[];
        await _run(_addWithUnparsableAt, log: log);
        expect(log, isNot(contains('scheduler.add')));
      },
    );

    test(
      '[Error] T-WDV-CLI-74: show without --aumid -> exit code 1, no check',
      () async {
        final env = MockNotificationEnvironment.ok();
        expect(await _run(_showWithoutAumid, env: env), 1);
        expect(env.checkCalls, isEmpty);
      },
    );

    test('[Error] T-WDV-CLI-75: register-reg without --display-name -> 1, no write', () async {
      final env = MockNotificationEnvironment.ok();
      expect(await _run(_registerRegWithoutDisplayName, env: env), 1);
      expect(env.registerCalls, isEmpty);
    });

    test('[Error] T-WDV-CLI-76: register-reg with blank --display-name -> 1, no write', () async {
      final env = MockNotificationEnvironment.ok();
      expect(await _run(_registerRegWithBlankDisplayName, env: env), 1);
      expect(env.registerCalls, isEmpty);
    });

    test(
      '[Error] T-WDV-CLI-77: w5-check without --recorded-aumid -> exit code 2',
      () async {
        expect(await _run(_w5CheckWithoutRecordedAumid), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-78: w5-check without --recorded-aumid -> report and 2',
      () async {
        final out = StringBuffer();
        expect(await _run(_w5CheckWithoutRecordedAumid, out: out), 2);
        expect(
          out.toString(),
          'aumid: unclear (recorded=-, observed=-)\n'
          'permission: match (recorded=user, observed=-)\n'
          'install-method: not checked (recorded=unpackaged, observed=-)\n',
        );
      },
    );

    test(
      '[Error] T-WDV-CLI-79: w5-check with unregistered record -> exit code 2',
      () async {
        final args = _w5CheckWith('--recorded-aumid', 'app.y');
        expect(await _run(args, env: _SingleAumidEnvironment()), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-80: w5-check with other permission -> exit code 2',
      () async {
        final args = _w5CheckWith('--recorded-permission', 'administrator');
        expect(await _run(args), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-81: w5-check with install method 記載なし -> exit code 2',
      () async {
        final args = _w5CheckWith('--recorded-install-method', '記載なし');
        expect(await _run(args), 2);
      },
    );

    test(
      '[Error] T-WDV-CLI-82: w5-check with invalid permission -> exit code 1',
      () async {
        final args = _w5CheckWith('--recorded-permission', 'root');
        expect(await _run(args), 1);
      },
    );
  });
}
