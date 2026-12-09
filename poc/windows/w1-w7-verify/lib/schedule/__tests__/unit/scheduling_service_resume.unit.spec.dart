// src: lib/schedule/__tests__/unit/scheduling_service_resume.unit.spec.dart
// @(#) : unit tests for SchedulingService resuming pending replacements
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

/// Tag of the superseded toast `OLD`, still scheduled in the state P2.
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Tag of the replacing record `PND`, not yet scheduled in the state P2.
const String _pnd = '20261122093000-a1b2c3d4-0123456789abcdef';

/// Notification time of `OLD` (2026-11-22T11:00:00+09:00).
final DateTime _oldAt = DateTime.parse('2026-11-22T11:00:00+09:00');

/// Notification time of `PND` (2026-11-22T13:00:00+09:00).
final DateTime _pndAt = DateTime.parse('2026-11-22T13:00:00+09:00');

/// Tag the requested add allocates (`ADD1`).
const String _add1 = '20261122100000-a1b2c3d4-0123456789abcdef';

/// Notification time `A1` of the requested add (2026-11-22T12:00:00+09:00).
final DateTime _a1 = DateTime.parse('2026-11-22T12:00:00+09:00');

/// Current record of b1/a1 before the replacement; its Tag is `OLD`.
final MappingRecord _oldRecord = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _old,
  at: _oldAt.toUtc(),
  title: 't0',
  registeredAt: DateTime(2026, 11, 22, 9),
);

/// Pending record that replaces [_oldRecord]; its Tag is `PND`.
final MappingRecord _pndRecord = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _pnd,
  at: _pndAt.toUtc(),
  title: '再開後',
  registeredAt: DateTime(2026, 11, 22, 9, 30),
);

/// [MockToastScheduler] that also logs each addition and removal with its Tag,
/// for the cases that check the order of the calls.
class _TagLoggingScheduler extends MockToastScheduler {
  /// Creates an empty scheduler; see [MockToastScheduler.new].
  _TagLoggingScheduler(super.log);

  /// Logs `scheduler.add(<tag>)`, then adds the toast as the base class does.
  @override
  void add({
    required String tag,
    required String group,
    required DateTime at,
    required String title,
  }) {
    log.add('scheduler.add($tag)');
    super.add(tag: tag, group: group, at: at, title: title);
  }

  /// Logs `scheduler.remove(<tag>)`, then removes the toast as the base class does
  /// and returns its result.
  @override
  bool remove(String tag, String group) {
    log.add('scheduler.remove($tag)');
    return super.remove(tag, group);
  }
}

