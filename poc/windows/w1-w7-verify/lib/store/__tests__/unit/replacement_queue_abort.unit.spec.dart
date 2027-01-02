// src: lib/store/__tests__/unit/replacement_queue_abort.unit.spec.dart
// @(#) : unit tests for SqliteStore.abortReplacement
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

/// Failure message prefix of `abortReplacement`.
const String _abortFailure = 'Failed to abort the replacement: ';

// tables

/// Calls without a matching queue row: (ID branch, label, setup returning the
/// queueId passed to `abortReplacement`).
final List<(String, String, int Function(SqliteStore))> _noQueueRowCases = [
  ('01', '未知の queueId 9999', _pendingThenId(9999)),
  ('02', 'queueId 0', _pendingThenId(0)),
  ('03', 'queueId -1', _pendingThenId(-1)),
  (
    '04',
    '再 replace で取り消された 1 回目の queueId',
    (SqliteStore store) {
      store.put(oldRecord());
      final int first = store.replace(newRecord());
      store.replace(newRecord2());
      return first;
    },
  ),
  (
    '05',
    'abort 済みの queueId (2 回目の呼び出し)',
    (SqliteStore store) {
      store.put(oldRecord());
      final int queueId = store.replace(newRecord());
      store.abortReplacement(queueId);
      return queueId;
    },
  ),
];

/// Non-integer `old_id` values: (ID branch, SQL literal).
const List<(String, String)> _nonIntegerOldIdCases = [
  ('01', "'abc'"),
  ('02', "x'01'"),
];

// functions

/// Returns a setup that leaves one pending replacement and yields [queueId].
int Function(SqliteStore) _pendingThenId(int queueId) => (SqliteStore store) {
  store.put(oldRecord());
  store.replace(newRecord());
  return queueId;
};

/// Puts [oldRecord], replaces it with [newRecord] and aborts the replacement,
/// then runs [read] on the same store (a new DB at [path]).
///
/// Returns the value of [read].
Future<T> _readAfterAbort<T>(String path, T Function(SqliteStore store) read) =>
    withStore(path, (SqliteStore store) {
      store.put(oldRecord());
      store.abortReplacement(store.replace(newRecord()));
      return read(store);
    });

/// Completes a replacement, aborts the same (completed) queue row, then runs
/// [read] on the same store.
///
/// Returns the value of [read].
Future<T> _readAfterStaleAbort<T>(
  String path,
  T Function(SqliteStore store) read,
) => withStore(path, (SqliteStore store) {
  store.abortReplacement(putReplaceComplete(store));
  return read(store);
});

/// Puts OLD, replaces it with PND and then PN2 on a new DB at [path], and aborts
/// the second replacement.
Future<void> _replaceTwiceThenAbortSecond(String path) =>
    withStore(path, (SqliteStore store) {
      store.put(oldRecord());
      store.replace(newRecord());
      store.abortReplacement(store.replace(newRecord2()));
    });

// test body

