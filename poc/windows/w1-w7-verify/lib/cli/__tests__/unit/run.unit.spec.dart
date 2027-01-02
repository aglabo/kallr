// src: lib/cli/__tests__/unit/run.unit.spec.dart
// @(#) : unit tests for run: exit code and output of the commands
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
import 'package:w1_w7_verify/schedule/parse_at.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

import '../../../environment/__tests__/mock_notification_environment.dart';
import '../../../schedule/__tests__/fakes.dart';
import '../command_lines.dart';
import '../run_fixtures.dart';
import '../run_harness.dart';

// internal helpers

// constants

/// `add` command line with every required option and `--db`.
final _add = withDb(addLine, 'd1.sqlite3');

/// `cancel` command line for the key of [storedRecord], with `--db`.
final _cancel = withDb(cancelLine, 'd2.sqlite3');

/// `list` command line with every required option and `--db`.
final _list = withDb(listLine, 'd3.sqlite3');

/// `re-register-all` command line with every required option and `--db`.
final _reRegisterAll = withDb(reRegisterAllLine, 'd4.sqlite3');

/// Command lines that succeed, one row per command: ID branch, command line,
/// records the table holds before the run. The record of `cancel` is the one its
/// command line names, which `SchedulingService.cancel` must find.
final _succeedingCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', _add, const []),
  ('02', _list, [storedRecord]),
  ('03', showLine, const []),
  ('04', registerRegLine, const []),
  ('05', unregisterRegLine, const []),
  ('06', w5CheckRecordedLine, const []),
  ('07', _cancel, [storedRecord]),
  ('08', _reRegisterAll, [storedRecord]),
  ('09', cancelLine, [storedRecord]),
  ('10', listLine, const []),
  ('11', _reRegisterAll, const []),
  ('12', _reRegisterAll, [pastRecord]),
];

/// Command lines that succeed although notifications are unavailable: ID
/// branch, command line.
final _commandsWithoutCheck = <(String, List<String>)>[
  ('01', cancelLine),
  ('02', listLine),
];

/// Command lines that write to standard output, one row per command: ID branch,
/// command line, records the table holds before the run. `list` needs a record
/// to have a line to write.
final _writingCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', _add, const []),
  ('02', _list, [storedRecord]),
  ('03', showLine, const []),
  ('04', w5CheckRecordedLine, const []),
  ('05', _reRegisterAll, const []),
];

/// Command lines that write nothing to standard output: ID branch, command line,
/// records the table holds before the run.
final _silentCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', _cancel, [storedRecord]),
  ('02', registerRegLine, const []),
  ('03', unregisterRegLine, const []),
];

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

/// [listRecord] with a table time one hour before that of [listToast].
final _earlierRecord = numberedRecord(
  '1',
  at: listRecord.at.subtract(const Duration(hours: 1)),
);

/// One `list` case: the records of the table, the scheduled toasts and the whole
/// standard output expected.
typedef _ListCase = ({
  String branch,
  String category,
  String name,
  List<MappingRecord> records,
  List<ScheduledToast> toasts,
  String output,
});

/// Table states of `list` and what it writes for each.
final _listCases = <_ListCase>[
  (
    branch: '01',
    category: 'Normal',
    name: 'an ok entry -> 6 fields, local time with offset',
    records: [listRecord],
    toasts: [listToast],
    output: 'b1\ta1\tT1\t${localNineText()}\tt\tok\n',
  ),
  (
    branch: '02',
    category: 'Normal',
    name: 'an orphan -> - for the table values',
    records: const [],
    toasts: [listToast],
    output: '-\t-\tT1\t${localNineText()}\t-\torphan\n',
  ),
  (
    branch: '03',
    category: 'Edge',
    name: 'a stale entry -> time of the table',
    records: [listRecord],
    toasts: const [],
    output: 'b1\ta1\tT1\t${localNineText()}\tt\tstale\n',
  ),
  (
    branch: '04',
    category: 'Edge',
    name: 'an ok entry of two times -> time of the toast',
    records: [_earlierRecord],
    toasts: [listToast],
    output: 'b1\ta1\tT1\t${localNineText()}\tt\tok\n',
  ),
  (
    branch: '05',
    category: 'Edge',
    name: 'no entry -> no output',
    records: const [],
    toasts: const [],
    output: '',
  ),
  (
    branch: '06',
    category: 'Normal',
    name: 'records and orphans -> records by key, then orphans by Tag',
    records: [
      numberedRecord('2', at: listRecord.at),
      listRecord,
    ],
    toasts: [
      ScheduledToast(tag: 'O2', group: kGroup, at: listRecord.at),
      ScheduledToast(tag: 'O1', group: kGroup, at: listRecord.at),
    ],
    output:
        'b1\ta1\tT1\t${localNineText()}\tt\tstale\n'
        'b2\ta2\tT2\t${localNineText()}\tt\tstale\n'
        '-\t-\tO1\t${localNineText()}\t-\torphan\n'
        '-\t-\tO2\t${localNineText()}\t-\torphan\n',
  ),
];

