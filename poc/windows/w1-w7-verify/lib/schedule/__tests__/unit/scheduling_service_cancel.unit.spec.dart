// src: lib/schedule/__tests__/unit/scheduling_service_cancel.unit.spec.dart
// @(#) : unit tests for SchedulingService.cancel
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/scheduling_service.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers
import '../fakes.dart';

/// Tag of `OLD`, the current toast of b1/a1.
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Tag of `PND`, the toast of the other key b2/a2.
const String _pnd = '20261122093000-a1b2c3d4-0123456789abcdef';

/// Failure of `scheduler.remove`.
const ScheduleException _toastError = ScheduleException(-1);

/// Failure of `table.remove`.
const StorageException _tableError = StorageException('remove failed');

/// Availability of an environment that cannot show notifications.
const Availability _unavailable = Availability(
  registered: true,
  displayNameSet: true,
  setting: NotificationSetting.disabledForUser,
  ok: false,
  reason: 'disabledForUser',
);

/// [MockToastScheduler] that also logs each removal with its Tag and group.
///
/// The base class still logs its entry without arguments; the "not called" checks
/// (T-WDV-SVX-05, 06, 08) match that entry, so the override must keep calling super.
class _ArgLoggingScheduler extends MockToastScheduler {
  /// Creates an empty scheduler; see [MockToastScheduler.new].
  _ArgLoggingScheduler(super.log);

  /// Logs `scheduler.remove(<tag>,<group>)`, then removes the toast as the base class
  /// does and returns its result.
  @override
  bool remove(String tag, String group) {
    log.add('scheduler.remove($tag,$group)');
    return super.remove(tag, group);
  }
}

/// [FakeMappingTable] that also logs each removal with its key.
///
/// The base class still logs its entry without arguments; the "not called" checks
/// (T-WDV-SVX-05, 06, 08) match that entry, so the override must keep calling super.
class _ArgLoggingTable extends FakeMappingTable {
  /// Creates an empty table; see [FakeMappingTable.new].
  _ArgLoggingTable(super.log);

  /// Logs `table.remove(<batchId>,<alarmId>)`, then removes the row as the base class does.
  @override
  void remove(String batchId, String alarmId) {
    log.add('table.remove($batchId,$alarmId)');
    super.remove(batchId, alarmId);
  }
}

/// Service under test with its fakes. b1/a1 (`OLD`) is in the table and,
/// unless [scheduled] is false, in the OS schedule.
class _Fixture {
  /// Creates the service. With [stored] b1/a1 (`OLD`) is in the table, and with
  /// [scheduled] its toast is scheduled too. [availability] is what `env.check` returns.
  _Fixture({
    bool stored = true,
    bool scheduled = true,
    Availability availability = const Availability.ok(),
  }) {
    env = FakeEnvironment(log, availability: availability);
    scheduler = _ArgLoggingScheduler(log);
    table = _ArgLoggingTable(log);
    service = SchedulingService(
      env: env,
      scheduler: scheduler,
      table: table,
      clock: FixedClock(DateTime(2026, 11, 22, 10)),
      random: FixedRandom('0123456789abcdef'),
      machineId: FixedMachineId('a1b2c3d4'),
    );
    if (stored) seed('b1', 'a1', _old, scheduled: scheduled);
  }

  /// Calls made to the fakes after the setup.
  final CallLog log = [];

  /// Environment fake.
  late final FakeEnvironment env;

  /// Scheduler fake.
  late final MockToastScheduler scheduler;

  /// Mapping table fake.
  late final FakeMappingTable table;

  /// Service under test.
  late final SchedulingService service;

  /// Stores the record of the key with [tag], schedules its toast when [scheduled],
  /// and clears the log of this setup.
  void seed(
    String batchId,
    String alarmId,
    String tag, {
    bool scheduled = true,
  }) {
    final at = DateTime(2026, 11, 22, 11).toUtc();
    table.put(
      MappingRecord(
        batchId: batchId,
        alarmId: alarmId,
        tag: tag,
        at: at,
        title: 't0',
        registeredAt: DateTime(2026, 11, 22, 9),
      ),
    );
    if (scheduled) {
      scheduler.seed(ScheduledToast(tag: tag, group: 'kallr', at: at));
    }
    log.clear();
  }

  /// Cancels b1/a1.
  void cancel() => service.cancel(batchId: 'b1', alarmId: 'a1');

  /// Tags of the toasts in the OS schedule.
  List<String> scheduledTags() => [
    for (final t in scheduler.list('kallr')) t.tag,
  ];
}

