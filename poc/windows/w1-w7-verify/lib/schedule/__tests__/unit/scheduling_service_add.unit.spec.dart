// src: lib/schedule/__tests__/unit/scheduling_service_add.unit.spec.dart
// @(#) : unit tests for SchedulingService.add (new registration)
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
import 'package:w1_w7_verify/tag/tag_allocator.dart';

// helpers
import '../fakes.dart';
import '../fixtures.dart';

// internal helpers

// constants

/// Notification time given as a local DateTime (isUtc == false).
final DateTime _localAt = DateTime(2026, 11, 22, 12);

/// Titles that are passed on unchanged (T-WDV-SVA-09 to 11).
///
/// The title is not validated or normalized: an empty and a padded one are kept as they are.
const _titles = [
  (branch: '01', kind: 'Normal', label: 'CJK', title: '会議の開始'),
  // CJK, a space, a non-BMP emoji (surrogate pair) and accented Latin.
  (branch: '02', kind: 'Edge', label: 'emoji', title: '会議 🔔 Ünï'),
  (branch: '03', kind: 'Edge', label: 'empty', title: ''),
  (branch: '04', kind: 'Edge', label: 'padded', title: '  会議  '),
];

/// Notification times that are not later than now; add does not check them (T-WDV-SVA-08).
final _notFutureTimes = [
  (branch: '01', label: 'past', at: DateTime(2026, 11, 22, 9)),
  (branch: '02', label: 'equal to now', at: fixedNow),
];

/// OS rejections of a new registration (T-WDV-SVA-21, 22).
final _rejections = [
  // The OS rejects a past `at` (SCH-E-04, SCH-DD-05).
  (
    branch: '01',
    label: 'a past at (0x80070057)',
    hresult: Hresult.invalidArgument,
    at: DateTime(2026, 11, 22, 9),
  ),
  // The OS rejects a registration over its toast limit (SCH-E-16).
  (
    branch: '02',
    label: 'the toast limit (0x80070718)',
    hresult: Hresult.tooManyToasts,
    at: notifyAt,
  ),
];

// functions

/// Fixture whose table holds `OLD` for b1/a1 while its toast already fired
/// and left the scheduler.
ServiceFixture _firedFixture() => ServiceFixture()
  ..store(
    recordOf(at: DateTime.parse('2026-11-22T11:00:00+09:00')),
    scheduled: false,
  );

/// Fixture whose table holds [add1Tag] under b9/a9, so every Tag the fixed random
/// source allocates for b1/a1 is a duplicate (table only).
///
/// [random] replaces the fixed random source.
ServiceFixture _duplicateTagFixture({SequenceRandom? random}) =>
    ServiceFixture(random: random)..store(
      recordOf(
        batchId: 'b9',
        alarmId: 'a9',
        tag: add1Tag,
        at: notifyAt,
        title: 't9',
        registeredAt: fixedNow,
      ),
      scheduled: false,
    );

/// The record add returns for b1/a1 with [title].
MappingRecord _added({String title = 't1'}) =>
    recordOf(tag: add1Tag, at: notifyAt, title: title, registeredAt: fixedNow);

