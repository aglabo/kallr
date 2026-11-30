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
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/scheduling_service.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers
import '../fakes.dart';

/// Tag of the record `R`, whose toast is missing from the scheduler.
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Application id passed to reRegisterAll.
const String _aumid = 'Kallr.Test';

/// Notification time of `R`, later than the clock of the fixture.
final DateTime _a1 = DateTime.parse('2026-11-22T12:00:00+09:00');

/// The record `R` that the table holds in every case.
final MappingRecord _r = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _old,
  at: _a1.toUtc(),
  title: 't1',
  registeredAt: DateTime(2026, 11, 22, 9),
);

/// Service under test with its fakes; the table holds `R` and the scheduler is empty.
class _Fixture {
  /// Creates the fixture, puts `R` into the table and clears the log of that setup.
  _Fixture() {
    scheduler = MockToastScheduler(log);
    table = FakeMappingTable(log);
    service = SchedulingService(
      env: FakeEnvironment(log),
      scheduler: scheduler,
      table: table,
      clock: FixedClock(DateTime(2026, 11, 22, 10)),
      random: FixedRandom('0123456789abcdef'),
      machineId: FixedMachineId('a1b2c3d4'),
    );
    table.put(_r);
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
    /// Registers again the table records whose toast the scheduler no longer holds.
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
          expect(f.scheduler.list('kallr'), [
            ScheduledToast(tag: _old, group: 'kallr', at: _a1),
          ]);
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
      });
    });
  });
}