/// One `show` case: the environment and the five lines expected.
typedef _ShowCase = ({
  String branch,
  String category,
  String name,
  MockNotificationEnvironment Function() env,
  String output,
});

/// Returns the five lines `show` writes for a registered AUMID with a
/// DisplayName that is disabled by [setting].
String _disabledLines(NotificationSetting setting) =>
    'registered: true\n'
    'displayNameSet: true\n'
    'setting: ${setting.name}\n'
    'ok: false\n'
    'reason: ${setting.name}\n';

/// Environment states and what `show` writes for each.
final _showCases = <_ShowCase>[
  (
    branch: '01',
    category: 'Normal',
    name: 'ok',
    env: MockNotificationEnvironment.ok,
    output:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: enabled\n'
        'ok: true\n'
        'reason: -\n',
  ),
  (
    branch: '02',
    category: 'Error',
    name: 'disabledForApplication',
    env: MockNotificationEnvironment.disabledForApplication,
    output: _disabledLines(NotificationSetting.disabledForApplication),
  ),
  (
    branch: '03',
    category: 'Error',
    name: 'disabledForUser',
    env: MockNotificationEnvironment.disabledForUser,
    output: _disabledLines(NotificationSetting.disabledForUser),
  ),
  (
    branch: '04',
    category: 'Error',
    name: 'disabledByGroupPolicy',
    env: MockNotificationEnvironment.disabledByGroupPolicy,
    output: _disabledLines(NotificationSetting.disabledByGroupPolicy),
  ),
  (
    branch: '05',
    category: 'Error',
    name: 'disabledByManifest',
    env: MockNotificationEnvironment.disabledByManifest,
    output: _disabledLines(NotificationSetting.disabledByManifest),
  ),
  (
    branch: '06',
    category: 'Edge',
    name: 'empty DisplayName -> setting not evaluated',
    env: MockNotificationEnvironment.displayNameEmpty,
    output:
        'registered: true\n'
        'displayNameSet: false\n'
        'setting: (not evaluated)\n'
        'ok: false\n'
        'reason: DisplayName が空\n',
  ),
  (
    branch: '07',
    category: 'Error',
    name: 'unregistered -> setting not evaluated',
    env: () => MockNotificationEnvironment(unregisteredAvailability),
    output:
        'registered: false\n'
        'displayNameSet: false\n'
        'setting: (not evaluated)\n'
        'ok: false\n'
        'reason: AUMID is not registered\n',
  ),
];

/// One `w5-check` case: the command line, the environment and the three lines
/// expected.
typedef _W5Case = ({
  String branch,
  String category,
  String name,
  List<String> args,
  MockNotificationEnvironment Function() env,
  String output,
});

/// Records and environments, and what `w5-check` writes for each.
final _w5Cases = <_W5Case>[
  (
    branch: '01',
    category: 'Normal',
    name: 'every field matching',
    args: w5CheckRecordedLine,
    env: MockNotificationEnvironment.ok,
    output:
        'aumid: match (recorded=app.x, observed=-)\n'
        'permission: match (recorded=user, observed=-)\n'
        'install-method: not checked (recorded=unpackaged, observed=-)\n',
  ),
  (
    branch: '02',
    category: 'Error',
    name: 'an unregistered AUMID -> mismatch with values',
    args: w5CheckRecordedLine,
    env: MockNotificationEnvironment.unregistered,
    output:
        'aumid: mismatch (recorded=app.x, observed=登録なし)\n'
        'permission: match (recorded=user, observed=-)\n'
        'install-method: not checked (recorded=unpackaged, observed=-)\n',
  ),
  (
    branch: '03',
    category: 'Error',
    name: 'no recorded AUMID -> unclear with -',
    args: withoutOption(w5CheckRecordedLine, '--recorded-aumid'),
    env: MockNotificationEnvironment.ok,
    output:
        'aumid: unclear (recorded=-, observed=-)\n'
        'permission: match (recorded=user, observed=-)\n'
        'install-method: not checked (recorded=unpackaged, observed=-)\n',
  ),
  (
    branch: '04',
    category: 'Edge',
    name: 'no --recorded-* at all -> every field unclear',
    args: w5CheckLine,
    env: MockNotificationEnvironment.ok,
    output:
        'aumid: unclear (recorded=-, observed=-)\n'
        'permission: unclear (recorded=-, observed=-)\n'
        'install-method: unclear (recorded=-, observed=-)\n',
  ),
];

