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
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';

// helpers
import '../fakes.dart';
import '../fixtures.dart';

// internal helpers

// constants

/// Notification time of `R`, later than the clock of the fixture.
final DateTime _a1 = DateTime(2026, 11, 22, 12);

/// The record `R` that the table holds unless a case uses another one.
final MappingRecord _r = _recordAt(_a1);

/// Unscheduled records whose time has come: skipped past (T-WDV-SVG-06 to 08).
final _dueTimes = [
  (branch: '01', kind: 'Normal', label: '1 時間前', at: DateTime(2026, 11, 22, 9)),
  (branch: '02', kind: 'Edge', label: 'now と同じ', at: fixedNow),
  (
    branch: '03',
    kind: 'Edge',
    label: 'now の 1 秒前',
    at: DateTime(2026, 11, 22, 9, 59, 59),
  ),
];

/// Unscheduled records later than the clock: registered (T-WDV-SVG-01, 02).
final _futureTimes = [
  (branch: '01', kind: 'Normal', label: '2 時間後', at: _a1),
  (
    branch: '02',
    kind: 'Edge',
    label: 'now の 1 秒後',
    at: DateTime(2026, 11, 22, 10, 0, 1),
  ),
];

/// Calls a scheduled record must not cause (T-WDV-SVG-05).
const _schedulerCalls = [
  (branch: '01', call: 'scheduler.add'),
  (branch: '02', call: 'scheduler.remove'),
];

/// Whether the toast of `R` is already scheduled (T-WDV-SVG-03).
const _scheduledStates = [
  (branch: '01', label: '予約が無い', scheduled: false),
  (branch: '02', label: '予約が既にある', scheduled: true),
];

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

/// The lists of the report of the mixed table and their records (T-WDV-SVG-19).
final _mixedLists = [
  (
    branch: '01',
    list: 'registered',
    records: (ReRegisterReport r) => r.registered,
    expected: [_r1, _r5],
  ),
  (
    branch: '02',
    list: 'failed',
    records: (ReRegisterReport r) => [for (final f in r.failed) f.record],
    expected: [_r4],
  ),
  (
    branch: '03',
    list: 'skippedPast',
    records: (ReRegisterReport r) => r.skippedPast,
    expected: [_r2],
  ),
  (
    branch: '04',
    list: 'alreadyPresent',
    records: (ReRegisterReport r) => r.alreadyPresent,
    expected: [_r3],
  ),
];

// functions

/// Builds a record of `OLD` that differs only in its notification time [at].
MappingRecord _recordAt(DateTime at) => recordOf(at: at, title: 't1');

/// Builds the [n]th record of the mixed table; its keys, Tag and title end in [n].
///
/// [n] is a single digit. [at] is the local notification time.
MappingRecord _numberedRecord(int n, DateTime at) => recordOf(
  batchId: 'b$n',
  alarmId: 'a$n',
  tag: '20261122090000-a1b2c3d4-000000000000000$n',
  at: at,
  title: 't$n',
);

/// Builds a fixture whose table holds [record] (default `R`).
///
/// [scheduled] puts its toast into the scheduler. [addFails] makes the next OS
/// addition throw a `ScheduleException`. [availability] is the result of the
/// environment check.
ServiceFixture _fixture({
  MappingRecord? record,
  bool scheduled = false,
  bool addFails = false,
  bool available = true,
}) {
  final f = available
      ? ServiceFixture()
      : ServiceFixture(availability: unavailable);
  if (addFails) f.scheduler.failNext(ToastOp.add, Hresult.invalidArgument);
  return f..store(record ?? _r, scheduled: scheduled);
}

/// Builds a fixture whose table holds R1 to R5 in that order, with an empty log.
///
/// The scheduler holds the toast of R3 only, and the additions of the Tags in
/// [failing] fail with `Hresult.invalidArgument`. Returns the fixture.
ServiceFixture _mixedFixture({List<MappingRecord>? failing}) {
  final f = ServiceFixture();
  [_r1, _r2, _r3, _r4, _r5].forEach(f.table.put);
  f.scheduler.seed(toastOf(_r3.tag, _r3.at));
  for (final r in failing ?? [_r4]) {
    f.scheduler.failAddOf(r.tag, Hresult.invalidArgument);
  }
  f.log.clear();
  return f;
}

