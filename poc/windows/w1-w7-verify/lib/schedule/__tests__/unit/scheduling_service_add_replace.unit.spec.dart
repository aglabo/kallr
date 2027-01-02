// src: lib/schedule/__tests__/unit/scheduling_service_add_replace.unit.spec.dart
// @(#) : unit tests for SchedulingService.add (replacement of a scheduled toast)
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

/// Notification time of `OLD` (2026-11-22T11:00:00+09:00).
final DateTime _oldAt = DateTime.parse('2026-11-22T11:00:00+09:00');

/// Notification time given as a local DateTime (isUtc == false).
final DateTime _localAt = DateTime(2026, 11, 22, 12);

/// Content of `OLD` compared with the re-add (`t1` at A1) (T-WDV-SVR-01, 02).
///
/// A re-add with the same at and title is still a replace (SCH-E-09).
final _oldContents = [
  (
    branch: '01',
    kind: 'Normal',
    label: '別の at と title',
    at: _oldAt,
    title: 't0',
  ),
  (
    branch: '02',
    kind: 'Edge',
    label: '同じ at と title',
    at: notifyAt,
    title: 't1',
  ),
];

/// OS rejections of stage 2 (T-WDV-SVR-16, 17).
const _stage2Rejections = [
  (branch: '01', hresult: Hresult.invalidArgument),
  (branch: '02', hresult: Hresult.tooManyToasts),
];

/// Failures of stage 3 and stage 4, each with the Tags left in the scheduler (T-WDV-SVR-23 to 26).
final _lateStageFailures = [
  // Stage 3: scheduler.remove fails (SCH-E-12, SCH-DD-01).
  (
    branch: '01',
    stage: '段階 3 (置換前の予約の削除)',
    arrange: (ServiceFixture f) =>
        f.scheduler.failNext(ToastOp.remove, Hresult.invalidArgument),
    error: throwsHresult(Hresult.invalidArgument),
    tags: [oldTag, add1Tag],
  ),
  // Stage 4: table.completeRemoval fails (SCH-E-12, SCH-DD-01).
  (
    branch: '02',
    stage: '段階 4 (DB の完了)',
    arrange: (ServiceFixture f) =>
        f.table.failNextCompleteRemoval(const StorageException('disk full')),
    error: throwsStorage('disk full'),
    tags: [add1Tag],
  ),
];

// types

/// Mapping table whose abortReplacement always fails and leaves rows and queue unchanged.
class _FailingAbortTable extends ArgLoggingTable {
  /// Creates an empty table; see [ArgLoggingTable.new].
  _FailingAbortTable(super.log);

  /// Logs the call, records [queueId] in [aborted], then throws StorageException.
  @override
  void abortReplacement(int queueId) {
    log.add('table.abortReplacement');
    aborted.add(queueId);
    throw const StorageException('abort failed');
  }
}

// functions

/// Fixture that holds `OLD` for b1/a1 in the table and the scheduler.
///
/// [at] and [title] are the content of `OLD`. [createTable] builds a special table.
ServiceFixture _withOld({
  DateTime? at,
  String title = 't0',
  FakeMappingTable Function(CallLog log)? createTable,
}) =>
    ServiceFixture(createTable: createTable)
      ..store(recordOf(at: at ?? _oldAt, title: title));

/// The record add returns for b1/a1 with [title].
MappingRecord _added({String title = 't1'}) =>
    recordOf(tag: add1Tag, at: notifyAt, title: title, registeredAt: fixedNow);

/// [_withOld] whose OS rejects the next addition with [hresult].
ServiceFixture _rejectingAdd([int hresult = Hresult.invalidArgument]) =>
    _withOld()..scheduler.failNext(ToastOp.add, hresult);