/// Tests for SchedulingService.add of a key that has no scheduled toast.
void main() {
  /// Registration of a new key: the OS first, then the table.
  group('T-WDV-SVA: SchedulingService.add (new registration)', () {
    group('Given: the key is not registered', () {
      group('When: add is called', () {
        group('Then: the toast is registered and recorded', () {
          test('[Normal] T-WDV-SVA-01: 新しい MappingRecord を返す', () {
            expect(ServiceFixture().add(), _added());
          });

          test('[Normal] T-WDV-SVA-02: 予約一覧に新しい Tag の予約がちょうど 1 件できる', () {
            final f = ServiceFixture()..add();
            expect(f.scheduler.list('kallr'), [toastOf(add1Tag, notifyAt)]);
          });

          test('[Normal] T-WDV-SVA-03: 対応表に add の返り値と同じ内容が記録される', () {
            final f = ServiceFixture();
            final record = f.add();
            expect(f.table.get('b1', 'a1'), record);
          });

          test('[Normal] T-WDV-SVA-04: 予約の追加は対応表の更新より先に行う', () {
            final f = ServiceFixture()..add();
            expect(f.log.where(writeCalls.contains), [
              'scheduler.add',
              'table.put',
            ]);
          });

          test('[Normal] T-WDV-SVA-05: 通知可否の確認に aumid を渡し、1 回だけ呼ぶ', () {
            final f = ServiceFixture()..add();
            expect(f.env.checked, [kAumid]);
          });
        });
      });

      group('When: add is called with a local at', () {
        group(
          'Then: the record holds UTC and the OS gets the value as passed',
          () {
            test('[Normal] T-WDV-SVA-06: 返り値の at は同じ時刻の UTC になる', () {
              final record = ServiceFixture().add(at: _localAt);
              expect(record.at, _localAt.toUtc());
            });

            test('[Normal] T-WDV-SVA-07: OS の追加には渡した at をそのまま渡す', () {
              final f = ServiceFixture()..add(at: _localAt);
              expect(f.scheduler.list('kallr').single.at, _localAt);
            });
          },
        );
      });

      group('When: add is called with an at that is not later than now', () {
        group('Then: the service does not check it and the OS decides', () {
          for (final (:branch, :label, :at) in _notFutureTimes) {
            test(
              '[Edge] T-WDV-SVA-08-$branch: at ($label) を OS が受け付ければ登録して記録する',
              () {
                final f = ServiceFixture();
                final record = f.add(at: at);
                expect(record.at, at.toUtc());
                expect(f.scheduler.list('kallr'), [toastOf(add1Tag, at)]);
                expect(f.table.get('b1', 'a1'), record);
              },
            );
          }
        });
      });

      /// A UTF-8 title is passed on unchanged (SCH-E-23, REQ-NF-004).
      group('When: add is called with a title', () {
        group('Then: the title is not changed', () {
          for (final (:branch, :kind, :label, :title) in _titles) {
            test(
              '[$kind] T-WDV-SVA-09-$branch: $label の title を OS の追加にそのまま渡す',
              () {
                final f = ServiceFixture()..add(title: title);
                expect(f.scheduler.addedTitles, [title]);
              },
            );
          }

          for (final (:branch, :kind, :label, :title) in _titles) {
            test('[$kind] T-WDV-SVA-10-$branch: $label の title の返り値も同じである', () {
              expect(ServiceFixture().add(title: title).title, title);
            });
          }

          for (final (:branch, :kind, :label, :title) in _titles) {
            test(
              '[$kind] T-WDV-SVA-11-$branch: $label の title で保存された MappingRecord も同じである',
              () {
                final f = ServiceFixture()..add(title: title);
                expect(f.table.get('b1', 'a1')?.title, title);
              },
            );
          }
        });
      });
    });

    /// A mapping row whose toast is gone from the scheduler already fired: add registers it as new (SCH-E-08).
    group('Given: the toast of the stored row already fired', () {
      group('When: add is called for its key', () {
        group('Then: it is registered as a new one', () {
          test(
            '[Normal] T-WDV-SVA-12: 発火済みの項目は新しい Tag の MappingRecord を返す',
            () {
              expect(_firedFixture().add().tag, add1Tag);
            },
          );

          test('[Normal] T-WDV-SVA-13: 発火済みの項目は新しい内容で上書きされる', () {
            final f = _firedFixture()..add(title: 't2');
            expect(f.table.get('b1', 'a1'), _added(title: 't2'));
          });

          test(
            '[Normal] T-WDV-SVA-14: 発火済みの項目の add 後、予約一覧は新しい Tag の 1 件だけになる',
            () {
              final f = _firedFixture()..add();
              expect(f.scheduler.list('kallr'), [toastOf(add1Tag, notifyAt)]);
            },
          );
        });
      });
    });

    /// The toast of the current row already fired, while other kallr toasts are still scheduled (SCH-E-08).
    group(
      'Given: the toast of the stored row fired and another toast is scheduled',
      () {
        group('When: add is called for its key', () {
          group('Then: no replacement step is taken', () {
            test('[Edge] T-WDV-SVA-15: 置換せず、新規登録の手順だけを行う', () {
              final f = _firedFixture()
                ..scheduler.seed(toastOf(pndTag, notifyAt));
              f.add();
              expect(f.log.where(writeCalls.contains), [
                'scheduler.add',
                'table.put',
              ]);
            });
          });
        });
      },
    );

    /// The generated Tag collides only with a Tag in the scheduler list; add draws again (SCH-R-007, D8: scheduler list and table).
    group('Given: the first Tag is only in the scheduler list', () {
      group('When: add is called', () {
        group('Then: a new Tag is drawn', () {
          test('[Edge] T-WDV-SVA-16: 乱数を再生成した Tag (ADD2) を使う', () {
            final f = ServiceFixture(
              random: SequenceRandom([kRandom, kRandom2]),
            )..scheduler.seed(toastOf(add1Tag, notifyAt));
            final record = f.add();
            expect(record.tag, add2Tag);
            expect(f.scheduledTags(), [add1Tag, add2Tag]);
          });
        });
      });
    });

    /// The generated Tag collides only with a Tag in the mapping table (its toast already fired); add draws again (SCH-E-32, D8).
    group('Given: the first Tag is only in the mapping table', () {
      group('When: add is called', () {
        group('Then: a new Tag is drawn', () {
          test('[Edge] T-WDV-SVA-17: 乱数を再生成した Tag (ADD2) を使い、対応表に保存する', () {
            final f = _duplicateTagFixture(
              random: SequenceRandom([kRandom, kRandom2]),
            );
            final record = f.add();
            expect(record.tag, add2Tag);
            expect(f.table.get('b1', 'a1'), record);
            expect(f.scheduledTags(), [add2Tag]);
          });
        });
      });
    });

    /// A failed availability check stops add before any side effect (SCH-R-003, SCH-E-06, IDX-R-001).
    group('Given: notifications cannot be shown', () {
      group('When: add is called', () {
        group('Then: add is rejected before any side effect', () {
          test(
            '[Error] T-WDV-SVA-18: 通知可否の確認の結果を持つ UnavailableException を投げる',
            () {
              final f = ServiceFixture(availability: unavailable);
              expect(
                f.add,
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

          test('[Error] T-WDV-SVA-19: OS の予約も対応表も一切呼ばない', () {
            final f = ServiceFixture(availability: unavailable);
            expect(f.add, throwsA(isA<UnavailableException>()));
            expect(f.log, ['env.check']);
          });

          test('[Error] T-WDV-SVA-20: 保留の再開もしない (P3 のまま残る)', () {
            final f = ServiceFixture(availability: unavailable)
              ..store(recordOf(at: notifyAt))
              ..queueReplacement(
                recordOf(tag: pndTag, at: notifyAt),
                scheduled: true,
              );
            expect(f.add, throwsA(isA<UnavailableException>()));
            expect(f.table.pendingRemovals(), hasLength(1));
            expect(f.scheduledTags(), [oldTag, pndTag]);
          });
        });
      });
    });

    /// The OS rejects a new registration; add propagates the error and leaves the table alone.
    group('Given: the OS rejects the new toast', () {
      group('When: add is called', () {
        group('Then: the error is passed on and nothing is recorded', () {
          for (final (:branch, :label, :hresult, :at) in _rejections) {
            test(
              '[Error] T-WDV-SVA-21-$branch: $label は同じ hresult の ScheduleException を投げる',
              () {
                final f = ServiceFixture()
                  ..scheduler.failNext(ToastOp.add, hresult);
                expect(() => f.add(at: at), throwsHresult(hresult));
              },
            );
          }

          for (final (:branch, :label, :hresult, :at) in _rejections) {
            test('[Error] T-WDV-SVA-22-$branch: $label では対応表を変えない', () {
              final f = ServiceFixture()
                ..scheduler.failNext(ToastOp.add, hresult);
              expect(() => f.add(at: at), throwsHresult(hresult));
              expect(f.table.get('b1', 'a1'), isNull);
              expect(f.log.where(tableWrites.contains), isEmpty);
            });
          }
        });
      });
    });

    /// The OS schedule cannot be read; add propagates the error before writing anything.
    group('Given: the scheduled list cannot be read', () {
      ServiceFixture failingList() => ServiceFixture()
        ..store(recordOf(at: notifyAt))
        ..scheduler.failNext(ToastOp.list, Hresult.invalidArgument);

      group('When: add is called', () {
        group('Then: the error is passed on and nothing is written', () {
          test('[Error] T-WDV-SVA-23: ScheduleException をそのまま投げる', () {
            expect(failingList().add, throwsHresult(Hresult.invalidArgument));
          });

          test('[Error] T-WDV-SVA-24: 対応表に書き込まない', () {
            final f = failingList();
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.log.where(tableWrites.contains), isEmpty);
          });

          test('[Error] T-WDV-SVA-25: OS の予約を追加も削除もしない', () {
            final f = failingList();
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.log.where(schedulerWrites.contains), isEmpty);
          });
        });
      });
    });

    /// The table write fails after the OS registration; add propagates the error and keeps the toast (SCH-E-14, SCH-R-010).
    group('Given: table.put fails', () {
      ServiceFixture failingPut() =>
          ServiceFixture()
            ..table.failNextPut(const StorageException('disk full'));

      group('When: add is called', () {
        group('Then: the error is passed on and the toast is kept', () {
          test('[Error] T-WDV-SVA-26: StorageException をそのまま投げる', () {
            expect(failingPut().add, throwsStorage('disk full'));
          });

          test('[Error] T-WDV-SVA-27: 追加した予約は巻き戻さず残る', () {
            final f = failingPut();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.scheduledTags(), [add1Tag]);
            expect(f.log, isNot(contains('scheduler.remove')));
          });

          test('[Error] T-WDV-SVA-28: 対応表には項目が無い', () {
            final f = failingPut();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.table.get('b1', 'a1'), isNull);
          });

          /// orphan 判定そのものは SchedulingService.list の spec が検証する。ここは add 失敗後のシナリオを確かめる。
          test('[Error] T-WDV-SVA-29: 続く list は残った予約を orphan として検出する', () {
            final f = failingPut();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.service.list().map((e) => (e.toast?.tag, e.state)), [
              (add1Tag, EntryState.orphan),
            ]);
          });
        });
      });
    });

    /// Every allocated Tag is already in the table; add gives up after the retry limit (SCH-R-007, SCH-E-15).
    group('Given: every Tag is a duplicate', () {
      group('When: add is called', () {
        group('Then: add gives up and changes nothing', () {
          test('[Error] T-WDV-SVA-30: DuplicateTagException を投げる', () {
            expect(
              _duplicateTagFixture().add,
              throwsA(
                isA<DuplicateTagException>().having(
                  (e) => e.attempts,
                  'attempts',
                  kMaxTagAttempts,
                ),
              ),
            );
          });

          test('[Error] T-WDV-SVA-31: OS の予約を作らない', () {
            final f = _duplicateTagFixture();
            expect(f.add, throwsA(isA<DuplicateTagException>()));
            expect(f.log, isNot(contains('scheduler.add')));
            expect(f.scheduledTags(), isEmpty);
          });

          test('[Error] T-WDV-SVA-32: 対応表を書き換えない', () {
            final f = _duplicateTagFixture();
            expect(f.add, throwsA(isA<DuplicateTagException>()));
            expect(f.log.where(tableWrites.contains), isEmpty);
            expect(f.table.get('b1', 'a1'), isNull);
          });
        });
      });
    });
  });
}
