// src: lib/schedule/__tests__/unit/scheduling_service_list.unit.spec.dart
// @(#) : unit tests for SchedulingService.list (merged view of table and scheduler)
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
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// helpers
import '../fakes.dart';
import '../fixtures.dart';

// internal helpers

// constants

/// Tag of the record `OK` that has a toast in the scheduler.
const String _ok = oldTag;

/// Tag of the record `STL` whose toast is gone from the scheduler.
const String _stl = '20261122091000-a1b2c3d4-0123456789abcdef';

/// Tag of a toast that the table does not know at all (`ORP`).
const String _orp = '20261122092000-a1b2c3d4-0123456789abcdef';

/// Tag of an unknown toast that sorts first by Tag.
const String _orpAa = 'AA000000000000-a1b2c3d4-0123456789abcdef';

/// Tag of an unknown toast that sorts last by Tag.
const String _orpZz = 'ZZ000000000000-a1b2c3d4-0123456789abcdef';

/// Notification time shared by every record and toast.
final DateTime _at = notifyAt;

/// The table records and scheduled toasts of each state, and the expected entries (T-WDV-SVL-01).
final _states = [
  (
    branch: '01',
    label: '同じ Tag の予約がある record は ok で record と toast を持つ',
    records: [_record('a1', _ok)],
    toasts: [toastOf(_ok, _at)],
    expected: [(EntryState.ok, _record('a1', _ok), toastOf(_ok, _at))],
  ),
  (
    branch: '02',
    label: '予約が無い record は stale で toast を持たない',
    records: [_record('a1', _stl)],
    toasts: <ScheduledToast>[],
    expected: [(EntryState.stale, _record('a1', _stl), null)],
  ),
  // The orphan rule itself; the scenario after a failed add is tested with add.
  (
    branch: '03',
    label: '対応表に無い予約は orphan で record を持たない',
    records: <MappingRecord>[],
    toasts: [toastOf(_orp, _at)],
    expected: [(EntryState.orphan, null, toastOf(_orp, _at))],
  ),
];

/// Entry order: records by (batchId, alarmId), then orphans by Tag (T-WDV-SVL-06).
///
/// Records and toasts are put in an order other than the expected one. Each
/// expected entry is (state, `batchId/alarmId` of the record or Tag of the orphan).
final _orders = [
  (
    branch: '01',
    kind: 'Normal',
    label: 'record は alarmId の順に並ぶ',
    records: [_record('a2', _ok), _record('a1', _stl)],
    toasts: [_ok, _stl],
    expected: [(EntryState.ok, 'b1/a1'), (EntryState.ok, 'b1/a2')],
  ),
  (
    branch: '02',
    kind: 'Normal',
    label: 'record は batchId を優先して並ぶ',
    records: [
      _record('a1', _ok, batchId: 'b2'),
      _record('a2', _stl),
    ],
    toasts: <String>[],
    expected: [(EntryState.stale, 'b1/a2'), (EntryState.stale, 'b2/a1')],
  ),
  (
    branch: '03',
    kind: 'Normal',
    label: 'orphan は record の後に Tag 順で並ぶ',
    records: [_record('a1', _ok)],
    toasts: [_orpZz, _orpAa, _ok],
    expected: [
      (EntryState.ok, 'b1/a1'),
      (EntryState.orphan, _orpAa),
      (EntryState.orphan, _orpZz),
    ],
  ),
  (
    branch: '04',
    kind: 'Edge',
    label: 'ok / stale / orphan が混在すると record 順の後に orphan が続く',
    records: [_record('a1', _ok), _record('a2', _stl)],
    toasts: [_orp, _ok],
    expected: [
      (EntryState.ok, 'b1/a1'),
      (EntryState.stale, 'b1/a2'),
      (EntryState.orphan, _orp),
    ],
  ),
  // Ids are compared as strings, not as numbers or ignoring case.
  (
    branch: '05',
    kind: 'Edge',
    label: 'ID は文字列順で、大文字が先、a10 が a2 より前になる',
    records: [_record('a2', _ok), _record('a10', _stl), _record('B', _orp)],
    toasts: <String>[],
    expected: [
      (EntryState.stale, 'b1/B'),
      (EntryState.stale, 'b1/a10'),
      (EntryState.stale, 'b1/a2'),
    ],
  ),
];

// functions

/// Builds the record for [alarmId] under [batchId] with [tag].
MappingRecord _record(String alarmId, String tag, {String batchId = 'b1'}) =>
    recordOf(
      batchId: batchId,
      alarmId: alarmId,
      tag: tag,
      at: _at,
      title: 't-$alarmId',
    );

/// Reduces [entries] to (state, record, toast) tuples, since ScheduleEntry has no value equality.
List<(EntryState, MappingRecord?, ScheduledToast?)> _summary(
  List<ScheduleEntry> entries,
) => [for (final e in entries) (e.state, e.record, e.toast)];

/// Fixture whose table holds [records] and whose scheduler holds [toasts].
ServiceFixture _fixture({
  List<MappingRecord> records = const [],
  List<ScheduledToast> toasts = const [],
}) {
  final f = ServiceFixture();
  records.forEach(f.table.put);
  toasts.forEach(f.scheduler.seed);
  f.log.clear();
  return f;
}

/// Fixture whose replacement of `OK` by `PND` for b1/a1 stopped before stage 3
/// (or, without [pndScheduled], before stage 2).
ServiceFixture _replacing({required bool pndScheduled}) => ServiceFixture()
  ..store(_record('a1', _ok))
  ..queueReplacement(_record('a1', pndTag), scheduled: pndScheduled);

