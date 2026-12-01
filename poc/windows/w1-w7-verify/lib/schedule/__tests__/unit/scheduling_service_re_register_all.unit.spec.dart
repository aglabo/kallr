// src: lib/schedule/__tests__/unit/scheduling_service_re_register_all.unit.spec.dart
// @(#) : unit tests for SchedulingService.reRegisterAll (re-registration from the mapping table)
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

/// Tag of the record `R`; its toast is in the scheduler only when a case seeds it.
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Application id passed to reRegisterAll.
const String _aumid = 'Kallr.Test';

/// Notification time of `R`, later than the clock of the fixture.
final DateTime _a1 = DateTime(2026, 11, 22, 12);

/// The record `R` that the table holds unless a case passes another one.
final MappingRecord _r = _recordAt(_a1);

/// The record whose notification time is earlier than the clock, for the skipped past cases.
final MappingRecord _past = _recordAt(DateTime(2026, 11, 22, 9));

/// The record whose notification time equals the clock, for the boundary case.
final MappingRecord _atNow = _recordAt(DateTime(2026, 11, 22, 10));

/// The record whose notification time is one second after the clock, for the boundary case.
final MappingRecord _atNextSecond = _recordAt(DateTime(2026, 11, 22, 10, 0, 1));

/// The toast expected after [_atNextSecond] is registered.
final ScheduledToast _atNextSecondToast = ScheduledToast(
  tag: _old,
  group: 'kallr',
  at: _atNextSecond.at,
);

/// The toast of `R`: seeded for the already present cases, expected after a registration.
final ScheduledToast _toast = ScheduledToast(
  tag: _old,
  group: 'kallr',
  at: _a1.toUtc(),
);

/// R1 of the mixed table: later than the clock and not scheduled.
final MappingRecord _r1 = _numberedRecord(1, DateTime(2026, 11, 22, 12));

/// R2 of the mixed table: earlier than the clock and not scheduled.
final MappingRecord _r2 = _numberedRecord(2, DateTime(2026, 11, 22, 9));

/// R3 of the mixed table: earlier than the clock, but its toast is scheduled.
final MappingRecord _r3 = _numberedRecord(3, DateTime(2026, 11, 22, 9));

/// R4 of the mixed table: later than the clock and not scheduled; its addition fails.
final MappingRecord _r4 = _numberedRecord(4, DateTime(2026, 11, 22, 12));

/// R5 of the mixed table: later than the clock and not scheduled, processed after R4.
final MappingRecord _r5 = _numberedRecord(5, DateTime(2026, 11, 22, 12));

/// Check result of an AUMID that is not registered, for the error cases.
const Availability _unregistered = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID が未登録',
);

/// Builds a table record of the Tag [_old] that differs only in its notification time.
///
/// [at] is the local notification time; the returned record holds it in UTC.
MappingRecord _recordAt(DateTime at) => MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _old,
  at: at.toUtc(),
  title: 't1',
  registeredAt: DateTime(2026, 11, 22, 9),
);

/// Builds the [n]th record of the mixed table; its keys, Tag and title end in [n].
///
/// [n] is a single digit. [at] is the local notification time; the returned record
/// holds it in UTC.
MappingRecord _numberedRecord(int n, DateTime at) => MappingRecord(
  batchId: 'b$n',
  alarmId: 'a$n',
  tag: '20261122090000-a1b2c3d4-000000000000000$n',
  at: at.toUtc(),
  title: 't$n',
  registeredAt: DateTime(2026, 11, 22, 9),
);

/// Builds a fixture whose table holds R1 to R5 in that order, with an empty log.
///
/// The scheduler holds the toast of R3 only, and the addition of R4 fails with
/// `Hresult.invalidArgument`. Returns the fixture.
_Fixture _mixedFixture() {
  final f = _Fixture(record: _r1);
  for (final record in [_r2, _r3, _r4, _r5]) {
    f.table.put(record);
  }
  f.scheduler.seed(ScheduledToast(tag: _r3.tag, group: 'kallr', at: _r3.at));
  f.scheduler.failAddOf(_r4.tag, Hresult.invalidArgument);
  f.log.clear();
  return f;
}

/// Service under test with its fakes; the table holds one record after construction,
/// or none when the case asks for an empty table.
class _Fixture {
  /// Creates the fixture, fills the table and clears the log of that setup.
  ///
  /// [availability] is the result of the environment check (default: available).
  /// [scheduled] puts the toast of `R` into the scheduler (default: the scheduler is empty).
  /// [record] is the record put into the table (default: `R`).
  /// [emptyTable] puts no record into the table, so [record] is ignored (default: false).
  /// [addFails] makes the next OS addition throw a `ScheduleException` (default: it succeeds).
  _Fixture({
    Availability availability = const Availability.ok(),
    bool scheduled = false,
    MappingRecord? record,
    bool emptyTable = false,
    bool addFails = false,
  }) {
    scheduler = MockToastScheduler(log);
    if (scheduled) scheduler.seed(_toast);
    if (addFails) scheduler.failNext(ToastOp.add, Hresult.invalidArgument);
    table = FakeMappingTable(log);
    service = SchedulingService(
      env: FakeEnvironment(log, availability: availability),
      scheduler: scheduler,
      table: table,
      clock: FixedClock(DateTime(2026, 11, 22, 10)),
      random: FixedRandom('0123456789abcdef'),
      machineId: FixedMachineId('a1b2c3d4'),
    );
    if (!emptyTable) table.put(record ?? _r);
    log.clear();
  }

