// src: lib/store/__tests__/unit/replacement_queue_complete.unit.spec.dart
// @(#) : unit tests for SqliteStore.completeRemoval and SqliteStore.purgeCompletedQueue
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:io';

import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/store/sqlite_store.dart';

// helpers
import '../replacement_queue_helpers.dart';
import '../store_helpers.dart';

// internal helpers

// constants

/// Failure message prefix of `completeRemoval`.
const String _completeFailure = 'Failed to complete the removal: ';

// tables

/// Calls that must change nothing: (ID branch, label, setup returning the
/// queueId passed to `completeRemoval`).
final List<(String, String, int Function(SqliteStore))> _noOpCompleteCases = [
  ('01', '未知の queueId 9999', _pendingThenId(9999)),
  ('02', 'queueId 0', _pendingThenId(0)),
  ('03', 'queueId -1', _pendingThenId(-1)),
  ('04', '完了済みの queueId (2 回目の呼び出し)', putReplaceComplete),
  (
    '05',
    '完了後に同じキーを replace した後の古い queueId',
    (SqliteStore store) {
      final int queueId = putReplaceComplete(store);
      store.replace(newRecord2());
      return queueId;
    },
  ),
  (
    '06',
    '新行が superseded になり後の pending 行が remove された後の queueId',
    (SqliteStore store) {
      final int queueId = putReplaceComplete(store);
      store.replace(newRecord2());
      store.remove('b1', 'a1');
      return queueId;
    },
  ),
  (
    '07',
    'abort 済みの queueId',
    (SqliteStore store) {
      store.put(oldRecord());
      final int queueId = store.replace(newRecord());
      store.abortReplacement(queueId);
      return queueId;
    },
  ),
];

/// Non-integer `old_id` values: (ID branch, SQL literal, reason in the message).
const List<(String, String, String)> _nonIntegerOldIdCases = [
  ('01', "'abc'", 'old_id'),
  ('02', '1.5', 'old_id'),
  ('03', "CAST(x'ff' AS TEXT)", 'not valid UTF-8'),
];

// functions

/// Returns a setup that leaves one pending replacement and yields [queueId].
int Function(SqliteStore) _pendingThenId(int queueId) => (SqliteStore store) {
  store.put(oldRecord());
  store.replace(newRecord());
  return queueId;
};

/// Runs [putReplaceComplete] on a new DB at [path].
Future<int> _completeOne(String path) => withStore(path, putReplaceComplete);

// test body