/// Tests for SchedulingService.list.
void main() {
  /// Merges the table records and the scheduler toasts into ok / stale / orphan entries.
  group('T-WDV-SVL: SchedulingService.list', () {
    group('Given: one record or toast', () {
      group('When: list() is called', () {
        group('Then: its state follows where it is', () {
          for (final c in _states) {
            test('[Normal] T-WDV-SVL-01-${c.branch}: ${c.label}', () {
              final f = _fixture(records: c.records, toasts: c.toasts);

              expect(_summary(f.service.list()), c.expected);
            });
          }
        });
      });
    });

    group('Given: 予約の時刻が record の時刻と違う', () {
      group('When: list() を呼ぶ', () {
        group('Then: Tag の一致だけで判定する', () {
          test('[Edge] T-WDV-SVL-02: Tag が一致すれば at が違っても ok になる', () {
            final toast = toastOf(_ok, DateTime.utc(2027));
            final f = _fixture(records: [_record('a1', _ok)], toasts: [toast]);

            expect(_summary(f.service.list()), [
              (EntryState.ok, _record('a1', _ok), toast),
            ]);
          });
        });
      });
    });

    /// A replacement stopped before stage 3 leaves the superseded toast awaiting removal.
    group('Given: a replacement stopped before stage 3', () {
      group('When: list() is called', () {
        group(
          'Then: only the pending record is listed and nothing changes',
          () {
            test(
              '[Edge] T-WDV-SVL-03: 置換途中の旧予約は一覧に出ず、新 (pending) record 側だけが出る',
              () {
                final f = _replacing(pndScheduled: true);

                expect(_summary(f.service.list()), [
                  (EntryState.ok, _record('a1', pndTag), toastOf(pndTag, _at)),
                ]);
                expect(f.log.where(writeCalls.contains), isEmpty);
              },
            );
          },
        );
      });
    });

    group('Given: a replacement stopped before stage 2', () {
      group('When: list() is called', () {
        group('Then: the pending record is stale and OLD is not listed', () {
          test(
            '[Edge] T-WDV-SVL-04: 旧予約だけが残る置換途中は pending record が stale になる',
            () {
              final f = _replacing(pndScheduled: false);

              expect(_summary(f.service.list()), [
                (EntryState.stale, _record('a1', pndTag), null),
              ]);
              expect(f.log.where(writeCalls.contains), isEmpty);
            },
          );
        });
      });
    });

    group('Given: 対応表も予約も空', () {
      group('When: list() を呼ぶ', () {
        group('Then: 空を返す', () {
          test('[Edge] T-WDV-SVL-05: 対応表も予約も空なら空リストを返す', () {
            expect(ServiceFixture().service.list(), isEmpty);
          });
        });
      });
    });

    group('Given: 対応表の項目と予約が (batchId, alarmId) 順でない順に入っている', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-04] - record 順、続けて orphan の Tag 順に並ぶ', () {
          for (final c in _orders) {
            test('[${c.kind}] T-WDV-SVL-06-${c.branch}: ${c.label}', () {
              final f = _fixture(
                records: c.records,
                toasts: [for (final tag in c.toasts) toastOf(tag, _at)],
              );

              expect(
                f.service.list().map((e) {
                  final r = e.record;
                  return (
                    e.state,
                    r == null ? e.toast!.tag : '${r.batchId}/${r.alarmId}',
                  );
                }),
                c.expected,
              );
            });
          }
        });
      });
    });

    group('Given: scheduler.list が ScheduleException を投げる', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-05] - ScheduleException がそのまま伝わる', () {
          test('[Error] T-WDV-SVL-07: 予約一覧の取得失敗は ScheduleException になる', () {
            final f = ServiceFixture()
              ..scheduler.failNext(ToastOp.list, Hresult.invalidArgument);

            expect(f.service.list, throwsHresult(Hresult.invalidArgument));
          });
        });
      });
    });

    group('Given: table.all が StorageException を投げる', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-06] - StorageException がそのまま伝わる', () {
          test('[Error] T-WDV-SVL-08: 対応表の全件取得失敗は StorageException になる', () {
            const error = StorageException('read failed');
            final f = ServiceFixture()..table.failNextAll(error);

            expect(f.service.list, throwsA(same(error)));
          });
        });
      });
    });

    group('Given: 通常の状態', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-08] - Group を kallr に固定して予約一覧を取得する', () {
          test('[Edge] T-WDV-SVL-09: 予約一覧は Group kallr だけを取得する', () {
            final f = ServiceFixture();
            f.service.list();

            expect(f.scheduler.listedGroups, ['kallr']);
          });
        });
      });
    });

    group('Given: 予約一覧にだけ OLD の予約がある', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-09] - OS の予約と対応表を変更しない', () {
          test('[Edge] T-WDV-SVL-10: OS の予約を追加も削除もしない', () {
            final f = _fixture(toasts: [toastOf(_orp, _at)]);
            f.service.list();

            expect(f.log.where(schedulerWrites.contains), isEmpty);
            expect(f.scheduler.list('kallr'), [toastOf(_orp, _at)]);
          });

          test('[Edge] T-WDV-SVL-11: 対応表を書き換えない', () {
            final f = _fixture(toasts: [toastOf(_orp, _at)]);
            f.service.list();

            expect(f.log.where(tableWrites.contains), isEmpty);
          });
        });
      });
    });

    group('Given: env.check が ok でない結果を返す', () {
      group('When: list() を呼ぶ', () {
        group('Then: [T-16-10] - 通知可否の確認を呼ばず完了する', () {
          test('[Edge] T-WDV-SVL-12: env.check を呼ばず例外を投げない', () {
            final f = ServiceFixture(availability: unavailable);

            expect(f.service.list, returnsNormally);
            expect(f.log, isNot(contains('env.check')));
          });
        });
      });
    });
  });
}
