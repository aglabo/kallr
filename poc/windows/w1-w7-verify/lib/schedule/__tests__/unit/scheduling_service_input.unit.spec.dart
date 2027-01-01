// src: lib/schedule/__tests__/unit/scheduling_service_input.unit.spec.dart
// @(#) : unit tests for SchedulingService input normalization and validation
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/scheduling_service.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers
import '../fakes.dart';

/// AUMID used unless a case passes another one.
const String _aumid = 'Kallr.Test';

/// Notification time `A1` (2026-11-22T12:00:00+09:00).
final DateTime _a1 = DateTime.parse('2026-11-22T12:00:00+09:00');

/// Tag registered for b1/a1 by [_Fixture.storeOld] (`OLD`).
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Service under test with its fakes; the table and the schedule start empty.
class _Fixture {
  /// Creates the service and its fakes.
  _Fixture() {
    env = FakeEnvironment(log);
    scheduler = MockToastScheduler(log);
    table = FakeMappingTable(log);
    service = SchedulingService(
      env: env,
      scheduler: scheduler,
      table: table,
      clock: FixedClock(DateTime(2026, 11, 22, 10)),
      random: FixedRandom('0123456789abcdef'),
      machineId: FixedMachineId('a1b2c3d4'),
    );
  }

  /// Calls made to the fakes.
  final CallLog log = [];

  /// Environment fake.
  late final FakeEnvironment env;

  /// Scheduler fake.
  late final MockToastScheduler scheduler;

  /// Mapping table fake.
  late final FakeMappingTable table;

  /// Service under test.
  late final SchedulingService service;

  /// Puts b1/a1 (`OLD`) into the table and the schedule, then clears the log.
  void storeOld() {
    final at = DateTime(2026, 11, 22, 11).toUtc();
    table.put(
      MappingRecord(
        batchId: 'b1',
        alarmId: 'a1',
        tag: _old,
        at: at,
        title: 't0',
        registeredAt: DateTime(2026, 11, 22, 9),
      ),
    );
    scheduler.seed(ScheduledToast(tag: _old, group: 'kallr', at: at));
    log.clear();
  }

  /// Runs `cancel` with valid values for every argument that is not passed.
  void cancel({String batchId = 'b1', String alarmId = 'a1'}) =>
      service.cancel(batchId: batchId, alarmId: alarmId);

  /// Runs `add` with valid values for every argument that is not passed.
  MappingRecord add({
    String batchId = 'b1',
    String alarmId = 'a1',
    String aumid = _aumid,
  }) => service.add(
    batchId: batchId,
    alarmId: alarmId,
    at: _a1,
    title: 't1',
    aumid: aumid,
  );
}

/// Asserts that [call] is rejected as a usage error before any side effect:
/// no environment check, and no table or scheduler call.
void _expectRejectedUntouched(void Function(_Fixture fixture) call) {
  final f = _Fixture();

  expect(() => call(f), throwsA(isA<UsageException>()));

  expect(f.env.checked, isEmpty);
  expect(
    f.log.where((c) => c.startsWith('table.') || c.startsWith('scheduler.')),
    isEmpty,
  );
}

