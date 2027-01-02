// src: lib/cli/__tests__/unit/run_errors.unit.spec.dart
// @(#) : unit tests for run: failures and non-zero exit codes
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// helpers
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/tag/providers.dart';

import '../../../environment/__tests__/mock_notification_environment.dart';
import '../../../schedule/__tests__/fakes.dart';
import '../command_lines.dart';
import '../run_fixtures.dart';
import '../run_harness.dart';

// internal helpers

// types

/// One failure of `run`: the command line, what is made to fail, and the exit
/// code and `err` line expected. The environment and table are built anew on
/// every run.
final class _Failure {
  /// Creates the row; every dependency left null is the default of `runCli`.
  const _Failure(
    this.branch,
    this.name,
    this.args, {
    required this.code,
    required this.message,
    this.category = 'Error',
    this.env,
    this.table,
    this.random,
    this.addHresult,
    this.removeHresult,
    this.listHresult,
    this.openStore,
  });

  /// Test ID branch.
  final String branch;

  /// What fails, for the case name.
  final String name;

  /// Command line.
  final List<String> args;

  /// Expected exit code.
  final int code;

  /// Expected `err` line, without the newline.
  final String message;

  /// Case name prefix.
  final String category;

  /// Builds the environment.
  final NotificationEnvironment Function()? env;

  /// Builds the mapping table.
  final FakeMappingTable Function()? table;

  /// Random source.
  final RandomSourceProvider? random;

  /// HRESULT of the first `add`.
  final int? addHresult;

  /// HRESULT of the first `remove`.
  final int? removeHresult;

  /// HRESULT of the first `list`.
  final int? listHresult;

  /// Store factory.
  final Never Function(String path)? openStore;

  /// Runs the command line with the failing dependencies, writing standard
  /// error to [err]. Returns the exit code.
  Future<int> run({StringSink? err}) => runCli(
    args,
    env: env?.call(),
    table: table?.call(),
    random: random,
    addHresult: addHresult,
    removeHresult: removeHresult,
    listHresult: listHresult,
    openStore: openStore,
    err: err,
  );
}

/// One non-zero exit code returned without anything being thrown.
typedef _Verdict = ({
  String branch,
  String name,
  List<String> args,
  NotificationEnvironment Function() env,
  List<MappingRecord> records,
  int? addHresult,
  int code,
});

// constants

/// `add` command line with every required option and `--db`.
final _add = withDb(addLine, 'd1.sqlite3');

/// `cancel` command line with every required option and `--db`.
final _cancel = withDb(cancelLine, 'd2.sqlite3');

/// `list` command line with every required option and `--db`.
final _list = withDb(listLine, 'd3.sqlite3');

/// `re-register-all` command line with every required option and `--db`.
final _reRegisterAll = withDb(reRegisterAllLine, 'd4.sqlite3');

/// [_add] without `--batch` and its value.
final _addWithoutBatch = withoutOption(_add, '--batch');

/// [ArgumentError] with a message, thrown while `add` runs.
final _randomError = ArgumentError('bad tag');

/// [ArgumentError] without a message.
final _bareArgumentError = ArgumentError();

/// Internal fault, an [ArgumentError] subclass.
final _rangeError = RangeError('index out of range');

/// Failure of `openStore` that has no exit code of its own, an [Error].
final _unexpectedError = StateError('boom');

/// Returns an environment whose methods throw [error].
NotificationEnvironment Function() _throwing(Object error) =>
    () => ThrowingEnvironment(error);

/// Environment with the unregistered check result.
MockNotificationEnvironment _unregistered() =>
    MockNotificationEnvironment(unregisteredAvailability);

