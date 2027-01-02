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

// helpers
import '../fakes.dart';
import '../fixtures.dart';

// internal helpers

// constants

/// Notification time of `OLD` (local time, like the fixture clock).
final DateTime _oldAt = DateTime(2026, 11, 22, 11).toUtc();

/// Notification time of `PND` (local time, like the fixture clock).
final DateTime _pndAt = DateTime(2026, 11, 22, 13).toUtc();

/// Tag of the superseded toast `OLD3` of the second pending replacement (b3/a3).
const String _old3 = '20261122090100-a1b2c3d4-0123456789abcdef';

/// Tag of the replacing record `PND3` of the second pending replacement (b3/a3).
const String _pnd3 = '20261122093100-a1b2c3d4-0123456789abcdef';

/// Notification time `A1` of the requested add (local time, like the fixture clock).
final DateTime _a1 = DateTime(2026, 11, 22, 12).toUtc();

/// Log entry of the addition of `PND`.
const String _addPnd = 'scheduler.add($pndTag)';

/// Log entry of the removal of `OLD`.
const String _removeOld = 'scheduler.remove($oldTag,kallr)';

/// Times of `PND` around now, and how often it is added (T-WDV-SVP-34).
final _boundaries = [
  (
    branch: '01',
    label: 'now の 1 秒前',
    at: DateTime(2026, 11, 22, 9, 59, 59),
    added: 0,
  ),
  (branch: '02', label: 'now と同じ', at: fixedNow, added: 0),
  (
    branch: '03',
    label: 'now の 1 秒後',
    at: DateTime(2026, 11, 22, 10, 0, 1),
    added: 1,
  ),
];

/// Times of `PND` that are due (T-WDV-SVP-35 to 37).
final _duePast = [
  (branch: '01', label: 'now の 1 秒前', at: DateTime(2026, 11, 22, 9, 59, 59)),
  (branch: '02', label: 'now と同じ', at: fixedNow),
];

// functions

/// Fixture in the state P2: the replacement of `OLD` by `PND` for b1/a1 stopped
/// before stage 2, so only `OLD` is scheduled.
///
/// With [pndScheduled] the replacing toast `PND` is also scheduled: the state P3,
/// where the replacement stopped before stage 3 and both toasts remain.
///
/// With [pndScheduled] and without [oldScheduled] only `PND` is scheduled: the state P4,
/// where the replacement stopped before stage 4 and the superseded toast is already gone.
/// Without both, `OLD` already fired before stage 2.
///
/// [pndAt] is the notification time of the pending record (default [_pndAt]).
ServiceFixture _pending({
  bool pndScheduled = false,
  bool oldScheduled = true,
  DateTime? pndAt,
}) => ServiceFixture()
  ..store(recordOf(at: _oldAt), scheduled: oldScheduled)
  ..queueReplacement(
    recordOf(
      tag: pndTag,
      at: pndAt ?? _pndAt,
      title: '再開後',
      registeredAt: DateTime(2026, 11, 22, 9, 30),
    ),
    scheduled: pndScheduled,
  );

/// Queues in [f] a second replacement, of b3/a3 (`OLD3` by `PND3`), behind the one
/// of b1/a1, also in the state P2.
void _queueSecond(ServiceFixture f) {
  MappingRecord b3(String tag) => recordOf(
    batchId: 'b3',
    alarmId: 'a3',
    tag: tag,
    at: _pndAt,
    title: 't3',
    registeredAt: DateTime(2026, 11, 22, 9, 31),
  );
  f
    ..store(b3(_old3))
    ..queueReplacement(b3(_pnd3));
}