void main() {
  // SqliteStore.completeRemoval: deletes the old row and settles the new one.
  group('T-WDV-CRM: completeRemoval', () {
    group('Given: 保留を completeRemoval した後 (T-06-05, SCH-R-009 段階 4)', () {
      group('When: 状態遷移 (completeRemoval(queueId) を呼ぶ)', () {
        // T-06-05-01
        test('[Normal] T-WDV-CRM-01: 旧行 (OLD) は notifications から消える', () async {
          await withDbPath((String path) async {
            await _completeOne(path);

            expect(readStatusRows(path).map((r) => r.$2).toList(), [newTag]);
          });
        });

        // T-06-05-02
        test('[Normal] T-WDV-CRM-02: 新行 (PND) は current (1) になる', () async {
          await withDbPath((String path) async {
            await _completeOne(path);

            expect(readStatus(path, newTag), 1);
          });
        });

        // T-06-05-03
        test('[Normal] T-WDV-CRM-03: replacement_queue の行は 1 件残り、old_id は NULL になる', () async {
          await withDbPath((String path) async {
            await _completeOne(path);

            expect(readQueue(path).map((r) => (r.$2, r.$3)).toList(), [
              (readId(path, newTag), null),
            ]);
          });
        });

        // T-06-05-04
        test('[Normal] T-WDV-CRM-04: pendingRemovals() は空のリストを返す', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> got = await withStore(path, (
              SqliteStore store,
            ) {
              putReplaceComplete(store);
              return store.pendingRemovals();
            });

            expect(got, isEmpty);
          });
        });

        // T-06-05-05
        test('[Normal] T-WDV-CRM-05: tags() は PND を含み OLD を含まない', () async {
          await withDbPath((String path) async {
            final Set<String> got = await withStore(path, (SqliteStore store) {
              putReplaceComplete(store);
              return store.tags();
            });

            expect(got, {newTag});
          });
        });
      });
    });

    group('Given: 2 件の保留のうち 1 件を complete する (T-06-09)', () {
      group('When: 状態遷移 (b1/a1 の queueId で completeRemoval を呼ぶ)', () {
        // T-06-09-01
        test('[Normal] T-WDV-CRM-06: pendingRemovals() は b2/a2 の 1 件だけを返し、b2 の新行は pending (2) のまま', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> pending = await withStore(path, (
              SqliteStore store,
            ) {
              store.completeRemoval(putAndReplaceB1ThenB2(store));
              return store.pendingRemovals();
            });

            expectSinglePending(pending, oldTagB2, newRecordB2());
            expect(readTagStatuses(path), [
              (newTag, 1),
              (oldTagB2, 0),
              (newTagB2, 2),
            ]);
          });
        });
      });
    });

    group('Given: 保留中の新行を put で更新した後', () {
      group('When: 状態遷移 (completeRemoval(queueId) を呼ぶ)', () {
        test('[Edge] T-WDV-CRM-07: 新行は put した値のまま current (1) になる', () async {
          await withDbPath((String path) async {
            final MappingRecord? got = await withStore(path, (
              SqliteStore store,
            ) {
              store.put(oldRecord());
              final int queueId = store.replace(newRecord());
              store.put(newRecord2());
              store.completeRemoval(queueId);
              return store.get('b1', 'a1');
            });

            expect(got, newRecord2());
            expect(readTagStatuses(path), [(newTag2, 1)]);
          });
        });
      });
    });

    group('Given: completeRemoval の対象が無い状態 (未知 / 完了済み / 取り消し済みの queueId)', () {
      group('When: エッジケース (completeRemoval を呼ぶ)', () {
        for (final (branch, label, setUp) in _noOpCompleteCases) {
          test('[Edge] T-WDV-CRM-08-$branch: $label では何も変わらず例外も出ない', () async {
            await withDbPath((String path) async {
              final int queueId = await withStore(path, setUp);
              final Tables before = readTables(path);

              await withStore(
                path,
                (SqliteStore store) => store.completeRemoval(queueId),
              );

              expect(readStatusRows(path), before.$1);
              expect(readQueue(path), before.$2);
            });
          });
        }
      });
    });

    group('Given: 2 番目の SQL 文だけがトリガーで失敗する保留がある', () {
      group('When: 異常系 (completeRemoval を呼ぶ)', () {
        test('[Error] T-WDV-CRM-09: DELETE の失敗で最初の文も巻き戻す', () async {
          await withDbPath((String path) async {
            final int queueId = await putOldThenReplace(path);
            rawExecute(
              path,
              'CREATE TRIGGER blocked BEFORE DELETE ON notifications '
              "BEGIN SELECT RAISE(ABORT, 'blocked'); END",
            );
            final Tables before = readTables(path);

            await withStore(path, (SqliteStore store) {
              expect(
                () => store.completeRemoval(queueId),
                throwsStorageFailure(_completeFailure, 'blocked'),
              );
            });

            expect(readStatusRows(path), before.$1);
            expect(readQueue(path), before.$2);
          });
        });
      });
    });

    group('Given: 開いた後に replacement_queue テーブルが削除され SQL が失敗する', () {
      group('When: 異常系 (completeRemoval を呼ぶ)', () {
        test(
          '[Error] T-WDV-CRM-10: "$_completeFailure" で始まる StorageException を投げる',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                rawExecute(path, 'DROP TABLE replacement_queue');

                expect(
                  () => store.completeRemoval(1),
                  throwsStorageFailure(_completeFailure, 'replacement_queue'),
                );
              });
            });
          },
        );
      });
    });

    group('Given: 保留のキュー行の old_id が整数でない (外部の書き込み, 外部キー無効)', () {
      group('When: 異常系 (completeRemoval を呼ぶ)', () {
        for (final (branch, literal, reason) in _nonIntegerOldIdCases) {
          test(
            '[Error] T-WDV-CRM-11-$branch: old_id が $literal なら "$reason" を含む読み取り失敗になり、DB は変わらない',
            () async {
              await withDbPath((String path) async {
                final int queueId = await putOldThenReplace(path);
                rawExecute(
                  path,
                  'UPDATE replacement_queue SET old_id = $literal',
                );
                final List<int> bytesBefore = File(path).readAsBytesSync();

                await withStore(path, (SqliteStore store) {
                  expect(
                    () => store.completeRemoval(queueId),
                    throwsStorageFailure(
                      'Failed to read the mapping: ',
                      reason,
                    ),
                  );
                });

                expect(File(path).readAsBytesSync(), bytesBefore);
              });
            },
          );
        }
      });
    });
  });

  // SqliteStore.purgeCompletedQueue: deletes the queue rows of finished removals.
  group('T-WDV-PCQ: purgeCompletedQueue', () {
    group('Given: 完了済みのキュー行がある', () {
      group('When: 状態遷移 (purgeCompletedQueue を呼ぶ)', () {
        test('[Normal] T-WDV-PCQ-01: 完了済みの行だけを消して 1 を返し、notifications は PND の 1 行が残る', () async {
          await withDbPath((String path) async {
            final int purged = await withStore(path, (SqliteStore store) {
              putReplaceComplete(store);
              return store.purgeCompletedQueue();
            });

            expect(purged, 1);
            expect(readQueue(path), isEmpty);
            expect(readTagStatuses(path), [(newTag, 1)]);
          });
        });
      });
    });

    group('Given: 未完了の置換だけがある', () {
      group('When: エッジケース (purgeCompletedQueue を呼ぶ)', () {
        test(
          '[Edge] T-WDV-PCQ-02: 0 を返し、キューの行は変わらず pendingRemovals() は 1 件を返す',
          () async {
            await withDbPath((String path) async {
              await putOldThenReplace(path);
              final List<(int, int, int?)> queueBefore = readQueue(path);

              final (
                int purged,
                List<PendingRemoval> pending,
              ) = await withStore(
                path,
                (SqliteStore store) =>
                    (store.purgeCompletedQueue(), store.pendingRemovals()),
              );

              expect(purged, 0);
              expect(readQueue(path), queueBefore);
              expectSinglePending(pending, oldTag, newRecord());
            });
          },
        );
      });
    });

    group('Given: 完了済みと未完了が混在する', () {
      group('When: エッジケース (purgeCompletedQueue を呼ぶ)', () {
        test(
          '[Edge] T-WDV-PCQ-03: 完了済みの 1 件だけを消して 1 を返し、未完了 (b2) は残る',
          () async {
            await withDbPath((String path) async {
              final (
                int purged,
                List<PendingRemoval> pending,
              ) = await withStore(path, (SqliteStore store) {
                putReplaceComplete(store);
                store.put(recordB2(oldTagB2, '2026-11-22T12:30:00+09:00'));
                store.replace(newRecordB2());
                return (store.purgeCompletedQueue(), store.pendingRemovals());
              });

              expect(purged, 1);
              expect(readQueue(path).map((r) => (r.$2, r.$3)).toList(), [
                (readId(path, newTagB2), readId(path, oldTagB2)),
              ]);
              expectSinglePending(pending, oldTagB2, newRecordB2());
            });
          },
        );
      });
    });

    group('Given: キューが空', () {
      group('When: エッジケース (purgeCompletedQueue を呼ぶ)', () {
        test('[Edge] T-WDV-PCQ-04: 0 を返し、例外も出ない', () async {
          await withDbPath((String path) async {
            final int purged = await withStore(
              path,
              (SqliteStore store) => store.purgeCompletedQueue(),
            );

            expect(purged, 0);
          });
        });
      });
    });

    group('Given: 開いた後に replacement_queue テーブルが削除され SQL が失敗する', () {
      group('When: 異常系 (purgeCompletedQueue を呼ぶ)', () {
        test('[Error] T-WDV-PCQ-05: "Failed to purge the replacement queue: " で始まる StorageException を投げる', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              rawExecute(path, 'DROP TABLE replacement_queue');

              expect(
                store.purgeCompletedQueue,
                throwsStorageFailure(
                  'Failed to purge the replacement queue: ',
                  'replacement_queue',
                ),
              );
            });
          });
        });
      });
    });
  });
}