  /// Calls made to the fakes after the setup.
  final CallLog log = [];

  /// Scheduler fake.
  late final MockToastScheduler scheduler;

  /// Mapping table fake.
  late final FakeMappingTable table;

  /// Service under test.
  late final SchedulingService service;

  /// Runs reRegisterAll with [_aumid] and returns its report.
  ReRegisterReport reRegisterAll() => service.reRegisterAll(aumid: _aumid);
}

/// Tests for SchedulingService.reRegisterAll.
void main() {
  group('SchedulingService.reRegisterAll', () {
    /// Registers again the table records whose toast the scheduler no longer holds, skips
    /// those whose notification time has passed, and reports those the OS rejects as failed.
    group('T-WDV-SVG: reRegisterAll', () {
      group('When: 正常系', () {
        test('[Normal] T-WDV-SVG-01: 予約が無い未来の record だけが registered に載る', () {
          final report = _Fixture().reRegisterAll();
          expect(report.registered, [_r]);
          expect(report.failed, isEmpty);
          expect(report.skippedPast, isEmpty);
          expect(report.alreadyPresent, isEmpty);
        });

        test('[Normal] T-WDV-SVG-02: 保存済みの Tag・時刻・title で OS に 1 回だけ追加する', () {
          final f = _Fixture();
          f.reRegisterAll();
          expect(f.log.where((c) => c == 'scheduler.add'), hasLength(1));
          expect(f.scheduler.list('kallr'), [_toast]);
          expect(f.scheduler.addedTitles, ['t1']);
        });

        test('[Normal] T-WDV-SVG-03: 対応表を変えず put も replace も呼ばない', () {
          final f = _Fixture();
          final before = f.table.all();
          f.reRegisterAll();
          expect(f.table.all(), before);
          expect(f.log, isNot(contains('table.put')));
          expect(f.log, isNot(contains('table.replace')));
        });

        test('[Normal] T-WDV-SVG-04: 失敗が無ければ exitCode は 0 である', () {
          final report = _Fixture().reRegisterAll();
          expect(report.exitCode, 0);
        });

        test(
          '[Normal] T-WDV-SVG-07: 予約が既にある record は alreadyPresent だけに載る',
          () {
            final report = _Fixture(scheduled: true).reRegisterAll();
            expect(report.alreadyPresent, [_r]);
            expect(report.registered, isEmpty);
            expect(report.failed, isEmpty);
            expect(report.skippedPast, isEmpty);
          },
        );

        test('[Normal] T-WDV-SVG-08: 予約が既にある record は OS に追加せず重複を作らない', () {
          final f = _Fixture(scheduled: true);
          f.reRegisterAll();
          expect(f.log, isNot(contains('scheduler.add')));
        });

        test('[Normal] T-WDV-SVG-17: 予約が既にある record の予約を削除しない', () {
          final f = _Fixture(scheduled: true);
          f.reRegisterAll();
          expect(f.log, isNot(contains('scheduler.remove')));
        });

        test('[Normal] T-WDV-SVG-18: 予約が既にある record があっても対応表を変えない', () {
          final f = _Fixture(scheduled: true);
          final before = f.table.all();
          f.reRegisterAll();
          expect(f.table.all(), before);
          expect(f.log, isNot(contains('table.put')));
          expect(f.log, isNot(contains('table.replace')));
        });

        test('[Normal] T-WDV-SVG-09: 予約が無い過去の record は skippedPast だけに載る', () {
          final report = _Fixture(record: _past).reRegisterAll();
          expect(report.skippedPast, [_past]);
          expect(report.registered, isEmpty);
          expect(report.failed, isEmpty);
          expect(report.alreadyPresent, isEmpty);
        });

        test('[Normal] T-WDV-SVG-10: 予約が無い過去の record は OS に追加しない', () {
          final f = _Fixture(record: _past);
          f.reRegisterAll();
          expect(f.log, isNot(contains('scheduler.add')));
        });

        test('[Normal] T-WDV-SVG-11: 過去のため登録しなくても exitCode は 0 である', () {
          final report = _Fixture(record: _past).reRegisterAll();
          expect(report.exitCode, 0);
        });
      });

      group('When: 異常系', () {
        test('[Error] T-WDV-SVG-05: 通知できないと UnavailableException を投げる', () {
          final f = _Fixture(availability: _unregistered);
          expect(f.reRegisterAll, throwsA(isA<UnavailableException>()));
        });

        test('[Error] T-WDV-SVG-06: 通知できないと確認のほかに何も呼ばない', () {
          final f = _Fixture(availability: _unregistered);
          expect(f.reRegisterAll, throwsA(isA<UnavailableException>()));
          expect(f.log, ['env.check']);
        });

        test(
          '[Error] T-WDV-SVG-13: 追加が OS のエラーで失敗した record は理由とともに failed に載る',
          () {
            final report = _Fixture(addFails: true).reRegisterAll();
            expect(report.failed, hasLength(1));
            expect(report.failed.single.record, _r);
            expect(
              report.failed.single.reason,
              contains(Hresult.invalidArgument.toRadixString(16)),
            );
          },
        );

        test('[Error] T-WDV-SVG-14: 追加が OS のエラーで失敗すると exitCode は 2 である', () {
          final report = _Fixture(addFails: true).reRegisterAll();
          expect(report.exitCode, 2);
        });

        test(
          '[Error] T-WDV-SVG-15: 追加が OS のエラーで失敗した record は registered に載らない',
          () {
            final report = _Fixture(addFails: true).reRegisterAll();
            expect(report.registered, isEmpty);
          },
        );

        test('[Error] T-WDV-SVG-16: 追加が OS のエラーで失敗しても対応表を変えない', () {
          final f = _Fixture(addFails: true);
          final before = f.table.all();
          f.reRegisterAll();
          expect(f.table.all(), before);
        });
      });

      group('When: エッジケース', () {
        test('[Edge] T-WDV-SVG-12: 通知時刻が now と同じ record は skippedPast に載り OS に追加しない', () {
          final f = _Fixture(record: _atNow);
          final report = f.reRegisterAll();
          expect(report.skippedPast, [_atNow]);
          expect(f.log, isNot(contains('scheduler.add')));
        });

        test(
          '[Edge] T-WDV-SVG-19: 通知時刻が now の 1 秒後の record は registered だけに載る',
          () {
            final report = _Fixture(record: _atNextSecond).reRegisterAll();
            expect(report.registered, [_atNextSecond]);
            expect(report.failed, isEmpty);
            expect(report.skippedPast, isEmpty);
            expect(report.alreadyPresent, isEmpty);
          },
        );

        test(
          '[Edge] T-WDV-SVG-27: 通知時刻が now の 1 秒後の record は OS に 1 回だけ追加して予約する',
          () {
            final f = _Fixture(record: _atNextSecond);
            f.reRegisterAll();
            expect(f.log.where((c) => c == 'scheduler.add'), hasLength(1));
            expect(f.scheduler.list('kallr'), [_atNextSecondToast]);
          },
        );

        test('[Edge] T-WDV-SVG-20: 混在する対応表では失敗の後の record も registered に載る', () {
          final report = _mixedFixture().reRegisterAll();
          expect(report.registered, [_r1, _r5]);
        });

        test('[Edge] T-WDV-SVG-21: 混在する対応表では追加が失敗した record だけが failed に載る', () {
          final report = _mixedFixture().reRegisterAll();
          expect(report.failed, hasLength(1));
          expect(report.failed.single.record, _r4);
        });

        test(
          '[Edge] T-WDV-SVG-22: 混在する対応表では予約が無い過去の record だけが skippedPast に載る',
          () {
            final report = _mixedFixture().reRegisterAll();
            expect(report.skippedPast, [_r2]);
          },
        );

        test(
          '[Edge] T-WDV-SVG-23: 混在する対応表では予約がある record だけが alreadyPresent に載る',
          () {
            final report = _mixedFixture().reRegisterAll();
            expect(report.alreadyPresent, [_r3]);
          },
        );

        test('[Edge] T-WDV-SVG-24: 混在する対応表でも失敗が 1 件あれば exitCode は 2 である', () {
          final report = _mixedFixture().reRegisterAll();
          expect(report.exitCode, 2);
        });

        test(
          '[Edge] T-WDV-SVG-26: 混在する対応表では失敗した record の後も対応表の順に OS に追加する',
          () {
            final f = _mixedFixture();
            f.reRegisterAll();
            expect(f.scheduler.addedTitles, ['t1', 't4', 't5']);
          },
        );

        test('[Edge] T-WDV-SVG-25: 対応表が空なら 4 つの一覧はすべて空で exitCode は 0 である', () {
          final report = _Fixture(emptyTable: true).reRegisterAll();
          expect(report.registered, isEmpty);
          expect(report.failed, isEmpty);
          expect(report.skippedPast, isEmpty);
          expect(report.alreadyPresent, isEmpty);
          expect(report.exitCode, 0);
        });
      });
    });
  });
}