/// Tests for the input handling of SchedulingService.
void main() {
  group('SchedulingService', () {
    /// Trims batchId, alarmId and aumid, and rejects empty values before any side effect.
    group('T-WDV-SVN: input normalization and validation', () {
      group('Given: batchId has surrounding spaces', () {
        group('When: add is called', () {
          group('Then: [T-18-01] - the trimmed batchId is used', () {
            test('[Normal] T-WDV-SVN-01: the returned batchId is trimmed', () {
              final record = _Fixture().add(batchId: ' b1 ');

              expect(record.batchId, 'b1');
            });

            test('[Normal] T-WDV-SVN-02: the record is stored under the trimmed key', () {
              final f = _Fixture()..add(batchId: ' b1 ');

              expect(f.table.get('b1', 'a1'), isNotNull);
            });
          });
        });
      });

      group('Given: alarmId has surrounding spaces', () {
        group('When: add is called', () {
          group('Then: [T-18-02] - the trimmed alarmId is used', () {
            test('[Normal] T-WDV-SVN-03: the returned alarmId is trimmed', () {
              final record = _Fixture().add(alarmId: ' a1 ');

              expect(record.alarmId, 'a1');
            });
          });
        });
      });

      group('Given: b1/a1 is stored and batchId has surrounding spaces', () {
        group('When: cancel is called', () {
          group('Then: [T-18-03] - the trimmed key is cancelled', () {
            test(
              '[Normal] T-WDV-SVN-04: the record and the toast are gone',
              () {
                final f = _Fixture()..storeOld();

                expect(() => f.cancel(batchId: ' b1 '), returnsNormally);
                expect(f.table.get('b1', 'a1'), isNull);
                expect(f.scheduler.list('kallr'), isEmpty);
              },
            );
          });
        });

        group('When: add is called', () {
          group('Then: [T-18-17] - the same key is replaced', () {
            test('[Edge] T-WDV-SVN-21: OLD is removed after the new add', () {
              final f = _Fixture()..storeOld();

              f.add(batchId: ' b1 ');

              expect(
                f.log.where({'scheduler.add', 'scheduler.remove'}.contains),
                ['scheduler.add', 'scheduler.remove'],
              );
              expect(
                f.scheduler.list('kallr').map((t) => t.tag),
                isNot(contains(_old)),
              );
            });
          });
        });
      });

      group('Given: b1/a1 is stored and alarmId has surrounding spaces', () {
        group('When: cancel is called', () {
          group('Then: [T-18-04] - the trimmed key is cancelled', () {
            test(
              '[Normal] T-WDV-SVN-05: the record and the toast are gone',
              () {
                final f = _Fixture()..storeOld();

                expect(() => f.cancel(alarmId: ' a1 '), returnsNormally);
                expect(f.table.get('b1', 'a1'), isNull);
                expect(f.scheduler.list('kallr'), isEmpty);
              },
            );
          });
        });
      });

      group('Given: aumid has surrounding spaces', () {
        group('When: add is called', () {
          group('Then: [T-18-05] - the trimmed aumid is checked', () {
            test(
              '[Normal] T-WDV-SVN-06: env.check receives the trimmed aumid',
              () {
                final f = _Fixture()..add(aumid: ' Kallr.Test ');

                expect(f.env.checked, ['Kallr.Test']);
              },
            );
          });
        });

        group('When: reRegisterAll is called', () {
          group('Then: [T-18-06] - the trimmed aumid is checked', () {
            test(
              '[Normal] T-WDV-SVN-07: env.check receives the trimmed aumid',
              () {
                final f = _Fixture();

                f.service.reRegisterAll(aumid: ' Kallr.Test ');

                expect(f.env.checked, ['Kallr.Test']);
              },
            );
          });
        });
      });

      group('Given: batchId is empty', () {
        group('When: add is called', () {
          group('Then: [T-18-07] - add is rejected before any side effect', () {
            test('[Error] T-WDV-SVN-08: UsageException is thrown', () {
              final f = _Fixture();

              expect(() => f.add(batchId: ''), throwsA(isA<UsageException>()));
            });

            test('[Error] T-WDV-SVN-09: env.check is not called', () {
              final f = _Fixture();

              expect(() => f.add(batchId: ''), throwsA(isA<UsageException>()));
              expect(f.env.checked, isEmpty);
            });

            test('[Error] T-WDV-SVN-10: the table and the scheduler are not touched', () {
              final f = _Fixture();

              expect(() => f.add(batchId: ''), throwsA(isA<UsageException>()));
              expect(
                f.log.where(
                  (c) => c.startsWith('table.') || c.startsWith('scheduler.'),
                ),
                isEmpty,
              );
            });
          });
        });

        group('When: cancel is called', () {
          group('Then: [T-18-11] - cancel is rejected before the table', () {
            test('[Error] T-WDV-SVN-14: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.cancel(batchId: ''),
                throwsA(isA<UsageException>()),
              );
            });

            test('[Error] T-WDV-SVN-15: the table is not touched', () {
              final f = _Fixture();

              expect(
                () => f.cancel(batchId: ''),
                throwsA(isNot(isA<NotFoundException>())),
              );
              expect(f.log.where((c) => c.startsWith('table.')), isEmpty);
            });
          });
        });
      });

      group('Given: alarmId is empty', () {
        group('When: add is called', () {
          group('Then: [T-18-08] - add is rejected', () {
            test('[Error] T-WDV-SVN-11: UsageException is thrown', () {
              final f = _Fixture();

              expect(() => f.add(alarmId: ''), throwsA(isA<UsageException>()));
            });
          });
        });

        group('When: cancel is called', () {
          group('Then: [T-18-12] - cancel is rejected', () {
            test('[Error] T-WDV-SVN-16: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.cancel(alarmId: ''),
                throwsA(isA<UsageException>()),
              );
            });
          });
        });
      });

      group('Given: batchId is only whitespace', () {
        group('When: add is called', () {
          group('Then: [T-18-09] - add is rejected', () {
            test('[Error] T-WDV-SVN-12: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.add(batchId: '   '),
                throwsA(isA<UsageException>()),
              );
            });
          });
        });

        group('When: cancel is called', () {
          group('Then: [T-18-13] - cancel is rejected', () {
            test('[Error] T-WDV-SVN-17: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.cancel(batchId: '   '),
                throwsA(isA<UsageException>()),
              );
            });
          });
        });
      });

      group('Given: alarmId is only whitespace', () {
        group('When: add is called', () {
          group('Then: [T-18-10] - add is rejected', () {
            test('[Error] T-WDV-SVN-13: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.add(alarmId: '   '),
                throwsA(isA<UsageException>()),
              );
            });
          });
        });

        group('When: cancel is called', () {
          group('Then: [T-18-14] - cancel is rejected', () {
            test('[Error] T-WDV-SVN-18: UsageException is thrown', () {
              final f = _Fixture();

              expect(
                () => f.cancel(alarmId: '   '),
                throwsA(isA<UsageException>()),
              );
            });
          });
        });
      });

      group('Given: aumid is only whitespace', () {
        group('When: add is called', () {
          group('Then: [T-18-15] - add is rejected before the check', () {
            test(
              '[Error] T-WDV-SVN-19: UsageException, env.check not called',
              () {
                final f = _Fixture();

                expect(
                  () => f.add(aumid: '   '),
                  throwsA(isA<UsageException>()),
                );
                expect(f.env.checked, isEmpty);
              },
            );
          });
        });

        group('When: reRegisterAll is called', () {
          group('Then: [T-18-16] - nothing is registered', () {
            test('[Error] T-WDV-SVN-20: UsageException, no scheduler call', () {
              final f = _Fixture();

              expect(
                () => f.service.reRegisterAll(aumid: '   '),
                throwsA(isA<UsageException>()),
              );
              expect(f.log.where((c) => c.startsWith('scheduler.')), isEmpty);
            });
          });
        });
      });

      group('Given: aumid has a disallowed character', () {
        group('When: add is called', () {
          group('Then: [T-01-01] - add is rejected before any side effect', () {
            test('[Error] T-WDV-SVN-22: non-ASCII characters are rejected', () {
              _expectRejectedUntouched((f) => f.add(aumid: 'Kallr.テスト'));
            });

            test('[Error] T-WDV-SVN-23: an inner space is rejected', () {
              _expectRejectedUntouched((f) => f.add(aumid: 'Kallr Test'));
            });

            test('[Error] T-WDV-SVN-24: a backslash is rejected', () {
              _expectRejectedUntouched((f) => f.add(aumid: r'Kallr\Test'));
            });
          });
        });
      });

      group('Given: aumid has every allowed symbol and surrounding spaces', () {
        group('When: add is called', () {
          group('Then: [T-01-02] - the trimmed aumid is accepted', () {
            test('[Normal] T-WDV-SVN-25: the record is returned', () {
              final f = _Fixture();

              final record = f.add(aumid: ' Kallr_Test-1.0 ');

              expect((record.batchId, record.alarmId), ('b1', 'a1'));
              expect(f.env.checked, ['Kallr_Test-1.0']);
            });
          });
        });
      });

      group('Given: aumid has a disallowed character for re-registration', () {
        group('When: reRegisterAll is called', () {
          group('Then: [T-02-01] - it is rejected before any side effect', () {
            test('[Error] T-WDV-SVN-26: non-ASCII characters are rejected', () {
              _expectRejectedUntouched(
                (f) => f.service.reRegisterAll(aumid: 'Kallr.テスト'),
              );
            });

            test('[Error] T-WDV-SVN-27: an inner space is rejected', () {
              _expectRejectedUntouched(
                (f) => f.service.reRegisterAll(aumid: 'Kallr Test'),
              );
            });

            test('[Error] T-WDV-SVN-28: a backslash is rejected', () {
              _expectRejectedUntouched(
                (f) => f.service.reRegisterAll(aumid: r'Kallr\Test'),
              );
            });
          });
        });
      });

      group(
        'Given: a re-registration aumid has every allowed symbol and spaces',
        () {
          group('When: reRegisterAll is called', () {
            group('Then: [T-02-02] - the trimmed aumid is accepted', () {
              test('[Normal] T-WDV-SVN-29: a report is returned', () {
                final f = _Fixture();

                final report = f.service.reRegisterAll(
                  aumid: ' Kallr_Test-1.0 ',
                );

                expect(report.exitCode, 0);
                expect(f.env.checked, ['Kallr_Test-1.0']);
              });
            });
          });
        },
      );
    }); // T-WDV-SVN
  });
}