/// Every failure of `run`.
final _failures = <_Failure>[
  _Failure(
    '01',
    'no argument',
    const [],
    code: 1,
    message: 'missing command name',
  ),
  _Failure(
    '02',
    'an unknown command',
    const ['bogus'],
    code: 1,
    message: 'unknown command: bogus',
  ),
  _Failure(
    '03',
    'add without --batch',
    _addWithoutBatch,
    code: 1,
    message: 'missing required option: --batch',
  ),
  _Failure(
    '04',
    'list with an empty --db',
    [...listLine, '--db', ''],
    code: 1,
    message: 'empty value: --db',
  ),
  _Failure(
    '05',
    'add with an empty --at',
    withValue(_add, '--at', ''),
    code: 1,
    message: 'cannot interpret --at value: ""',
  ),
  _Failure(
    '06',
    'add with an unparsable --at',
    withValue(_add, '--at', 'not-a-date'),
    code: 1,
    message: 'cannot interpret --at value: "not-a-date"',
  ),
  _Failure(
    '07',
    'add with an ArgumentError',
    _add,
    random: ThrowingRandom(_randomError),
    code: 1,
    message: 'bad tag',
  ),
  _Failure(
    '08',
    'add with a bare ArgumentError',
    _add,
    category: 'Edge',
    random: ThrowingRandom(_bareArgumentError),
    code: 1,
    message: '$_bareArgumentError',
  ),
  _Failure(
    '09',
    'w5-check with an invalid permission',
    withValue(w5CheckRecordedLine, '--recorded-permission', 'root'),
    code: 1,
    message: 'permission must be "user" or "administrator": "root"',
  ),
  _Failure(
    '10',
    'add when disabled for the user',
    _add,
    env: MockNotificationEnvironment.disabledForUser,
    code: 3,
    message: 'disabledForUser',
  ),
  _Failure(
    '11',
    'add when unregistered',
    _add,
    env: _unregistered,
    code: 3,
    message: 'AUMID is not registered',
  ),
  _Failure(
    '12',
    're-register-all when unavailable',
    _reRegisterAll,
    env: _unregistered,
    table: storedTable,
    code: 3,
    message: 'AUMID is not registered',
  ),
  _Failure(
    '13',
    'add when unavailable, before a failing store',
    _add,
    category: 'Edge',
    env: _unregistered,
    openStore: (_) => throw storageError,
    code: 3,
    message: 'AUMID is not registered',
  ),
  _Failure(
    '14',
    'unregister-reg of an AUMID not found',
    unregisterRegLine,
    env: _throwing(notFound),
    code: 2,
    message: 'not registered: app.x',
  ),
  _Failure(
    '15',
    'add with only duplicate Tags',
    // The stored record already holds the one Tag the fakes can build.
    _add,
    table: storedTable,
    code: 2,
    message: 'DuplicateTagException: Tag was duplicated in all 4 attempts',
  ),
  _Failure(
    '16',
    'add rejected by the OS',
    _add,
    addHresult: Hresult.invalidArgument,
    code: 2,
    message: 'ScheduleException: 0x80070057',
  ),
  _Failure(
    '17',
    'add with a storage error',
    _add,
    openStore: (_) => throw storageError,
    code: 2,
    message: 'db is corrupted',
  ),
  _Failure(
    '18',
    'add with a check failure',
    _add,
    env: _throwing(checkError),
    code: 2,
    message: 'RegistryException: read failed (Win32 code 5)',
  ),
  _Failure(
    '19',
    'add with a RangeError',
    _add,
    random: ThrowingRandom(_rangeError),
    code: 2,
    message: '$_rangeError',
  ),
  _Failure(
    '20',
    'cancel of an unknown key',
    _cancel,
    code: 2,
    message: 'no notification for b1/a1',
  ),
  _Failure(
    '21',
    'cancel rejected by the OS',
    _cancel,
    table: storedTable,
    removeHresult: Hresult.invalidArgument,
    code: 2,
    message: 'ScheduleException: 0x80070057',
  ),
  _Failure(
    '22',
    'cancel with a table removal error',
    // The toast removal succeeds; only the table removal after it fails.
    _cancel,
    table: () => storedTable()..failNextRemove(storageError),
    code: 2,
    message: 'db is corrupted',
  ),
  _Failure(
    '23',
    'list with a storage error',
    _list,
    openStore: (_) => throw storageError,
    code: 2,
    message: 'db is corrupted',
  ),
  _Failure(
    '24',
    'list with a StateError',
    _list,
    category: 'Edge',
    openStore: (_) => throw _unexpectedError,
    code: 2,
    message: '$_unexpectedError',
  ),
  _Failure(
    '25',
    'list rejected by the OS',
    _list,
    listHresult: Hresult.invalidArgument,
    code: 2,
    message: 'ScheduleException: 0x80070057',
  ),
  _Failure(
    '26',
    'list with a table read error',
    _list,
    table: () => storedTable()..failNextAll(storageError),
    code: 2,
    message: 'db is corrupted',
  ),
  _Failure(
    '27',
    'show with a check failure',
    showLine,
    env: _throwing(checkError),
    code: 2,
    message: 'RegistryException: read failed (Win32 code 5)',
  ),
  _Failure(
    '28',
    'register-reg with a registry error',
    registerRegLine,
    env: _throwing(registryError),
    code: 2,
    message: 'RegistryException: write failed (Win32 code 5)',
  ),
  _Failure(
    '29',
    'unregister-reg with a registry error',
    unregisterRegLine,
    env: _throwing(registryError),
    code: 2,
    message: 'RegistryException: write failed (Win32 code 5)',
  ),
  _Failure(
    '30',
    'w5-check with a registry error',
    w5CheckRecordedLine,
    env: _throwing(checkError),
    code: 2,
    message: 'RegistryException: read failed (Win32 code 5)',
  ),
  _Failure(
    '31',
    're-register-all when disabled for the user',
    _reRegisterAll,
    env: MockNotificationEnvironment.disabledForUser,
    table: storedTable,
    code: 3,
    message: 'disabledForUser',
  ),
];

