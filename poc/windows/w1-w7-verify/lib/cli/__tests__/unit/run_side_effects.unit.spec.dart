// src: lib/cli/__tests__/unit/run_side_effects.unit.spec.dart
// @(#) : unit tests for run: calls to the injected dependencies
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:io';

import 'package:test/test.dart';

// helpers
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/store/default_db_path.dart';

import '../../../environment/__tests__/fakes.dart';
import '../../../environment/__tests__/mock_notification_environment.dart';
import '../../../schedule/__tests__/fakes.dart';
import '../command_lines.dart';
import '../run_fixtures.dart';
import '../run_harness.dart';

// internal helpers

// types

/// What one run did to the injected dependencies.
typedef _Calls = ({
  int code,
  String out,
  List<String> openedPaths,
  List<String> schedulerAumids,
  List<String> log,
  MockNotificationEnvironment env,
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

/// Command lines with `--db`, and the path expected to be opened. The `null`
/// path stands for the default one.
final _storePathCases = <(String, List<String>, String?)>[
  ('01', _add, 'd1.sqlite3'),
  ('02', _cancel, 'd2.sqlite3'),
  ('03', _list, 'd3.sqlite3'),
  ('04', _reRegisterAll, 'd4.sqlite3'),
  ('05', addLine, null),
  ('06', cancelLine, null),
  ('07', listLine, null),
  ('08', reRegisterAllLine, null),
];

/// Command lines that must succeed without opening the store.
const _storelessCommands = <(String, List<String>)>[
  ('01', showLine),
  ('02', registerRegLine),
  ('03', unregisterRegLine),
  ('04', w5CheckRecordedLine),
];

/// Command lines that use a scheduler.
final _schedulingCommands = <(String, List<String>)>[
  ('01', _add),
  ('02', _cancel),
  ('03', _list),
  ('04', _reRegisterAll),
];

/// Command lines that check the environment, and the AUMIDs `check` receives.
final _checkingCommands = <(String, List<String>, List<String>)>[
  ('01', showLine, ['app.x']),
  ('02', ['show', '--aumid', ' app.x '], ['app.x']),
  ('03', _add, ['app.x']),
];

/// Command lines that must not check the environment.
final _nonCheckingCommands = <(String, List<String>)>[
  ('01', cancelLine),
  ('02', listLine),
  ('03', registerRegLine),
  ('04', unregisterRegLine),
];

/// Effects `add` must not have when notifications are unavailable: ID branch,
/// effect name, how to read it, expected value.
final _unavailableAddCases =
    <(String, String, Object Function(_Calls), Object)>[
      ('01', 'adds no toast', (c) => c.log, isEmpty),
      ('02', 'registers nothing', (c) => c.env.registerCalls, isEmpty),
      ('03', 'writes nothing to out', (c) => c.out, ''),
      ('04', 'opens no store', (c) => c.openedPaths, isEmpty),
    ];

/// Command lines with a usage error found by `run` or the command.
final _usageErrorCases = <(String, String, List<String>)>[
  ('01', 'no argument', const []),
  ('02', 'an unknown command', const ['bogus']),
  ('03', 'add without --batch', withoutOption(_add, '--batch')),
  ('04', 'add with an unparsable --at', withValue(_add, '--at', 'not-a-date')),
  ('05', 'show without --aumid', const ['show']),
  (
    '06',
    'register-reg without --display-name',
    withoutOption(registerRegLine, '--display-name'),
  ),
  (
    '07',
    'register-reg with a blank --display-name',
    withValue(registerRegLine, '--display-name', '   '),
  ),
];

/// Command lines with an AUMID that has a disallowed character, one row per
/// command: ID branch, command line, records the table holds before the run.
final _disallowedAumidCommands = <(String, List<String>, List<MappingRecord>)>[
  ('01', withValue(_add, '--aumid', 'かるる.通知'), const []),
  ('02', withValue(_cancel, '--aumid', 'Kallr App'), [storedRecord]),
  ('03', withValue(_list, '--aumid', r'Kallr\Notify'), const []),
  ('04', withValue(_reRegisterAll, '--aumid', 'かるる.通知'), [storedRecord]),
  ('05', withValue(showLine, '--aumid', 'Kallr App'), const []),
  ('06', withValue(registerRegLine, '--aumid', r'Kallr\Notify'), const []),
  ('07', withValue(unregisterRegLine, '--aumid', 'かるる.通知'), const []),
  ('08', withValue(w5CheckRecordedLine, '--aumid', 'Kallr App'), const []),
];

// functions

/// Runs [args] with an environment [env] (ok when omitted) and an empty table,
/// and returns what the run did.
Future<_Calls> _callsOf(
  List<String> args, {
  MockNotificationEnvironment? env,
}) async {
  final environment = env ?? MockNotificationEnvironment.ok();
  final out = StringBuffer();
  final openedPaths = <String>[];
  final schedulerAumids = <String>[];
  final log = <String>[];
  final code = await runCli(
    args,
    env: environment,
    out: out,
    openedPaths: openedPaths,
    schedulerAumidLog: schedulerAumids,
    log: log,
  );
  return (
    code: code,
    out: out.toString(),
    openedPaths: openedPaths,
    schedulerAumids: schedulerAumids,
    log: log,
    env: environment,
  );
}

// test body

/// `run` calls only the dependencies its command needs.
void main() {
  /// Store, scheduler and environment calls of each command.
  group('T-WDV-CLD: run', () {
    group('Given: a command that uses the store', () {
      group('When: run is called', () {
        group('Then: the store is opened at --db or the default path', () {
          for (final (branch, args, path) in _storePathCases) {
            test(
              '[Normal] T-WDV-CLD-01-$branch: ${args.first} -> ${path ?? 'the default path'}',
              () async {
                final opened = await openedPathsOf(args, table: storedTable());
                expect(opened, [path ?? defaultDbPath(Platform.environment)]);
              },
            );
          }
        });
      });
    });

    group('Given: a command that does not use the store', () {
      group('When: run is called', () {
        group('Then: no store and no scheduler is made', () {
          for (final (branch, args) in _storelessCommands) {
            test(
              '[Edge] T-WDV-CLD-02-$branch: ${args.first} -> opens no store',
              () async {
                expect(await openedPathsOf(args), isEmpty);
              },
            );
          }

          for (final (branch, args) in _storelessCommands) {
            test(
              '[Edge] T-WDV-CLD-03-$branch: ${args.first} -> no schedulerFor call',
              () async {
                expect((await _callsOf(args)).schedulerAumids, isEmpty);
              },
            );
          }
        });
      });
    });

    group('Given: a command that schedules', () {
      group('When: run is called', () {
        group('Then: the scheduler is that of --aumid', () {
          for (final (branch, args) in _schedulingCommands) {
            test(
              '[Normal] T-WDV-CLD-04-$branch: ${args.first} -> schedulerFor app.x',
              () async {
                final aumids = <String>[];
                await runCli(
                  args,
                  table: storedTable(),
                  schedulerAumidLog: aumids,
                );
                expect(aumids, ['app.x']);
              },
            );
          }
        });
      });
    });

    group('Given: a command that checks the environment', () {
      group('When: run is called', () {
        group('Then: the trimmed --aumid is checked once', () {
          for (final (branch, args, checked) in _checkingCommands) {
            test(
              '[Normal] T-WDV-CLD-05-$branch: ${args.first} ${args[args.indexOf('--aumid') + 1]} -> checks $checked',
              () async {
                // FakeEnvironment throws on register and unregister.
                final env = FakeEnvironment(<String>[]);
                await runCli(args, env: env);
                expect(env.checked, checked);
              },
            );
          }
        });
      });
    });

    group('Given: a command that does not check the environment', () {
      group('When: run is called', () {
        group('Then: env.check is never called', () {
          for (final (branch, args) in _nonCheckingCommands) {
            test(
              '[Edge] T-WDV-CLD-06-$branch: ${args.first} -> no check',
              () async {
                final env = MockNotificationEnvironment.ok();
                await runCli(args, env: env, table: storedTable());
                expect(env.checkCalls, isEmpty);
              },
            );
          }
        });
      });
    });

    group('Given: a registration command', () {
      group('When: run is called', () {
        group('Then: only its registry operation is called', () {
          test(
            '[Normal] T-WDV-CLD-07: register-reg -> only registers',
            () async {
              final env = MockNotificationEnvironment.ok();
              await runCli(registerRegLine, env: env);
              expect(env.registerCalls, [
                (aumid: 'app.x', displayName: 'Kallr'),
              ]);
              expect(env.unregisterCalls, isEmpty);
            },
          );

          test(
            '[Normal] T-WDV-CLD-08: unregister-reg -> only unregisters',
            () async {
              final env = MockNotificationEnvironment.ok();
              await runCli(unregisterRegLine, env: env);
              expect(env.unregisterCalls, ['app.x']);
              expect(env.registerCalls, isEmpty);
            },
          );
        });
      });
    });

    group('Given: notifications are unavailable', () {
      group('When: run is called with add', () {
        group('Then: nothing is changed', () {
          for (final (branch, effect, read, expected) in _unavailableAddCases) {
            test('[Error] T-WDV-CLD-09-$branch: add -> $effect', () async {
              final calls = await _callsOf(
                _add,
                env: MockNotificationEnvironment.disabledForUser(),
              );
              expect(read(calls), expected);
            });
          }
        });
      });

      group('When: run is called with re-register-all', () {
        group('Then: nothing is scheduled', () {
          test(
            '[Error] T-WDV-CLD-10: re-register-all -> adds no toast',
            () async {
              final env = MockNotificationEnvironment.disabledForUser();
              final log = <String>[];
              await runCli(
                _reRegisterAll,
                env: env,
                table: storedTable(),
                log: log,
              );
              expect(log, isNot(contains('scheduler.add')));
            },
          );
        });
      });
    });

    group('Given: a command line with a usage error', () {
      group('When: run is called', () {
        group('Then: nothing is called', () {
          for (final (branch, name, args) in _usageErrorCases) {
            test(
              '[Error] T-WDV-CLD-11-$branch: $name -> 1, no store, env or schedule',
              () async {
                final calls = await _callsOf(args);
                expect(calls.code, 1);
                expect(calls.openedPaths, isEmpty);
                expect(calls.schedulerAumids, isEmpty);
                expect(calls.log, isEmpty);
                expect(calls.env.checkCalls, isEmpty);
                expect(calls.env.registerCalls, isEmpty);
                expect(calls.env.unregisterCalls, isEmpty);
              },
            );
          }
        });
      });
    });

    /// The entry check of `--aumid`, which every command goes through.
    group('Given: an --aumid with a disallowed character', () {
      group('When: run is called with any command', () {
        group('Then: [T-11-29] - is a usage error with no side effects', () {
          for (final (branch, args, records) in _disallowedAumidCommands) {
            test(
              '[Error] T-WDV-CLD-12-$branch: ${args.first} -> exit code 1, nothing called',
              () async {
                final env = MockNotificationEnvironment.ok();
                final probe = RecordingPermissionProbe('user');
                final table = tableOf(records);
                final openedPaths = <String>[];
                final schedulerAumidLog = <String>[];
                final code = await runCli(
                  args,
                  env: env,
                  probe: probe,
                  table: table,
                  openedPaths: openedPaths,
                  schedulerAumidLog: schedulerAumidLog,
                );
                expect(code, 1);
                expect(openedPaths, isEmpty);
                expect(schedulerAumidLog, isEmpty);
                expect(env.checkCalls, isEmpty);
                expect(env.isRegisteredCalls, isEmpty);
                expect(env.registerCalls, isEmpty);
                expect(env.unregisterCalls, isEmpty);
                expect(probe.calls, 0);
                expect(table.all(), records);
              },
            );
          }

          test(
            '[Error] T-WDV-CLD-13: show -> err names the disallowed AUMID',
            () async {
              final err = StringBuffer();
              await runCli(
                withValue(showLine, '--aumid', 'Kallr App'),
                err: err,
              );
              expect(
                err.toString(),
                'AUMID may contain only A-Z a-z 0-9 _ . -: Kallr App\n',
              );
            },
          );
        });
      });
    });

    group('Given: an --aumid of allowed characters only', () {
      group('When: run is called with show', () {
        group('Then: [T-11-30] - passes it through unchanged', () {
          test(
            '[Edge] T-WDV-CLD-14: show --aumid AZaz09_.- -> checks it, 0',
            () async {
              final env = MockNotificationEnvironment.ok();
              final args = withValue(showLine, '--aumid', 'AZaz09_.-');
              expect(await runCli(args, env: env), 0);
              expect(env.checkCalls, ['AZaz09_.-']);
            },
          );
        });
      });
    });

    group('Given: a --recorded-aumid with a disallowed character', () {
      group('When: run is called with w5-check and an allowed --aumid', () {
        group('Then: [T-11-31] - the entry check leaves it alone', () {
          test(
            '[Edge] T-WDV-CLD-15: w5-check -> looks up --recorded-aumid, 0',
            () async {
              final env = MockNotificationEnvironment.ok();
              final args = withValue(
                w5CheckRecordedLine,
                '--recorded-aumid',
                'かるる',
              );
              expect(await runCli(args, env: env), 0);
              expect(env.isRegisteredCalls, ['かるる']);
            },
          );
        });
      });
    });
  });
}