/// One `re-register-all` case: the table, the toasts already scheduled, the
/// HRESULT of the first `add` and the whole standard output expected.
typedef _ReportCase = ({
  String branch,
  String category,
  String name,
  List<MappingRecord> records,
  List<ScheduledToast> toasts,
  int? addHresult,
  String output,
});

/// Returns the four count lines of a report.
String _counts(int registered, int failed, int past, int present) =>
    'registered: $registered\n'
    'failed: $failed\n'
    'skippedPast: $past\n'
    'alreadyPresent: $present\n';

/// Returns the scheduled toast of the Tag [tag] at the time of [storedRecord].
ScheduledToast _presentToast(String tag) =>
    ScheduledToast(tag: tag, group: kGroup, at: storedRecord.at);

/// Table states of `re-register-all` and what it writes for each.
final _reportCases = <_ReportCase>[
  (
    branch: '01',
    category: 'Normal',
    name: 'a future and a past record -> registered 1, skippedPast 1',
    records: [storedRecord, pastRecord],
    toasts: const [],
    addHresult: null,
    output: '${_counts(1, 0, 1, 0)}b1\ta1\t$kTag\nb2\ta2\tT2\n',
  ),
  (
    branch: '02',
    category: 'Normal',
    name: 'one record -> one registered line',
    records: [storedRecord],
    toasts: const [],
    addHresult: null,
    output: '${_counts(1, 0, 0, 0)}b1\ta1\t$kTag\n',
  ),
  (
    branch: '03',
    category: 'Error',
    name: 'a failed add -> failed 1, line with the reason',
    records: [storedRecord],
    toasts: const [],
    addHresult: Hresult.invalidArgument,
    output:
        '${_counts(0, 1, 0, 0)}b1\ta1\t$kTag\tScheduleException: 0x80070057\n',
  ),
  (
    branch: '04',
    category: 'Edge',
    name: 'no record -> four zero lines',
    records: const [],
    toasts: const [],
    addHresult: null,
    output: _counts(0, 0, 0, 0),
  ),
  (
    branch: '05',
    category: 'Normal',
    name: 'every list -> lines of the lists in order',
    // The one failing add is that of the first record to be added.
    records: [
      numberedRecord('3'),
      storedRecord,
      pastRecord,
      numberedRecord('4'),
    ],
    toasts: [_presentToast('T4')],
    addHresult: Hresult.invalidArgument,
    output:
        '${_counts(1, 1, 1, 1)}'
        'b1\ta1\t$kTag\n'
        'b3\ta3\tT3\tScheduleException: 0x80070057\n'
        'b2\ta2\tT2\n'
        'b4\ta4\tT4\n',
  ),
  (
    branch: '06',
    category: 'Edge',
    name: 'separators in batchId and alarmId -> spaces',
    records: [
      MappingRecord(
        batchId: 'b\t1',
        alarmId: 'a\r\n1',
        tag: 'T1',
        at: storedRecord.at,
        title: 't',
        registeredAt: storedRecord.registeredAt,
      ),
    ],
    toasts: const [],
    addHresult: null,
    output: '${_counts(1, 0, 0, 0)}b 1\ta  1\tT1\n',
  ),
];

// test body