/// Adds in [f] the notification of another key (b2/a2) and returns its record.
MappingRecord _addOther(ServiceFixture f) =>
    f.add(batchId: 'b2', alarmId: 'a2', at: _a1);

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
  /// Finishes the replacements that stopped halfway, before the requested operation.
  group('T-WDV-SVP: SchedulingService resumes pending replacements', () {
    group('Given: a replacement stopped before stage 2 (P2)', () {
      group('When: add is called for another key', () {
        group('Then: the replacement is finished first', () {
          test('[Normal] T-WDV-SVP-01: 段階 2 の前で止まった保留は置換後の予約を OS に追加する', () {
            final f = _pending();
            _addOther(f);

            expect(
              f.scheduler.list('kallr'),
              contains(toastOf(pndTag, _pndAt)),
            );
            expect(f.scheduler.addedTitles, ['再開後', 't1']);
          });

          test('[Normal] T-WDV-SVP-02: 段階 2 の前で止まった保留は置換前の予約を OS から削除する', () {
            final f = _pending();
            _addOther(f);

            expect(f.scheduledTags(), [pndTag, add1Tag]);
          });

          test('[Normal] T-WDV-SVP-03: 段階 2 の前で止まった保留は完了して残らず置換後が現行になる', () {
            final f = _pending();
            _addOther(f);

            expect(f.table.pendingRemovals(), isEmpty);
            expect(f.table.get('b1', 'a1')?.tag, pndTag);
          });

          test('[Normal] T-WDV-SVP-04: 保留の処理は要求された add の追加より先に完了する', () {
            final f = _pending();
            _addOther(f);

            expect(f.log.where(_isOrderedCall), [
              _addPnd,
              _removeOld,
              'table.completeRemoval',
              'scheduler.add($add1Tag)',
            ]);
          });
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: [T-14-05] - the replacement is finished before the list is read', () {
          test('[Normal] T-WDV-SVP-05: 再登録は保留を再開してから予約一覧を読み二重に追加しない', () {
            final f = _pending();

            final report = f.reRegisterAll();

            expect(f.scheduledTags(), [pndTag]);
            expect(report.alreadyPresent.map((r) => r.tag), [pndTag]);
            expect(report.registered, isEmpty);
          });
        });
      });
    });

    group('Given: a replacement stopped before stage 3 (P3)', () {
      group('When: add is called for another key', () {
        group('Then: only the superseded toast is removed', () {
          test(
            '[Normal] T-WDV-SVP-06: 段階 3 の前で止まった保留は置換後の Tag が予約一覧に既にあるので追加しない',
            () {
              final f = _pending(pndScheduled: true);
              _addOther(f);

              expect(f.log, isNot(contains(_addPnd)));
              // The replacing toast stays scheduled, exactly once.
              expect(f.scheduledTags(), [pndTag, add1Tag]);
            },
          );

          test('[Normal] T-WDV-SVP-07: 段階 3 の前で止まった保留は置換前の予約の削除を依頼する', () {
            final f = _pending(pndScheduled: true);
            _addOther(f);

            expect(f.log, contains(_removeOld));
          });

          test('[Normal] T-WDV-SVP-08: 段階 3 の前で止まった保留は完了して残らない', () {
            final f = _pending(pndScheduled: true);
            _addOther(f);

            expect(f.table.pendingRemovals(), isEmpty);
            // The replacing record is now the current one.
            expect(f.table.get('b1', 'a1')?.tag, pndTag);
          });
        });
      });

      group('When: cancel is called for the key of the replacement', () {
        group('Then: [T-14-04] - the replacement is finished, then the key is cancelled', () {
          test('[Normal] T-WDV-SVP-09: 保留があるキーを cancel すると置換前後の予約が両方消える', () {
            final f = _pending(pndScheduled: true)..cancel();

            expect(f.scheduledTags(), isEmpty);
          });

          test('[Normal] T-WDV-SVP-10: 保留があるキーを cancel すると対応表の項目も保留も残らない', () {
            final f = _pending(pndScheduled: true)..cancel();

            expect(f.table.get('b1', 'a1'), isNull);
            expect(f.table.pendingRemovals(), isEmpty);
            // The cascade drops the queue entry, but not an unfinished superseded row.
            expect(f.table.tags(), isEmpty);
          });

          test('[Normal] T-WDV-SVP-11: cancel は保留の処理の後に予約を削除してから行を削除する', () {
            final f = _pending(pndScheduled: true)..cancel();

            expect(f.log.where(_isOrderedCall), [
              _removeOld,
              'table.completeRemoval',
              'scheduler.remove($pndTag,kallr)',
              'table.remove',
            ]);
          });
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: [T-14-05] - the replacement is finished', () {
          test('[Normal] T-WDV-SVP-12: 再登録は置換前の予約を OS から削除する', () {
            final f = _pending(pndScheduled: true)..reRegisterAll();

            expect(f.log, contains(_removeOld));
          });

          test('[Normal] T-WDV-SVP-13: 再登録は保留を完了して残さない', () {
            final f = _pending(pndScheduled: true)..reRegisterAll();

            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Normal] T-WDV-SVP-14: 再登録は置換後の予約を削除せず予約済みのまま残す', () {
            final f = _pending(pndScheduled: true);

            final report = f.reRegisterAll();

            expect(f.scheduledTags(), [pndTag]);
            expect(report.alreadyPresent.map((r) => r.tag), [pndTag]);
          });
        });
      });
    });

    group('Given: a replacement stopped before stage 4 (P4)', () {
      group('When: add is called for another key', () {
        group('Then: the replacement is completed', () {
          test('[Normal] T-WDV-SVP-15: 段階 4 の前で止まった保留は置換前の予約が既に無くても例外なく add の記録を返す', () {
            final f = _pending(pndScheduled: true, oldScheduled: false);

            expect(_addOther(f).tag, add1Tag);

            // The superseded toast is still asked to be removed, though the OS reports it gone.
            expect(f.log, contains(_removeOld));
            expect(f.table.get('b2', 'a2')?.tag, add1Tag);
          });

          test('[Normal] T-WDV-SVP-16: 段階 4 の前で止まった保留は完了して残らない', () {
            final f = _pending(pndScheduled: true, oldScheduled: false);
            _addOther(f);

            expect(f.log, contains('table.completeRemoval'));
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });
      });
    });

    group('Given: OLD already fired before stage 2', () {
      group('When: add is called for another key', () {
        group('Then: the replacing toast is added or the old row restored', () {
          test('[Edge] T-WDV-SVP-17: OLD が発火済みでも、未来の置換後の予約は追加する', () {
            final f = _pending(oldScheduled: false);
            _addOther(f);

            expect(f.scheduledTags(), [pndTag, add1Tag]);
            expect(f.table.get('b1', 'a1')?.tag, pndTag);
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test(
            '[Error] T-WDV-SVP-18: OLD が発火済みで追加が拒否されても、OLD の行に戻して add を続ける',
            () {
              final f = _pending(oldScheduled: false)
                ..scheduler.failAddOf(pndTag, Hresult.invalidArgument);

              expect(_addOther(f).tag, add1Tag);

              expect(f.table.get('b1', 'a1')?.tag, oldTag);
              expect(f.table.pendingRemovals(), isEmpty);
              expect(f.scheduledTags(), [add1Tag]);
            },
          );
        });
      });
    });

    group('Given: the OS rejects the replacing toast on the resume', () {
      ServiceFixture rejected() =>
          _pending()..scheduler.failAddOf(pndTag, Hresult.invalidArgument);

      group('When: add is called for another key', () {
        group('Then: [T-14-06] - the superseded row is restored', () {
          test('[Error] T-WDV-SVP-19: 再開の追加を OS が拒否したら置換前の行が現行に戻る', () {
            final f = rejected();
            _addOther(f);

            expect(f.table.get('b1', 'a1')?.tag, oldTag);
          });

          test('[Error] T-WDV-SVP-20: 再開の追加を OS が拒否したら置換を取り消して保留を残さない', () {
            final f = rejected();
            _addOther(f);

            expect(f.log, contains('table.abortReplacement'));
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Error] T-WDV-SVP-21: 拒否された置換後の予約は予約一覧に無く置換前の予約が残る', () {
            final f = rejected();
            _addOther(f);

            expect(f.scheduledTags(), [oldTag, add1Tag]);
          });

          test('[Error] T-WDV-SVP-22: 再開の追加を OS が拒否しても add は例外を投げず記録を返す', () {
            expect(_addOther(rejected()).tag, add1Tag);
          });
        });
      });

      group('When: cancel is called for the key of the replacement', () {
        group('Then: [T-14-13] - the superseded toast is cancelled', () {
          test(
            '[Edge] T-WDV-SVP-23: 再開が拒否された cancel は読み直した置換前の Tag の予約を削除する',
            () {
              final f = rejected()..cancel();

              expect(f.log, contains(_removeOld));
              expect(f.log, isNot(contains('scheduler.remove($pndTag,kallr)')));
            },
          );

          test('[Edge] T-WDV-SVP-24: 再開が拒否された cancel は対応表の項目を削除する', () {
            final f = rejected()..cancel();

            expect(f.table.get('b1', 'a1'), isNull);
          });
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: the run continues with the superseded row', () {
          test('[Error] T-WDV-SVP-25: 再登録は OLD の行に戻し、OLD を予約済みとして報告する', () {
            final f = rejected();

            final report = f.reRegisterAll();

            expect(report.alreadyPresent.map((r) => r.tag), [oldTag]);
            expect(report.failed, isEmpty);
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });
      });
    });

    group('Given: the addition of the resume fails with another error', () {
      group('When: add is called for another key', () {
        group('Then: the error is passed on and the pending row stays', () {
          test('[Error] T-WDV-SVP-26: StateError は置換を取り消さず保留を残してそのまま伝える', () {
            final error = StateError('bug');
            final f = _pending()..scheduler.failNextWith(ToastOp.add, error);

            expect(() => _addOther(f), throwsA(same(error)));

            expect(f.log, isNot(contains('table.abortReplacement')));
            expect(f.table.pendingRemovals(), hasLength(1));
            expect(f.scheduledTags(), [oldTag]);
          });
        });
      });
    });

    group('Given: the removal of the superseded toast fails', () {
      ServiceFixture removalFails() =>
          _pending(pndScheduled: true)
            ..scheduler.failNext(ToastOp.remove, Hresult.invalidArgument);

      group('When: add is called for another key', () {
        group('Then: [T-14-07] - the error is passed on', () {
          test(
            '[Error] T-WDV-SVP-27: 再開の削除の失敗は ScheduleException をそのまま伝える',
            () {
              expect(
                () => _addOther(removalFails()),
                throwsHresult(Hresult.invalidArgument),
              );
            },
          );

          test('[Error] T-WDV-SVP-28: 再開の削除が失敗したら保留が残る', () {
            final f = removalFails();

            expect(() => _addOther(f), throwsA(isA<ScheduleException>()));

            expect(
              f.table.pendingRemovals().map((p) => (p.oldTag, p.record.tag)),
              [(oldTag, pndTag)],
            );
          });

          test('[Error] T-WDV-SVP-29: 再開の削除が失敗したら要求された追加に進まない', () {
            final f = removalFails();

            expect(() => _addOther(f), throwsA(isA<ScheduleException>()));

            expect(f.log, isNot(contains('scheduler.add($add1Tag)')));
          });
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: [T-14-07] - the error is passed on', () {
          test('[Error] T-WDV-SVP-30: 再登録中の再開の削除の失敗はそのまま伝える', () {
            final f = removalFails();

            expect(f.reRegisterAll, throwsHresult(Hresult.invalidArgument));
            expect(f.table.pendingRemovals(), hasLength(1));
          });
        });
      });
    });

    group('Given: the completion of the removal fails', () {
      ServiceFixture completionFails() =>
          _pending(pndScheduled: true, oldScheduled: false)
            ..table.failNextCompleteRemoval(
              const StorageException('completion failed'),
            );

      group('When: add is called for another key', () {
        group('Then: [T-14-08] - the error is passed on', () {
          test('[Error] T-WDV-SVP-31: 再開の完了の失敗は StorageException をそのまま伝える', () {
            expect(
              () => _addOther(completionFails()),
              throwsStorage('completion failed'),
            );
          });

          test('[Error] T-WDV-SVP-32: 再開の完了が失敗したら保留が残る', () {
            final f = completionFails();

            expect(() => _addOther(f), throwsA(isA<StorageException>()));

            expect(
              f.table.pendingRemovals().map((p) => (p.oldTag, p.record.tag)),
              [(oldTag, pndTag)],
            );
          });
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: [T-14-08] - the error is passed on', () {
          test('[Error] T-WDV-SVP-33: 再登録中の再開の完了の失敗はそのまま伝える', () {
            final f = completionFails();

            expect(f.reRegisterAll, throwsStorage('completion failed'));
            expect(f.table.pendingRemovals(), hasLength(1));
          });
        });
      });
    });

    group('Given: PND is around its notification time', () {
      group('When: add is called for another key', () {
        group(
          'Then: [T-14-11] - PND is added only when it is later than now',
          () {
            for (final (:branch, :label, :at, :added) in _boundaries) {
              test(
                '[Edge] T-WDV-SVP-34-$branch: 通知時刻が$labelの置換後の予約は $added 回追加する',
                () {
                  final f = _pending(pndAt: at);
                  _addOther(f);

                  expect(f.log.where((c) => c == _addPnd), hasLength(added));
                },
              );
            }
          },
        );
      });
    });

    group('Given: PND is due (P2)', () {
      group('When: add is called for another key', () {
        group('Then: [T-14-09] [T-14-10] - the replacement is completed without adding PND', () {
          for (final (:branch, :label, :at) in _duePast) {
            test(
              '[Edge] T-WDV-SVP-35-$branch: 通知時刻が$labelの保留でも置換前の予約は削除する',
              () {
                final f = _pending(pndAt: at);
                _addOther(f);

                expect(f.log, contains(_removeOld));
              },
            );
          }

          for (final (:branch, :label, :at) in _duePast) {
            test(
              '[Edge] T-WDV-SVP-36-$branch: 通知時刻が$labelの保留は置換前の行へ戻さず置換後の行を現行にする',
              () {
                final f = _pending(pndAt: at);
                _addOther(f);

                expect(f.log, isNot(contains('table.abortReplacement')));
                expect(f.table.get('b1', 'a1')?.tag, pndTag);
              },
            );
          }

          for (final (:branch, :label, :at) in _duePast) {
            test('[Edge] T-WDV-SVP-37-$branch: 通知時刻が$labelの保留は完了して残らない', () {
              final f = _pending(pndAt: at);
              _addOther(f);

              expect(f.table.pendingRemovals(), isEmpty);
            });
          }
        });
      });
    });

    group('Given: the added key has the pending replacement (P3)', () {
      group('When: add is called for it', () {
        group(
          'Then: [T-14-12] - the replacement is finished, then replaced',
          () {
            test('[Edge] T-WDV-SVP-38: 保留があるキーと同じキーで add すると予約は新しい 1 件になる', () {
              final f = _pending(pndScheduled: true)..add(at: _a1, title: 't2');

              expect(f.scheduledTags(), [add1Tag]);
            });

            test('[Edge] T-WDV-SVP-39: 保留があるキーと同じキーで add すると保留が残らない', () {
              final f = _pending(pndScheduled: true)..add(at: _a1, title: 't2');

              expect(f.table.pendingRemovals(), isEmpty);
            });
          },
        );
      });
    });

    group('Given: two replacements are pending (P2)', () {
      ServiceFixture twoPending() {
        final f = _pending();
        _queueSecond(f);
        return f;
      }

      group('When: add is called for another key', () {
        group('Then: [T-14-14] - they are finished one row at a time', () {
          test('[Edge] T-WDV-SVP-40: 保留が 2 件なら置換後の 2 件を追加し置換前の 2 件を削除する', () {
            final f = twoPending();
            _addOther(f);

            expect(f.scheduledTags(), [pndTag, _pnd3, add1Tag]);
          });

          test('[Edge] T-WDV-SVP-41: 保留が 2 件なら 2 件とも完了して残らない', () {
            final f = twoPending();
            _addOther(f);

            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Edge] T-WDV-SVP-42: 保留は 1 行ずつ順に終えてから要求された追加に進む', () {
            final f = twoPending();
            _addOther(f);

            expect(f.log.where(_isOrderedCall), [
              _addPnd,
              _removeOld,
              'table.completeRemoval',
              'scheduler.add($_pnd3)',
              'scheduler.remove($_old3,kallr)',
              'table.completeRemoval',
              'scheduler.add($add1Tag)',
            ]);
          });
        });
      });

      group('When: the first replacing toast is rejected', () {
        group('Then: the second one is still resumed', () {
          test('[Error] T-WDV-SVP-43: 1 件目が拒否されても 2 件目の置換を完了する', () {
            final f = twoPending()
              ..scheduler.failAddOf(pndTag, Hresult.invalidArgument);
            _addOther(f);

            expect(f.scheduledTags(), [oldTag, _pnd3, add1Tag]);
            expect(f.table.get('b1', 'a1')?.tag, oldTag);
            expect(f.table.get('b3', 'a3')?.tag, _pnd3);
            expect(f.table.pendingRemovals(), isEmpty);
          });
        });
      });
    });
  });
}