/// Tests for SchedulingService.reRegisterAll.
void main() {
  /// Registers again the table records whose toast the scheduler no longer holds, skips
  /// those whose notification time has passed, and reports those the OS rejects as failed.
  group('T-WDV-SVG: SchedulingService.reRegisterAll', () {
    group('Given: a record later than now has no toast', () {
      group('When: reRegisterAll is called', () {
        group('Then: it is registered', () {
          for (final (:branch, :kind, :label, :at) in _futureTimes) {
            test(
              '[$kind] T-WDV-SVG-01-$branch: 通知時刻が$labelの record は registered だけに載る',
              () {
                final report = _fixture(record: _recordAt(at)).reRegisterAll();

                expect(report.registered, [_recordAt(at)]);
                expect(report.failed, isEmpty);
                expect(report.skippedPast, isEmpty);
                expect(report.alreadyPresent, isEmpty);
                expect(report.exitCode, 0);
              },
            );
          }

          for (final (:branch, :kind, :label, :at) in _futureTimes) {
            test(
              '[$kind] T-WDV-SVG-02-$branch: 通知時刻が$labelの record は保存済みの Tag・時刻・title で 1 回だけ追加する',
              () {
                final f = _fixture(record: _recordAt(at));
                f.reRegisterAll();

                expect(f.log.where((c) => c == 'scheduler.add'), hasLength(1));
                expect(f.scheduler.list('kallr'), [
                  toastOf(oldTag, at.toUtc()),
                ]);
                expect(f.scheduler.addedTitles, ['t1']);
              },
            );
          }
        });
      });
    });

    group('Given: the table holds one record', () {
      group('When: reRegisterAll is called', () {
        group('Then: the table is not changed', () {
          for (final (:branch, :label, :scheduled) in _scheduledStates) {
            test(
              '[Normal] T-WDV-SVG-03-$branch: $label record があっても対応表を変えない',
              () {
                final f = _fixture(scheduled: scheduled);
                f.reRegisterAll();

                expect(f.log.where(tableWrites.contains), isEmpty);
                expect(f.table.all(), [_r]);
              },
            );
          }
        });
      });
    });

    group('Given: the record already has a toast', () {
      group('When: reRegisterAll is called', () {
        group('Then: it is reported as already present', () {
          test(
            '[Normal] T-WDV-SVG-04: 予約が既にある record は alreadyPresent だけに載る',
            () {
              final report = _fixture(scheduled: true).reRegisterAll();

              expect(report.alreadyPresent, [_r]);
              expect(report.registered, isEmpty);
              expect(report.failed, isEmpty);
              expect(report.skippedPast, isEmpty);
            },
          );

          for (final (:branch, :call) in _schedulerCalls) {
            test(
              '[Normal] T-WDV-SVG-05-$branch: 予約が既にある record に $call を呼ばない',
              () {
                final f = _fixture(scheduled: true);
                f.reRegisterAll();

                expect(f.log, isNot(contains(call)));
              },
            );
          }
        });
      });
    });

    group('Given: a record that is due has no toast', () {
      group('When: reRegisterAll is called', () {
        group('Then: it is skipped as past', () {
          for (final (:branch, :kind, :label, :at) in _dueTimes) {
            test(
              '[$kind] T-WDV-SVG-06-$branch: 通知時刻が$labelの record は skippedPast だけに載る',
              () {
                final report = _fixture(record: _recordAt(at)).reRegisterAll();

                expect(report.skippedPast, [_recordAt(at)]);
                expect(report.registered, isEmpty);
                expect(report.failed, isEmpty);
                expect(report.alreadyPresent, isEmpty);
              },
            );
          }

          for (final (:branch, :kind, :label, :at) in _dueTimes) {
            test(
              '[$kind] T-WDV-SVG-07-$branch: 通知時刻が$labelの record は OS に追加しない',
              () {
                final f = _fixture(record: _recordAt(at));
                f.reRegisterAll();

                expect(f.log, isNot(contains('scheduler.add')));
              },
            );
          }

          for (final (:branch, :kind, :label, :at) in _dueTimes) {
            test(
              '[$kind] T-WDV-SVG-08-$branch: 通知時刻が$labelの record は失敗にならず exitCode は 0 である',
              () {
                final report = _fixture(record: _recordAt(at)).reRegisterAll();

                expect(report.exitCode, 0);
              },
            );
          }
        });
      });
    });

    group('Given: notifications cannot be shown', () {
      group('When: reRegisterAll is called', () {
        group('Then: it is rejected before any side effect', () {
          test(
            '[Error] T-WDV-SVG-09: 通知できないと確認の結果を持つ UnavailableException を投げる',
            () {
              final f = _fixture(available: false);

              expect(
                f.reRegisterAll,
                throwsA(
                  isA<UnavailableException>().having(
                    (e) => e.availability,
                    'availability',
                    same(unavailable),
                  ),
                ),
              );
            },
          );

          test('[Error] T-WDV-SVG-10: 通知できないと確認のほかに何も呼ばない', () {
            final f = _fixture(available: false);

            expect(f.reRegisterAll, throwsA(isA<UnavailableException>()));
            expect(f.log, ['env.check']);
          });
        });
      });
    });

    group('Given: the OS rejects the addition', () {
      group('When: reRegisterAll is called', () {
        group('Then: the record is reported as failed', () {
          test(
            '[Error] T-WDV-SVG-11: 追加が OS のエラーで失敗した record は理由とともに failed に載る',
            () {
              final report = _fixture(addFails: true).reRegisterAll();

              expect(report.failed, [
                (record: _r, reason: 'ScheduleException: 0x80070057'),
              ]);
            },
          );

          test('[Error] T-WDV-SVG-12: 追加が OS のエラーで失敗すると exitCode は 2 である', () {
            expect(_fixture(addFails: true).reRegisterAll().exitCode, 2);
          });

          test(
            '[Error] T-WDV-SVG-13: 追加が OS のエラーで失敗した record は registered に載らない',
            () {
              final report = _fixture(addFails: true).reRegisterAll();

              expect(report.registered, isEmpty);
            },
          );

          test('[Error] T-WDV-SVG-14: 追加が OS のエラーで失敗しても対応表を変えない', () {
            final f = _fixture(addFails: true);
            f.reRegisterAll();

            expect(f.log.where(tableWrites.contains), isEmpty);
            expect(f.table.all(), [_r]);
          });
        });
      });
    });

    group('Given: the OS rejects every addition', () {
      group('When: reRegisterAll is called', () {
        group(
          'Then: every record that was to be added is reported as failed',
          () {
            test('[Error] T-WDV-SVG-15: 全件失敗なら registered は空で failed に全件載り exitCode は 2 である', () {
              final report = _mixedFixture(failing: [_r1, _r4, _r5])
                  .reRegisterAll();

              expect(report.registered, isEmpty);
              expect(report.failed.map((f) => f.record), [_r1, _r4, _r5]);
              expect(report.exitCode, 2);
            });
          },
        );
      });
    });

    group('Given: a collaborator fails with another error', () {
      group('When: reRegisterAll is called', () {
        group('Then: the error is passed on', () {
          test(
            '[Error] T-WDV-SVG-16: 追加の StateError はそのまま伝え、後続の record を追加しない',
            () {
              final error = StateError('bug');
              final f = _mixedFixture()
                ..scheduler.failNextWith(ToastOp.add, error);

              expect(f.reRegisterAll, throwsA(same(error)));
              expect(f.scheduler.addedTitles, ['t1']);
            },
          );

          test(
            '[Error] T-WDV-SVG-17: 予約一覧の取得の失敗は ScheduleException のまま伝え、追加しない',
            () {
              final f = _fixture()
                ..scheduler.failNext(ToastOp.list, Hresult.invalidArgument);

              expect(f.reRegisterAll, throwsHresult(Hresult.invalidArgument));
              expect(f.log, isNot(contains('scheduler.add')));
            },
          );

          test(
            '[Error] T-WDV-SVG-18: 対応表の全件取得の失敗は StorageException のまま伝え、追加しない',
            () {
              const error = StorageException('read failed');
              final f = _fixture()..table.failNextAll(error);

              expect(f.reRegisterAll, throwsA(same(error)));
              expect(f.log, isNot(contains('scheduler.add')));
            },
          );
        });
      });
    });

    group('Given: a table that mixes every kind of record', () {
      group('When: reRegisterAll is called', () {
        group('Then: each record is in the list of its kind', () {
          for (final c in _mixedLists) {
            test(
              '[Edge] T-WDV-SVG-19-${c.branch}: 混在する対応表の ${c.list} は ${c.expected.map((r) => r.alarmId).join(', ')} だけである',
              () {
                final report = _mixedFixture().reRegisterAll();

                expect(c.records(report), c.expected);
              },
            );
          }

          test('[Edge] T-WDV-SVG-20: 混在する対応表でも失敗が 1 件あれば exitCode は 2 である', () {
            expect(_mixedFixture().reRegisterAll().exitCode, 2);
          });

          test(
            '[Edge] T-WDV-SVG-21: 混在する対応表では失敗した record の後も対応表の順に OS に追加する',
            () {
              final f = _mixedFixture();
              f.reRegisterAll();

              expect(f.scheduler.addedTitles, ['t1', 't4', 't5']);
            },
          );
        });
      });
    });

    group('Given: the table is empty', () {
      group('When: reRegisterAll is called', () {
        group('Then: the report is empty', () {
          test(
            '[Edge] T-WDV-SVG-22: 対応表が空なら 4 つの一覧はすべて空で exitCode は 0 である',
            () {
              final report = ServiceFixture().reRegisterAll();

              expect(report.registered, isEmpty);
              expect(report.failed, isEmpty);
              expect(report.skippedPast, isEmpty);
              expect(report.alreadyPresent, isEmpty);
              expect(report.exitCode, 0);
            },
          );
        });
      });
    });
  });
}