/// `run` executes one CLI command line and returns its exit code.
void main() {
  /// What a command that runs to completion returns and writes.
  group('T-WDV-CLI: run', () {
    group('Given: a command line that can succeed', () {
      group('When: run is called', () {
        group('Then: the exit code is 0', () {
          for (final (branch, args, records) in _succeedingCommands) {
            test(
              '[Normal] T-WDV-CLI-01-$branch: ${args.join(' ')} with ${records.length} records -> 0',
              () async {
                expect(await runCli(args, table: tableOf(records)), 0);
              },
            );
          }
        });
      });
    });

    group('Given: notifications are unavailable', () {
      group('When: run is called with a command that does not check', () {
        group('Then: the exit code is 0', () {
          for (final (branch, args) in _commandsWithoutCheck) {
            test('[Edge] T-WDV-CLI-02-$branch: ${args.first} -> 0', () async {
              final env = MockNotificationEnvironment.disabledForUser();
              final code = await runCli(args, env: env, table: storedTable());
              expect(code, 0);
            });
          }
        });
      });
    });

    group('Given: a null out', () {
      group('When: run is called with a command that writes', () {
        group('Then: the exit code is 0', () {
          for (final (branch, args, records) in _writingCommands) {
            test('[Edge] T-WDV-CLI-03-$branch: ${args.first} -> 0', () async {
              final table = tableOf(records);
              expect(await runCli(args, table: table, withoutOut: true), 0);
            });
          }
        });
      });
    });

    group('Given: a command without output', () {
      group('When: run is called', () {
        group('Then: nothing is written to out', () {
          for (final (branch, args, records) in _silentCommands) {
            test(
              '[Normal] T-WDV-CLI-04-$branch: ${args.first} -> out is empty',
              () async {
                expect(await stdOutput(args, table: tableOf(records)), '');
              },
            );
          }
        });
      });
    });

    group('Given: an add command line', () {
      group('When: run is called', () {
        group('Then: the new Tag is written and the record stored', () {
          test(
            '[Normal] T-WDV-CLI-05: add -> out has only the Tag line',
            () async {
              expect(await stdOutput(_add), '$kTag\n');
            },
          );

          for (final (branch, field, read, expected) in _storedFields) {
            test(
              '[Normal] T-WDV-CLI-06-$branch: stored $field is that of the option',
              () async {
                final table = FakeMappingTable([]);
                await runCli(_addDistinct, table: table);
                expect(read(table.all().single), expected);
              },
            );
          }

          test('[Edge] T-WDV-CLI-07: add -> writes nothing to err', () async {
            final err = StringBuffer();
            await runCli(_add, err: err);
            expect(err.toString(), '');
          });
        });
      });
    });

    group('Given: table records and scheduled toasts', () {
      group('When: run is called with list', () {
        group('Then: one line per entry is written', () {
          for (final c in _listCases) {
            test(
              '[${c.category}] T-WDV-CLI-08-${c.branch}: ${c.name}',
              () async {
                final output = await stdOutput(
                  _list,
                  table: tableOf(c.records),
                  toasts: c.toasts,
                );
                expect(output, c.output);
              },
            );
          }
        });
      });
    });

    group('Given: a check result of the environment', () {
      group('When: run is called with show', () {
        group('Then: five lines are written in order', () {
          for (final c in _showCases) {
            test(
              '[${c.category}] T-WDV-CLI-09-${c.branch}: ${c.name}',
              () async {
                expect(await stdOutput(showLine, env: c.env()), c.output);
              },
            );
          }
        });
      });
    });

    group('Given: a W5 record', () {
      group('When: run is called with w5-check', () {
        group('Then: three lines are written in order', () {
          for (final c in _w5Cases) {
            test(
              '[${c.category}] T-WDV-CLI-10-${c.branch}: ${c.name}',
              () async {
                expect(await stdOutput(c.args, env: c.env()), c.output);
              },
            );
          }
        });
      });
    });

    group('Given: records in the mapping table', () {
      group('When: run is called with re-register-all', () {
        group('Then: counts and one line per record are written', () {
          for (final c in _reportCases) {
            test(
              '[${c.category}] T-WDV-CLI-11-${c.branch}: ${c.name}',
              () async {
                final output = await stdOutput(
                  _reRegisterAll,
                  table: tableOf(c.records),
                  toasts: c.toasts,
                  addHresult: c.addHresult,
                );
                expect(output, c.output);
              },
            );
          }

          test(
            '[Edge] T-WDV-CLI-12: Tag separators -> spaces, table kept',
            () async {
              // The one failing add is that of the first record to be added.
              final table = tableOf([
                numberedRecord('3', tag: 'f\r1'),
                numberedRecord('1', tag: 'r\t1'),
                numberedRecord('2', tag: 's\n1', at: pastRecord.at),
                numberedRecord('4', tag: 'p\r\n1'),
              ]);
              final output = await stdOutput(
                _reRegisterAll,
                table: table,
                toasts: [_presentToast('p\r\n1')],
                addHresult: Hresult.invalidArgument,
              );
              expect(
                output,
                '${_counts(1, 1, 1, 1)}'
                'b1\ta1\tr 1\n'
                'b3\ta3\tf 1\tScheduleException: 0x80070057\n'
                'b2\ta2\ts 1\n'
                'b4\ta4\tp  1\n',
              );
              expect(table.all().map((r) => r.tag), [
                'f\r1',
                'r\t1',
                's\n1',
                'p\r\n1',
              ]);
            },
          );
        });
      });
    });
  });
}