/// Tests for SchedulingService.add of a key whose toast is scheduled.
void main() {
  /// Replacement in four stages: table.replace, scheduler.add, scheduler.remove, table.completeRemoval.
  group('T-WDV-SVR: SchedulingService.add (replacement)', () {
    group('Given: the key has a scheduled toast OLD', () {
      group('When: add is called for its key', () {
        group('Then: OLD is replaced by the new toast', () {
          for (final (:branch, :kind, :label, :at, :title) in _oldContents) {
            test(
              '[$kind] T-WDV-SVR-01-$branch: OLD が$labelなら、新しい Tag の MappingRecord を返す',
              () {
                expect(_withOld(at: at, title: title).add(), _added());
              },
            );
          }

          for (final (:branch, :kind, :label, :at, :title) in _oldContents) {
            test(
              '[$kind] T-WDV-SVR-02-$branch: OLD が$labelなら、予約一覧は新しい Tag の 1 件だけになる',
              () {
                final f = _withOld(at: at, title: title)..add();
                expect(f.scheduler.list('kallr'), [toastOf(add1Tag, notifyAt)]);
              },
            );
          }

          test('[Normal] T-WDV-SVR-03: 対応表は置換後の内容を current として持つ', () {
            final f = _withOld();
            final record = f.add(title: 't2');
            expect(record, _added(title: 't2'));
            expect(f.table.get('b1', 'a1'), record);
          });

          test('[Normal] T-WDV-SVR-04: 置換の完了後に保留が残らない', () {
            final f = _withOld()..add(title: 't2');
            expect(f.table.pendingRemovals(), isEmpty);
          });

          test('[Normal] T-WDV-SVR-05: 置換は table.replace → scheduler.add → scheduler.remove → table.completeRemoval の順に呼ぶ', () {
            final f = _withOld()..add(title: 't2');
            expect(f.log.where(writeCalls.contains), [
              'table.replace',
              'scheduler.add',
              'scheduler.remove',
              'table.completeRemoval',
            ]);
          });

          /// A UTF-8 title is passed on unchanged (SCH-E-23, REQ-NF-004).
          test('[Normal] T-WDV-SVR-06: 置換でも OS の追加に title をそのまま渡す', () {
            final f = _withOld()..add(title: '会議の開始');
            expect(f.scheduler.addedTitles, ['会議の開始']);
          });

          test('[Normal] T-WDV-SVR-07: 置換でも OS の追加には渡した at をそのまま渡す', () {
            final f = _withOld()..add(at: _localAt);
            expect(f.scheduler.list('kallr').single.at, _localAt);
          });
        });
      });
    });

    /// OLD fires between the list read and stage 3, so scheduler.remove returns false; add treats it as success (SCH-E-13, SCH-R-030, SCH-DD-13).
    group('Given: OLD fires during the replacement', () {
      ServiceFixture firedDuringReplace() =>
          _withOld()..scheduler.fireBeforeRemove(oldTag);

      group('When: add is called for its key', () {
        group('Then: the replacement completes', () {
          test(
            '[Normal] T-WDV-SVR-08: 例外を投げず新しい Tag (ADD1) の MappingRecord を返す',
            () {
              expect(firedDuringReplace().add().tag, add1Tag);
            },
          );

          test(
            '[Normal] T-WDV-SVR-09: 段階 4 まで完了し、削除の依頼は 1 回で、ADD1 の 1 件だけが残る',
            () {
              final f = firedDuringReplace()..add();
              expect(f.log.where(writeCalls.contains), [
                'table.replace',
                'scheduler.add',
                'scheduler.remove',
                'table.completeRemoval',
              ]);
              expect(f.table.pendingRemovals(), isEmpty);
              expect(f.scheduledTags(), [add1Tag]);
            },
          );
        });
      });
    });

    /// Every allocated Tag is a duplicate while the key has a scheduled toast; add gives up before stage 1 (SCH-R-007, SCH-E-15).
    group('Given: OLD is scheduled and every Tag is a duplicate', () {
      ServiceFixture exhausted() => _withOld()
        ..store(
          recordOf(batchId: 'b9', alarmId: 'a9', tag: add1Tag, at: notifyAt),
          scheduled: false,
        );

      group('When: add is called for the key of OLD', () {
        group('Then: add gives up before stage 1', () {
          test('[Error] T-WDV-SVR-10: DuplicateTagException を投げる', () {
            expect(
              exhausted().add,
              throwsA(
                isA<DuplicateTagException>().having(
                  (e) => e.attempts,
                  'attempts',
                  kMaxTagAttempts,
                ),
              ),
            );
          });

          test('[Error] T-WDV-SVR-11: table.replace を呼ばず、OLD の行をそのまま残す', () {
            final f = exhausted();
            final before = f.table.get('b1', 'a1');
            expect(f.add, throwsA(isA<DuplicateTagException>()));
            expect(f.log, isNot(contains('table.replace')));
            expect(f.table.get('b1', 'a1'), before);
          });

          test('[Error] T-WDV-SVR-12: OS の予約を追加も削除もしない', () {
            final f = exhausted();
            expect(f.add, throwsA(isA<DuplicateTagException>()));
            expect(f.log.where(schedulerWrites.contains), isEmpty);
            expect(f.scheduledTags(), [oldTag]);
          });
        });
      });
    });

    /// Stage 1 (table.replace) fails; add propagates the error before touching the OS schedule (SCH-E-11, SCH-DD-01).
    group('Given: stage 1 (table.replace) fails', () {
      ServiceFixture failingReplace() =>
          _withOld()
            ..table.failNextReplace(const StorageException('disk full'));

      group('When: add is called for the key of OLD', () {
        group('Then: the error is passed on and nothing changes', () {
          test('[Error] T-WDV-SVR-13: StorageException をそのまま投げる', () {
            expect(failingReplace().add, throwsStorage('disk full'));
          });

          test('[Error] T-WDV-SVR-14: OS の予約を追加も削除もせず、OLD の 1 件だけが残る', () {
            final f = failingReplace();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.log.where(schedulerWrites.contains), isEmpty);
            expect(f.scheduledTags(), [oldTag]);
          });

          test('[Error] T-WDV-SVR-15: 対応表は OLD の行を current のまま持つ', () {
            final f = failingReplace();
            expect(f.add, throwsA(isA<StorageException>()));
            expect(f.table.pendingRemovals(), isEmpty);
            expect(f.table.get('b1', 'a1')?.tag, oldTag);
          });
        });
      });
    });

    /// The OS rejects stage 2 (scheduler.add); add aborts stage 1 and propagates the error (SCH-E-10, SCH-R-010).
    group('Given: the OS rejects stage 2 (scheduler.add)', () {
      group('When: add is called for the key of OLD', () {
        group('Then: stage 1 is undone and the error is passed on', () {
          for (final (:branch, :hresult) in _stage2Rejections) {
            test(
              '[Error] T-WDV-SVR-16-$branch: hresult $hresult の ScheduleException をそのまま投げる',
              () {
                expect(_rejectingAdd(hresult).add, throwsHresult(hresult));
              },
            );
          }

          for (final (:branch, :hresult) in _stage2Rejections) {
            test(
              '[Error] T-WDV-SVR-17-$branch: hresult $hresult なら OLD の行と予約だけが残り保留が無い',
              () {
                final f = _rejectingAdd(hresult);
                expect(f.add, throwsHresult(hresult));
                expect(f.table.get('b1', 'a1')?.tag, oldTag);
                expect(f.table.pendingRemovals(), isEmpty);
                expect(f.scheduledTags(), [oldTag]);
              },
            );
          }

          test('[Error] T-WDV-SVR-18: replace の queueId で abortReplacement を 1 回だけ呼ぶ', () {
            final f = _withOld(
              createTable: (log) => ArgLoggingTable(log, firstQueueId: 7),
            )..scheduler.failNext(ToastOp.add, Hresult.invalidArgument);
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.table.aborted, [7]);
          });

          test('[Error] T-WDV-SVR-19: OLD の予約を削除しない', () {
            final f = _rejectingAdd();
            expect(f.add, throwsA(isA<ScheduleException>()));
            expect(f.log, isNot(contains('scheduler.remove')));
          });
        });
      });
    });

    /// Any other error of stage 2 is a programming error: the pending row must stay.
    group(
      'Given: stage 2 fails with an error other than ScheduleException',
      () {
        group('When: add is called for the key of OLD', () {
          group('Then: stage 1 is not undone', () {
            test(
              '[Error] T-WDV-SVR-20: ScheduleException 以外の例外は巻き戻さずそのまま投げる',
              () {
                final error = StateError('bug');
                final f = _withOld()
                  ..scheduler.failNextWith(ToastOp.add, error);
                expect(f.add, throwsA(same(error)));
                expect(f.table.aborted, isEmpty);
                expect(
                  f.table.pendingRemovals().map(
                    (p) => (p.oldTag, p.record.tag),
                  ),
                  [(oldTag, add1Tag)],
                );
              },
            );
          });
        });
      },
    );

    /// The OS rejects stage 2 and undoing stage 1 fails too; add propagates the table error and the pending row stays.
    group('Given: stage 2 is rejected and abortReplacement fails', () {
      ServiceFixture failingAbort() =>
          _withOld(createTable: _FailingAbortTable.new)
            ..scheduler.failNext(ToastOp.add, Hresult.invalidArgument);

      group('When: add is called for the key of OLD', () {
        group(
          'Then: the table error is passed on and the pending row stays',
          () {
            test(
              '[Error] T-WDV-SVR-21: abortReplacement の StorageException を投げる',
              () {
                expect(failingAbort().add, throwsStorage('abort failed'));
              },
            );

            test('[Error] T-WDV-SVR-22: 保留が置換キューに残る', () {
              final f = failingAbort();
              expect(f.add, throwsA(isA<StorageException>()));
              expect(
                f.table.pendingRemovals().map((p) => (p.oldTag, p.record.tag)),
                [(oldTag, add1Tag)],
              );
            });
          },
        );
      });
    });

    /// A failure after stage 2 keeps the pending row, with no rollback.
    group('Given: a stage after stage 2 fails', () {
      group('When: add is called for the key of OLD', () {
        group('Then: the error is passed on and the pending row stays', () {
          for (final c in _lateStageFailures) {
            test('[Error] T-WDV-SVR-23-${c.branch}: ${c.stage}の失敗をそのまま投げる', () {
              final f = _withOld();
              c.arrange(f);
              expect(f.add, c.error);
            });
          }

          for (final c in _lateStageFailures) {
            test(
              '[Error] T-WDV-SVR-24-${c.branch}: ${c.stage}の失敗後の予約一覧は ${c.tags.length} 件である',
              () {
                final f = _withOld();
                c.arrange(f);
                expect(f.add, c.error);
                expect(f.scheduledTags(), c.tags);
              },
            );
          }

          for (final c in _lateStageFailures) {
            test(
              '[Error] T-WDV-SVR-25-${c.branch}: ${c.stage}の失敗後は (OLD, ADD1) の保留が 1 件残る',
              () {
                final f = _withOld();
                c.arrange(f);
                expect(f.add, c.error);
                expect(
                  f.table.pendingRemovals().map(
                    (p) => (p.oldTag, p.record.tag),
                  ),
                  [(oldTag, add1Tag)],
                );
              },
            );
          }

          for (final c in _lateStageFailures) {
            test(
              '[Error] T-WDV-SVR-26-${c.branch}: ${c.stage}の失敗では段階 1 を巻き戻さない',
              () {
                final f = _withOld();
                c.arrange(f);
                expect(f.add, c.error);
                expect(f.table.aborted, isEmpty);
              },
            );
          }

          test(
            '[Error] T-WDV-SVR-27: 段階 3 の失敗では段階 4 (completeRemoval) に進まない',
            () {
              final f = _withOld()
                ..scheduler.failNext(ToastOp.remove, Hresult.invalidArgument);
              expect(f.add, throwsA(isA<ScheduleException>()));
              expect(f.log, isNot(contains('table.completeRemoval')));
            },
          );
        });
      });
    });
  });
}
