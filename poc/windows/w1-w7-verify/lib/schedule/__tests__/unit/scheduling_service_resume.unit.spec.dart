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
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/scheduling_service.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers
import '../fakes.dart';

/// Tag of the superseded toast `OLD`, still scheduled in the state P2.
const String _old = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Tag of the replacing record `PND`, not yet scheduled in the state P2.
const String _pnd = '20261122093000-a1b2c3d4-0123456789abcdef';

/// Notification time of `OLD` (local time, like the fixture clock).
final DateTime _oldAt = DateTime(2026, 11, 22, 11).toUtc();

/// Notification time of `PND` (local time, like the fixture clock).
final DateTime _pndAt = DateTime(2026, 11, 22, 13).toUtc();

/// Tag of the superseded toast `OLD3` of the second pending replacement (b3/a3).
const String _old3 = '20261122090100-a1b2c3d4-0123456789abcdef';

/// Tag of the replacing record `PND3` of the second pending replacement (b3/a3).
const String _pnd3 = '20261122093100-a1b2c3d4-0123456789abcdef';

/// Tag the requested add allocates (`ADD1`).
const String _add1 = '20261122100000-a1b2c3d4-0123456789abcdef';

/// Notification time `A1` of the requested add (local time, like the fixture clock).
final DateTime _a1 = DateTime(2026, 11, 22, 12).toUtc();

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
final MappingRecord _pndRecord = _pndRecordAt(_pndAt);

/// Returns the pending record that replaces [_oldRecord], to be notified at [at].
MappingRecord _pndRecordAt(DateTime at) => MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: _pnd,
  at: at.toUtc(),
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
  ///
  /// [pndAt] is the notification time of the pending record (default [_pndAt]).
  _Fixture({
    bool pndScheduled = false,
    bool oldScheduled = true,
    DateTime? pndAt,
  }) {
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
    table.replace(pndAt == null ? _pndRecord : _pndRecordAt(pndAt));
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

  /// Queues a second replacement, of b3/a3 (`OLD3` by `PND3`), behind the one of
  /// b1/a1, also in the state P2. Clears the log of this setup.
  void seedSecondPending() {
    MappingRecord b3(String tag) => MappingRecord(
      batchId: 'b3',
      alarmId: 'a3',
      tag: tag,
      at: _pndAt.toUtc(),
      title: 't3',
      registeredAt: DateTime(2026, 11, 22, 9, 31),
    );
    table.put(b3(_old3));
    table.replace(b3(_pnd3));
    scheduler.seed(ScheduledToast(tag: _old3, group: 'kallr', at: _oldAt));
    log.clear();
  }

  /// Adds the notification of another key (b2/a2) and returns its record.
  MappingRecord add() => service.add(
    batchId: 'b2',
    alarmId: 'a2',
    at: _a1,
    title: 't1',
    aumid: 'Kallr.Test',
  );

  /// Cancels the notification of b1/a1, the key of the pending replacement.
  void cancel() => service.cancel(batchId: 'b1', alarmId: 'a1');

  /// Registers the unscheduled records of the table again and returns the report.
  ReRegisterReport reRegisterAll() =>
      service.reRegisterAll(aumid: 'Kallr.Test');
}