void main() {
  // SqliteStore.abortReplacement: deletes the pending row and restores the old one.
  group('T-WDV-ABR: abortReplacement', () {
    group('Given: 保留を abortReplacement した後 (T-06-06, SCH-R-010)', () {
      group('When: 状態遷移 (abortReplacement(queueId) を呼ぶ)', () {
        // T-06-06-01
        test('[Normal] T-WDV-ABR-01: 新行 (PND) は notifications から消える', () async {
          await withDbPath((String path) async {
            await _readAfterAbort(path, (SqliteStore store) {});

            expect(readStatusRows(path).map((r) => r.$2).toList(), [oldTag]);
          });
        });

        // T-06-06-02
        test('[Normal] T-WDV-ABR-02: replacement_queue の行は残らない', () async {
          await withDbPath((String path) async {
            await _readAfterAbort(path, (SqliteStore store) {});

            expect(readQueue(path), isEmpty);
          });
        });

        // T-06-06-03
        test('[Normal] T-WDV-ABR-03: 旧行 (OLD) は current (1) に戻る', () async {
          await withDbPath((String path) async {
            await _readAfterAbort(path, (SqliteStore store) {});

            expect(readStatus(path, oldTag), 1);
          });
        });

        // T-06-06-04
        test('[Normal] T-WDV-ABR-04: get は旧行 (OLD) の値を返す', () async {
          await withDbPath((String path) async {
            final MappingRecord? got = await _readAfterAbort(
              path,
              (SqliteStore store) => store.get('b1', 'a1'),
            );

            expect(got, oldRecord());
          });
        });

        // T-06-06-05
        test('[Normal] T-WDV-ABR-05: pendingRemovals() は空のリストを返す', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> got = await _readAfterAbort(
              path,
              (SqliteStore store) => store.pendingRemovals(),
            );

            expect(got, isEmpty);
          });
        });
      });
    });

    // fix: abort guard
    group('Given: 完了済みの queueId', () {
      group('When: エッジケース (abortReplacement を呼ぶ)', () {
        test(
          '[Edge] T-WDV-ABR-06: PND は current (1) のまま残り、get は PND を返す',
          () async {
            await withDbPath((String path) async {
              final MappingRecord? got = await _readAfterStaleAbort(
                path,
                (SqliteStore store) => store.get('b1', 'a1'),
              );

              expect(readStatus(path, newTag), 1);
              expect(got, newRecord());
            });
          },
        );

        test('[Edge] T-WDV-ABR-07: 完了済みの queue 行 (old_id NULL) は残り、notifications は 1 行', () async {
          await withDbPath((String path) async {
            await _readAfterStaleAbort(path, (SqliteStore store) {});

            expect(readQueue(path).map((r) => r.$3).toList(), [null]);
            expect(readStatusRows(path), hasLength(1));
          });
        });
      });
    });

    // fix: abort guard
    group('Given: 該当するキュー行が無い queueId', () {
      group('When: エッジケース (abortReplacement を呼ぶ)', () {
        for (final (branch, label, setUp) in _noQueueRowCases) {
          test('[Edge] T-WDV-ABR-08-$branch: $label では何も変わらず例外も出ない', () async {
            await withDbPath((String path) async {
              final int queueId = await withStore(path, setUp);
              final Tables before = readTables(path);

              await withStore(
                path,
                (SqliteStore store) => store.abortReplacement(queueId),
              );

              expect(readStatusRows(path), before.$1);
              expect(readQueue(path), before.$2);
            });
          });
        }
      });
    });

    group('Given: 2 件の保留のうち 1 件を abort する (T-06-10)', () {
      group('When: 状態遷移 (b1/a1 の queueId で abortReplacement を呼ぶ)', () {
        // T-06-10-01
        test(
          '[Normal] T-WDV-ABR-09: b1 は旧行に戻り、b2/a2 の新行は pending (2) のまま',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.abortReplacement(putAndReplaceB1ThenB2(store));
              });

              expect(readTagStatuses(path), [
                (oldTag, 1),
                (oldTagB2, 0),
                (newTagB2, 2),
              ]);
            });
          },
        );
      });
    });

    group('Given: 2 回 replace した (PND は取り消し済み、PN2 が pending)', () {
      group('When: 状態遷移 (2 回目の queueId で abortReplacement を呼ぶ)', () {
        test('[Edge] T-WDV-ABR-10: 旧行 (OLD) は current (1) に戻る', () async {
          await withDbPath((String path) async {
            await _replaceTwiceThenAbortSecond(path);

            expect(readStatus(path, oldTag), 1);
          });
        });

        test('[Edge] T-WDV-ABR-11: 新行 (PND, PN2) は残らない', () async {
          await withDbPath((String path) async {
            await _replaceTwiceThenAbortSecond(path);

            expect(readStatusRows(path).map((r) => r.$2).toList(), [oldTag]);
          });
        });

        test('[Edge] T-WDV-ABR-12: replacement_queue は空になる', () async {
          await withDbPath((String path) async {
            await _replaceTwiceThenAbortSecond(path);

            expect(readQueue(path), isEmpty);
          });
        });
      });
    });

    group('Given: 2 番目の SQL 文だけがトリガーで失敗する保留がある', () {
      group('When: 異常系 (abortReplacement を呼ぶ)', () {
        test('[Error] T-WDV-ABR-13: UPDATE の失敗で最初の文も巻き戻す', () async {
          await withDbPath((String path) async {
            final int queueId = await putOldThenReplace(path);
            rawExecute(
              path,
              'CREATE TRIGGER blocked BEFORE UPDATE ON notifications '
              "BEGIN SELECT RAISE(ABORT, 'blocked'); END",
            );
            final Tables before = readTables(path);

            await withStore(path, (SqliteStore store) {
              expect(
                () => store.abortReplacement(queueId),
                throwsStorageFailure(_abortFailure, 'blocked'),
              );
            });

            expect(readStatusRows(path), before.$1);
            expect(readQueue(path), before.$2);
          });
        });
      });
    });

    group('Given: 開いた後に replacement_queue テーブルが削除され SQL が失敗する', () {
      group('When: 異常系 (abortReplacement を呼ぶ)', () {
        test(
          '[Error] T-WDV-ABR-14: "$_abortFailure" で始まる StorageException を投げる',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                rawExecute(path, 'DROP TABLE replacement_queue');

                expect(
                  () => store.abortReplacement(1),
                  throwsStorageFailure(_abortFailure, 'replacement_queue'),
                );
              });
            });
          },
        );
      });
    });

    group('Given: 保留のキュー行の old_id が整数でない (外部の書き込み, 外部キー無効)', () {
      group('When: 異常系 (abortReplacement を呼ぶ)', () {
        for (final (branch, literal) in _nonIntegerOldIdCases) {
          test(
            '[Error] T-WDV-ABR-15-$branch: old_id が $literal なら読み取り失敗の StorageException を投げ、DB は変わらない',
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
                    () => store.abortReplacement(queueId),
                    throwsStorageFailure(
                      'Failed to read the mapping: ',
                      'old_id',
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
}