/// Service under test with its fakes, in the state P2: the replacement of b1/a1
/// stopped before stage 2.
///
/// The table holds `PND` as the pending row of `OLD`, and the scheduler holds `OLD` only
/// (or `OLD` and `PND` in the state P3).
class _Fixture {
  /// Creates the fixture, builds the state P2 and clears the log of that setup.
  ///
  /// With [pndScheduled] the replacing toast `PND` is also scheduled: the state P3,
  /// where the replacement stopped before stage 3 and both toasts remain.
  ///
  /// With [pndScheduled] and without [oldScheduled] only `PND` is scheduled: the state P4,
  /// where the replacement stopped before stage 4 and the superseded toast is already gone.
  _Fixture({bool pndScheduled = false, bool oldScheduled = true}) {
    scheduler = _TagLoggingScheduler(log);
    table = FakeMappingTable(log);
    service = SchedulingService(
      env: FakeEnvironment(log),
      scheduler: scheduler,
      table: table,
      clock: FixedClock(DateTime(2026, 11, 22, 10)),
      random: FixedRandom('0123456789abcdef'),
      machineId: FixedMachineId('a1b2c3d4'),
    );
    table.put(_oldRecord);
    table.replace(_pndRecord);
    if (oldScheduled) {
      scheduler.seed(ScheduledToast(tag: _old, group: 'kallr', at: _oldAt));
    }
    if (pndScheduled) {
      scheduler.seed(ScheduledToast(tag: _pnd, group: 'kallr', at: _pndAt));
    }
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

  /// Adds the notification of another key (b2/a2) and returns its record.
  MappingRecord add() => service.add(
    batchId: 'b2',
    alarmId: 'a2',
    at: _a1,
    title: 't1',
    aumid: 'Kallr.Test',
  );
}

/// Tells whether [call], a log entry, belongs to the order of the resume and the add:
/// a Tag-carrying addition or removal, or the completion of a removal.
///
/// Returns false for every other entry, including the entries without a Tag.
bool _isOrderedCall(String call) =>
    call.startsWith('scheduler.add(') ||
    call.startsWith('scheduler.remove(') ||
    call == 'table.completeRemoval';

/// Tests for SchedulingService resuming pending replacements.
void main() {
  group('SchedulingService: resume pending replacements', () {
    /// Finishes the replacements that stopped halfway, before the requested operation.
    group('T-WDV-SVP: resume pending replacements', () {
      group('When: 正常系', () {
        test('[Normal] T-WDV-SVP-01: 段階 2 の前で止まった保留は置換後の予約を OS に追加する', () {
          final f = _Fixture()..add();
          expect(
            f.scheduler.list('kallr'),
            contains(ScheduledToast(tag: _pnd, group: 'kallr', at: _pndAt)),
          );
          expect(f.scheduler.addedTitles, contains('再開後'));
        });

        test('[Normal] T-WDV-SVP-02: 段階 2 の前で止まった保留は置換前の予約を OS から削除する', () {
          final f = _Fixture()..add();
          expect(
            f.scheduler.list('kallr').map((t) => t.tag),
            isNot(contains(_old)),
          );
        });

        test('[Normal] T-WDV-SVP-03: 段階 2 の前で止まった保留は完了して残らず置換後が現行になる', () {
          final f = _Fixture()..add();
          expect(f.table.pendingRemovals(), isEmpty);
          expect(f.table.get('b1', 'a1')?.tag, _pnd);
        });

        test('[Normal] T-WDV-SVP-04: 保留の処理は要求された add の追加より先に完了する', () {
          final f = _Fixture()..add();
          expect(f.log.where(_isOrderedCall), [
            'scheduler.add($_pnd)',
            'scheduler.remove($_old)',
            'table.completeRemoval',
            'scheduler.add($_add1)',
          ]);
        });

        test(
          '[Normal] T-WDV-SVP-05: 段階 3 の前で止まった保留は置換後の Tag が予約一覧に既にあるので追加しない',
          () {
            final f = _Fixture(pndScheduled: true)..add();
            expect(f.log, isNot(contains('scheduler.add($_pnd)')));
            // The replacing toast stays scheduled, exactly once.
            expect(
              f.scheduler.list('kallr').where((t) => t.tag == _pnd),
              hasLength(1),
            );
          },
        );

        test('[Normal] T-WDV-SVP-06: 段階 3 の前で止まった保留は置換前の予約を OS から削除する', () {
          final f = _Fixture(pndScheduled: true)..add();
          expect(f.log, contains('scheduler.remove($_old)'));
          // The superseded toast is gone from the OS schedule.
          expect(
            f.scheduler.list('kallr').map((t) => t.tag),
            isNot(contains(_old)),
          );
        });

        test('[Normal] T-WDV-SVP-07: 段階 3 の前で止まった保留は完了して残らない', () {
          final f = _Fixture(pndScheduled: true)..add();
          expect(f.table.pendingRemovals(), isEmpty);
          // The replacing record is now the current one.
          expect(f.table.get('b1', 'a1')?.tag, _pnd);
        });

        test(
          '[Normal] T-WDV-SVP-08: 段階 4 の前で止まった保留は置換前の予約が既に無くても例外なく add の記録を返す',
          () {
            final f = _Fixture(pndScheduled: true, oldScheduled: false);
            expect(f.add, returnsNormally);
            // The superseded toast is still asked to be removed, though the OS reports it gone.
            expect(f.log, contains('scheduler.remove($_old)'));
            expect(f.table.get('b2', 'a2')?.tag, _add1);
          },
        );

        test('[Normal] T-WDV-SVP-09: 段階 4 の前で止まった保留は完了して残らない', () {
          final f = _Fixture(pndScheduled: true, oldScheduled: false)..add();
          expect(f.log, contains('table.completeRemoval'));
          expect(f.table.pendingRemovals(), isEmpty);
        });
      });
    });
  });
}