/// Tells whether [call], a log entry, belongs to the order of the resume and the
/// requested operation: a Tag-carrying addition or removal, the completion of a
/// removal, or the removal of a table record.
///
/// Returns false for every other entry, including the entries without a Tag.
bool _isOrderedCall(String call) =>
    call.startsWith('scheduler.add(') ||
    call.startsWith('scheduler.remove(') ||
    call == 'table.completeRemoval' ||
    call == 'table.remove';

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

        group('Then: [T-14-04] - 保留があるキーを cancel する', () {
          /// State P3, after the cancel of b1/a1.
          _Fixture cancelled() => _Fixture(pndScheduled: true)..cancel();

          test('[Normal] T-WDV-SVP-32: 保留があるキーを cancel すると置換前後の予約が両方消える', () {
            final f = cancelled();
            expect(f.scheduler.list('kallr'), isEmpty);
          });

          test('[Normal] T-WDV-SVP-33: 保留があるキーを cancel すると対応表の項目も保留も残らない', () {
            final f = cancelled();
            expect(f.table.get('b1', 'a1'), isNull);
            expect(f.table.pendingRemovals(), isEmpty);
            // The cascade drops the queue entry, but not an unfinished superseded row.
            expect(f.table.tags(), isEmpty);
          });

          test('[Normal] T-WDV-SVP-34: cancel は保留の処理の後に予約を削除してから行を削除する', () {
            final f = cancelled();
            expect(f.log.where(_isOrderedCall), [
              'scheduler.remove($_old)',
              'table.completeRemoval',
              'scheduler.remove($_pnd)',
              'table.remove',
            ]);
          });
        });

        group('Then: [T-14-05] - 保留があるときに再登録する', () {
          /// State P3, after a re-register-all.
          _Fixture reRegistered() =>
              _Fixture(pndScheduled: true)..reRegisterAll();

          test('[Normal] T-WDV-SVP-35: 再登録は置換前の予約を OS から削除する', () {
            final f = reRegistered();
            expect(f.log, contains('scheduler.remove($_old)'));
          });

          test('[Normal] T-WDV-SVP-36: 再登録は保留を完了して残さない', () {
            final f = reRegistered();
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Normal] T-WDV-SVP-39: 再登録は保留を再開してから予約一覧を読み二重に追加しない', () {
            final f = _Fixture();
            final report = f.reRegisterAll();
            expect(
              f.scheduler.list('kallr').where((t) => t.tag == _pnd),
              hasLength(1),
            );
            expect(report.alreadyPresent.map((r) => r.tag), [_pnd]);
            expect(report.registered, isEmpty);
          });

          test('[Normal] T-WDV-SVP-40: 再登録は置換後の予約を削除せず予約済みのまま残す', () {
            final f = _Fixture(pndScheduled: true);
            final report = f.reRegisterAll();
            expect(f.scheduler.list('kallr').map((t) => t.tag), [_pnd]);
            expect(report.alreadyPresent.map((r) => r.tag), [_pnd]);
          });
        });
      });

      /// Failures while a pending replacement is resumed.
      group('When: 異常系', () {
        group('Then: [T-14-06] - 再開が OS に拒否されたら置換前へ戻す', () {
          /// State P2 where the OS rejects the addition of `PND` once.
          _Fixture rejected() =>
              _Fixture()..scheduler.failAddOf(_pnd, Hresult.invalidArgument);

          test('[Error] T-WDV-SVP-10: 再開の追加を OS が拒否したら置換前の行が現行に戻る', () {
            final f = rejected();
            f.add();
            expect(f.table.get('b1', 'a1')?.tag, _old);
          });

          test('[Error] T-WDV-SVP-11: 再開の追加を OS が拒否したら置換を取り消して保留を残さない', () {
            final f = rejected();
            f.add();
            expect(f.log, contains('table.abortReplacement'));
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Error] T-WDV-SVP-12: 拒否された置換後の予約は予約一覧に無く置換前の予約が残る', () {
            final f = rejected();
            f.add();
            final tags = f.scheduler.list('kallr').map((t) => t.tag);
            expect(tags, isNot(contains(_pnd)));
            expect(tags, contains(_old));
          });

          test('[Error] T-WDV-SVP-13: 再開の追加を OS が拒否しても add は例外を投げない', () {
            final f = rejected();
            expect(f.add, returnsNormally);
          });
        });

        group('Then: [T-14-07] - 置換前の予約の削除の失敗はそのまま伝える', () {
          /// State P3 where the next removal fails.
          _Fixture removalFails() =>
              _Fixture(pndScheduled: true)
                ..scheduler.failNext(ToastOp.remove, Hresult.invalidArgument);

          test(
            '[Error] T-WDV-SVP-14: 再開の削除の失敗は ScheduleException をそのまま伝える',
            () {
              final f = removalFails();
              expect(f.add, throwsA(isA<ScheduleException>()));
            },
          );

          test('[Error] T-WDV-SVP-15: 再開の削除が失敗したら保留が残る', () {
            final f = removalFails();
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.table.pendingRemovals(), hasLength(1));
          });

          test('[Error] T-WDV-SVP-16: 再開の削除が失敗したら要求された追加に進まない', () {
            final f = removalFails();
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.log, isNot(contains('scheduler.add($_add1)')));
          });
        });

        group('Then: [T-14-08] - DB の完了の失敗はそのまま伝える', () {
          /// State P4 where the next completion of a removal fails.
          _Fixture completionFails() =>
              _Fixture(pndScheduled: true, oldScheduled: false)
                ..table.failNextCompleteRemoval(
                  const StorageException('completion failed'),
                );

          test('[Error] T-WDV-SVP-17: 再開の完了の失敗は StorageException をそのまま伝える', () {
            final f = completionFails();
            expect(f.add, throwsA(isA<StorageException>()));
          });

          test('[Error] T-WDV-SVP-18: 再開の完了が失敗したら保留が残る', () {
            final f = completionFails();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.table.pendingRemovals(), hasLength(1));
          });
        });
      });

      /// Due times, the same key, and several pending replacements.
      group('When: エッジケース', () {
        group('Then: [T-14-09] - 通知時刻が過ぎた置換後の予約は追加せずに置換を完了する', () {
          /// State P2 with `PND` due 1 second before now, after the add of b2/a2.
          _Fixture addedPast() =>
              _Fixture(pndAt: DateTime(2026, 11, 22, 9, 59, 59))..add();

          test('[Edge] T-WDV-SVP-19: 通知時刻が now の 1 秒前の置換後の予約は追加しない', () {
            final f = addedPast();
            expect(f.log, isNot(contains('scheduler.add($_pnd)')));
          });

          test('[Edge] T-WDV-SVP-20: 通知時刻が過ぎた保留でも置換前の予約は削除する', () {
            final f = addedPast();
            expect(f.log, contains('scheduler.remove($_old)'));
          });

          test('[Edge] T-WDV-SVP-21: 通知時刻が過ぎた保留は置換前の行へ戻さず置換後の行を現行にする', () {
            final f = addedPast();
            expect(f.log, isNot(contains('table.abortReplacement')));
            expect(f.table.get('b1', 'a1')?.tag, _pnd);
          });

          test('[Edge] T-WDV-SVP-22: 通知時刻が過ぎた保留は完了して残らない', () {
            final f = addedPast();
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });

        group('Then: [T-14-10] - 通知時刻が now と同じ置換後の予約は過去として扱う', () {
          /// State P2 with `PND` due exactly now, after the add of b2/a2.
          _Fixture addedAtNow() =>
              _Fixture(pndAt: DateTime(2026, 11, 22, 10))..add();

          test('[Edge] T-WDV-SVP-23: 通知時刻が now と同じ置換後の予約は追加しない', () {
            final f = addedAtNow();
            expect(f.log, isNot(contains('scheduler.add($_pnd)')));
          });

          test('[Edge] T-WDV-SVP-24: 通知時刻が now と同じ保留は完了して残らない', () {
            final f = addedAtNow();
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });

        group('Then: [T-14-11] - 通知時刻が now より後の置換後の予約は追加する', () {
          test('[Edge] T-WDV-SVP-25: 通知時刻が now の 1 秒後の置換後の予約は 1 回だけ追加する', () {
            final f = _Fixture(pndAt: DateTime(2026, 11, 22, 10, 0, 1))..add();
            expect(
              f.log.where((c) => c == 'scheduler.add($_pnd)'),
              hasLength(1),
            );
          });
        });

        group('Then: [T-14-12] - 保留を終えてから同じキーを置換する', () {
          /// State P3, after an add of the key b1/a1 that has the pending replacement.
          _Fixture addedSameKey() {
            final f = _Fixture(pndScheduled: true);
            f.service.add(
              batchId: 'b1',
              alarmId: 'a1',
              at: _a1,
              title: 't2',
              aumid: 'Kallr.Test',
            );
            return f;
          }

          test('[Edge] T-WDV-SVP-26: 保留があるキーと同じキーで add すると予約は新しい 1 件になる', () {
            final f = addedSameKey();
            expect(f.scheduler.list('kallr').map((t) => t.tag), [_add1]);
          });

          test('[Edge] T-WDV-SVP-27: 保留があるキーと同じキーで add すると保留が残らない', () {
            final f = addedSameKey();
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });

        group('Then: [T-14-14] - 複数の保留を 1 行ずつ順に終える', () {
          /// Two replacements pending in the state P2, after the add of b2/a2.
          _Fixture addedWithTwoPending() => _Fixture()
            ..seedSecondPending()
            ..add();

          test('[Edge] T-WDV-SVP-28: 保留が 2 件なら置換後の予約を 2 件とも追加する', () {
            final f = addedWithTwoPending();
            final tags = f.scheduler.list('kallr').map((t) => t.tag);
            expect(tags, containsAll([_pnd, _pnd3]));
          });

          test('[Edge] T-WDV-SVP-29: 保留が 2 件なら置換前の予約を 2 件とも削除する', () {
            final f = addedWithTwoPending();
            final tags = f.scheduler.list('kallr').map((t) => t.tag);
            expect(tags, isNot(contains(_old)));
            expect(tags, isNot(contains(_old3)));
          });

          test('[Edge] T-WDV-SVP-30: 保留が 2 件なら 2 件とも完了して残らない', () {
            final f = addedWithTwoPending();
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Edge] T-WDV-SVP-31: 保留は 1 行ずつ順に終えてから要求された追加に進む', () {
            final f = addedWithTwoPending();
            expect(f.log.where(_isOrderedCall), [
              'scheduler.add($_pnd)',
              'scheduler.remove($_old)',
              'table.completeRemoval',
              'scheduler.add($_pnd3)',
              'scheduler.remove($_old3)',
              'table.completeRemoval',
              'scheduler.add($_add1)',
            ]);
          });
        });

        group('Then: [T-14-13] - cancel の再開が OS に拒否されたら置換前を削除する', () {
          /// State P2 where the OS rejects the addition of `PND` once, after the
          /// cancel of b1/a1.
          _Fixture cancelled() => _Fixture()
            ..scheduler.failAddOf(_pnd, Hresult.invalidArgument)
            ..cancel();

          test(
            '[Edge] T-WDV-SVP-37: 再開が拒否された cancel は読み直した置換前の Tag の予約を削除する',
            () {
              final f = cancelled();
              expect(f.log, contains('scheduler.remove($_old)'));
              expect(f.log, isNot(contains('scheduler.remove($_pnd)')));
            },
          );

          test('[Edge] T-WDV-SVP-38: 再開が拒否された cancel は対応表の項目を削除する', () {
            final f = cancelled();
            expect(f.table.get('b1', 'a1'), isNull);
          });
        });
      });
    });
  });
}