/// Tests for SchedulingService.cancel.
void main() {
  group('SchedulingService.cancel', () {
    /// Removes the toast and then the table record of one key.
    group('T-WDV-SVX: SchedulingService.cancel', () {
      group('Given: b1/a1 = OLD is in the table and the schedule', () {
        group('When: cancel(b1, a1) is called', () {
          group('Then: [T-15-01] - the toast and the record are removed', () {
            test('[Normal] T-WDV-SVX-01: OLD leaves the schedule', () {
              final f = _Fixture();

              f.cancel();

              expect(f.scheduledTags(), isNot(contains(_old)));
            });

            test('[Normal] T-WDV-SVX-02: the record leaves the table', () {
              final f = _Fixture();

              f.cancel();

              expect(f.table.get('b1', 'a1'), isNull);
            });

            test(
              '[Normal] T-WDV-SVX-03: the toast is removed before the record',
              () {
                final f = _Fixture();

                f.cancel();

                expect(f.log.where((c) => c.contains('.remove(')), [
                  'scheduler.remove($_old,kallr)',
                  'table.remove(b1,a1)',
                ]);
              },
            );
          });
        });
      });

      group('Given: the table is empty', () {
        group('When: cancel(b1, a1) is called', () {
          group(
            'Then: [T-15-02] - NotFoundException is thrown and nothing changes',
            () {
              test('[Error] T-WDV-SVX-04: NotFoundException is thrown', () {
                final f = _Fixture(stored: false);

                expect(f.cancel, throwsA(isA<NotFoundException>()));
              });

              test('[Error] T-WDV-SVX-05: no toast is removed', () {
                final f = _Fixture(stored: false);

                expect(f.cancel, throwsA(isA<NotFoundException>()));

                expect(f.log, isNot(contains('scheduler.remove')));
              });

              test('[Error] T-WDV-SVX-06: the table is not changed', () {
                final f = _Fixture(stored: false);

                expect(f.cancel, throwsA(isA<NotFoundException>()));

                expect(f.log, isNot(contains('table.remove')));
              });
            },
          );
        });
      });

      group(
        'Given: OLD is stored and scheduled, and scheduler.remove fails',
        () {
          group('When: cancel(b1, a1) is called', () {
            group(
              'Then: [T-15-03] - the error is passed on and the record is kept',
              () {
                test(
                  '[Error] T-WDV-SVX-07: ScheduleException is passed on as is',
                  () {
                    final f = _Fixture();
                    f.scheduler.failNextWith(ToastOp.remove, _toastError);

                    expect(f.cancel, throwsA(same(_toastError)));
                  },
                );

                test('[Error] T-WDV-SVX-08: the record is kept', () {
                  final f = _Fixture();
                  f.scheduler.failNextWith(ToastOp.remove, _toastError);

                  expect(f.cancel, throwsA(isA<ScheduleException>()));

                  expect(f.log, isNot(contains('table.remove')));
                  expect(f.table.get('b1', 'a1')?.tag, _old);
                });
              },
            );
          });
        },
      );

      group('Given: OLD is stored and scheduled, and table.remove fails', () {
        group('When: cancel(b1, a1) is called', () {
          group('Then: [T-15-04] - the error is passed on and only the record remains', () {
            test(
              '[Error] T-WDV-SVX-09: StorageException is passed on as is',
              () {
                final f = _Fixture();
                f.table.failNextRemove(_tableError);

                expect(f.cancel, throwsA(same(_tableError)));
              },
            );

            test('[Error] T-WDV-SVX-10: the toast is already removed', () {
              final f = _Fixture();
              f.table.failNextRemove(_tableError);

              expect(f.cancel, throwsA(isA<StorageException>()));

              expect(f.scheduledTags(), isNot(contains(_old)));
            });

            test('[Error] T-WDV-SVX-11: the record remains in the table', () {
              final f = _Fixture();
              f.table.failNextRemove(_tableError);

              expect(f.cancel, throwsA(isA<StorageException>()));

              expect(f.table.get('b1', 'a1')?.tag, _old);
            });
          });
        });

        group('When: list() is called after the failed cancel', () {
          group(
            'Then: [T-15-04] - the remaining record is reported as stale',
            () {
              test('[Error] T-WDV-SVX-12: list reports OLD as stale', () {
                final f = _Fixture();
                f.table.failNextRemove(_tableError);
                expect(f.cancel, throwsA(isA<StorageException>()));

                final entries = f.service.list();

                expect(
                  entries
                      .where((e) => e.record?.tag == _old)
                      .map((e) => e.state),
                  [EntryState.stale],
                );
              });
            },
          );
        });
      });

      group('Given: OLD is in the table only, its toast already gone', () {
        group('When: cancel(b1, a1) is called', () {
          group('Then: [T-15-05] - the record is removed without an error', () {
            test('[Edge] T-WDV-SVX-13: the cancel completes', () {
              final f = _Fixture(scheduled: false);

              expect(f.cancel, returnsNormally);
            });

            test('[Edge] T-WDV-SVX-14: the record leaves the table', () {
              final f = _Fixture(scheduled: false);

              f.cancel();

              expect(f.table.get('b1', 'a1'), isNull);
            });
          });
        });
      });

      group('Given: b1/a1 = OLD and b2/a2 = PND are stored and scheduled', () {
        group('When: cancel(b1, a1) is called', () {
          group('Then: [T-15-06] - the other key is unchanged', () {
            test(
              '[Edge] T-WDV-SVX-15: the record and toast of b2/a2 remain',
              () {
                final f = _Fixture()..seed('b2', 'a2', _pnd);

                f.cancel();

                expect(f.table.get('b2', 'a2')?.tag, _pnd);
                expect(f.scheduledTags(), [_pnd]);
              },
            );
          });
        });
      });

      group('Given: notifications cannot be shown', () {
        group('When: cancel(b1, a1) is called', () {
          group(
            'Then: [T-15-07] - the cancel does not depend on availability',
            () {
              test('[Edge] T-WDV-SVX-16: env.check is not called', () {
                final f = _Fixture(availability: _unavailable);

                f.cancel();

                expect(f.env.checked, isEmpty);
              });

              test('[Edge] T-WDV-SVX-17: the record is removed without UnavailableException', () {
                final f = _Fixture(availability: _unavailable);

                expect(f.cancel, returnsNormally);

                expect(f.table.get('b1', 'a1'), isNull);
              });
            },
          );
        });
      });
    });
  });
}