/// Returns a `show` row for the environment [env], exit code 3.
_Verdict _show(
  String branch,
  String name,
  NotificationEnvironment Function() env,
) => (
  branch: branch,
  name: 'show $name',
  args: showLine,
  env: env,
  records: const [],
  addHresult: null,
  code: 3,
);

/// Returns a `w5-check` row of the command line [args], exit code 2.
_Verdict _w5(
  String branch,
  String name,
  List<String> args, [
  NotificationEnvironment Function() env = MockNotificationEnvironment.ok,
]) => (
  branch: branch,
  name: 'w5-check $name',
  args: args,
  env: env,
  records: const [],
  addHresult: null,
  code: 2,
);

/// Results that are reported with a non-zero exit code without a failure.
final _verdicts = <_Verdict>[
  _show('01', 'unregistered', _unregistered),
  _show(
    '02',
    'with an empty DisplayName',
    MockNotificationEnvironment.displayNameEmpty,
  ),
  _show(
    '03',
    'disabled for the user',
    MockNotificationEnvironment.disabledForUser,
  ),
  _w5(
    '04',
    'without --recorded-aumid',
    withoutOption(w5CheckRecordedLine, '--recorded-aumid'),
  ),
  _w5(
    '05',
    'with an unregistered recorded AUMID',
    withValue(w5CheckRecordedLine, '--recorded-aumid', 'app.y'),
    SingleAumidEnvironment.new,
  ),
  _w5(
    '06',
    'with another permission',
    withValue(w5CheckRecordedLine, '--recorded-permission', 'administrator'),
  ),
  _w5(
    '07',
    'with the install method 記載なし',
    withValue(w5CheckRecordedLine, '--recorded-install-method', '記載なし'),
  ),
  _w5('08', 'with --aumid only', w5CheckLine),
  (
    branch: '09',
    name: 're-register-all with a failed add',
    args: _reRegisterAll,
    env: MockNotificationEnvironment.ok,
    records: [storedRecord],
    addHresult: Hresult.invalidArgument,
    code: 2,
  ),
];

// test body

/// `run` turns each failure into its exit code and one `err` line.
void main() {
  /// Nothing thrown by a command leaves `run`.
  group('T-WDV-CLE: run', () {
    group('Given: a command that fails', () {
      group('When: run is called', () {
        group('Then: the failure becomes its exit code', () {
          for (final f in _failures) {
            test(
              '[${f.category}] T-WDV-CLE-01-${f.branch}: ${f.name} -> ${f.code}',
              () async {
                expect(await f.run(), f.code);
              },
            );
          }
        });

        group('Then: err has one line for the failure', () {
          for (final f in _failures) {
            test(
              '[${f.category}] T-WDV-CLE-02-${f.branch}: ${f.name} -> ${f.message}',
              () async {
                final err = StringBuffer();
                await f.run(err: err);
                expect(err.toString(), '${f.message}\n');
              },
            );
          }
        });
      });
    });

    group('Given: a result that is not ok', () {
      group('When: run is called', () {
        group('Then: the exit code is non-zero', () {
          for (final v in _verdicts) {
            test(
              '[Error] T-WDV-CLE-03-${v.branch}: ${v.name} -> ${v.code}',
              () async {
                final code = await runCli(
                  v.args,
                  env: v.env(),
                  table: tableOf(v.records),
                  addHresult: v.addHresult,
                );
                expect(code, v.code);
              },
            );
          }
        });

        group('Then: nothing is written to err', () {
          for (final v in _verdicts) {
            test(
              '[Edge] T-WDV-CLE-04-${v.branch}: ${v.name} -> err is empty',
              () async {
                final err = StringBuffer();
                await runCli(
                  v.args,
                  env: v.env(),
                  table: tableOf(v.records),
                  addHresult: v.addHresult,
                  err: err,
                );
                expect(err.toString(), '');
              },
            );
          }
        });
      });
    });

    group('Given: a null err', () {
      group('When: run is called with a usage error', () {
        group('Then: the exit code is still returned', () {
          test('[Edge] T-WDV-CLE-05: add without --batch -> 1', () async {
            expect(await runCli(_addWithoutBatch, withoutErr: true), 1);
          });
        });
      });
    });
  });
}
