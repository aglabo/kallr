// src: lib/store/__tests__/unit/replacement_queue.unit.spec.dart
// @(#) : unit tests for SqliteStore.replace and SqliteStore.pendingRemovals
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/store/sqlite_store.dart';

// helpers
import '../replacement_queue_helpers.dart';
import '../store_helpers.dart';

// internal helpers

// constants

/// Failure message prefix of `replace`.
const String _replaceFailure = 'Failed to replace the mapping: ';

// tables

/// Status of each row right after `replace`: (ID branch, row name, Tag, status).
const List<(String, String, String, int)> _statusAfterReplaceCases = [
  ('01', '新行 (PND)', newTag, 2),
  ('02', '旧行 (OLD)', oldTag, 0),
];

/// Keys without a current row: (ID branch, label, setup, replacing record,
/// `notifications` rows left by the setup).
final List<
  (
    String,
    String,
    void Function(SqliteStore),
    MappingRecord,
    List<(int, String, int)>,
  )
>
_noCurrentRowCases = [
  ('01', '行が無い (T-06-13)', (SqliteStore store) {}, newRecord(), []),
  (
    '02',
    'superseded の行だけがある (put, replace, remove)',
    leaveOnlySupersededRow,
    putOnPendingRecord(),
    [(1, sampleRecord().tag, 0)],
  ),
];

/// Tags colliding with a settled key: (ID branch, label, records put first,
/// Tag of the replacing record).
final List<(String, String, List<MappingRecord>, String)>
_settledCollisionCases = [
  (
    '01',
    '別のキー b9/a9 の Tag (T-06-07, SCH-R-026)',
    [_recordB9(newTag), oldRecord()],
    newTag,
  ),
  ('02', '旧行と同じ Tag (T-06-08, SCH-R-026)', [oldRecord()], oldTag),
];

/// Tags colliding on a pending key: (ID branch, owner of the Tag, Tag).
const List<(String, String, String)> _pendingCollisionCases = [
  ('01', 'b9/a9', newTag2),
  ('02', '旧行 (OLD)', oldTag),
];

/// Tag lengths just outside the CHECK `length(tag) = 40`: (ID branch, length).
const List<(String, int)> _invalidTagLengthCases = [('01', 39), ('02', 41)];

/// Ways to leave the pending row without a queued old row: (ID branch, label, SQL).
const List<(String, String, String)> _noQueuedOldRowCases = [
  ('01', 'キュー行が無い', 'DELETE FROM replacement_queue'),
  ('02', 'old_id が NULL', 'UPDATE replacement_queue SET old_id = NULL'),
];

/// Corrupt columns read by `pendingRemovals`: (ID branch, tag of the corrupted
/// row, column, SQL literal, reason in the message). OLD rows come first.
final List<(String, String, String, String, String)> _corruptColumnCases = [
  ('01', oldTag, 'tag', 'zeroblob(40)', 'old_tag'),
  ('02', oldTag, 'group_name', "x'6b'", 'old_group'),
  ('03', newTag, 'batch_id', "x'6231'", 'batch_id'),
  ('04', newTag, 'alarm_id', "x'6131'", 'alarm_id'),
  ('05', newTag, 'tag', 'zeroblob(40)', 'tag'),
  ('06', newTag, 'at', "x'78'", 'at'),
  ('07', newTag, 'title', "x'7431'", 'title'),
  ('08', newTag, 'registered_at', "x'78'", 'registered_at'),
  ('09', newTag, 'at', "'x'", 'at'),
  ('10', newTag, 'registered_at', "'x'", 'registered_at'),
  ('11', oldTag, 'tag', "CAST(x'${'ff' * 40}' AS TEXT)", 'not valid UTF-8'),
  ('12', oldTag, 'group_name', "CAST(x'ff' AS TEXT)", 'not valid UTF-8'),
  ('13', newTag, 'title', "CAST(x'ff' AS TEXT)", 'not valid UTF-8'),
];

// functions

/// Record of the key (b9, a9) that already holds [tag], used by the collision cases.
MappingRecord _recordB9(String tag) => MappingRecord(
  batchId: 'b9',
  alarmId: 'a9',
  tag: tag,
  at: DateTime.parse('2026-11-22T15:00:00+09:00'),
  title: 'b9',
  registeredAt: DateTime.parse('2026-11-22T09:00:00'),
);

/// Record of the key (b1, a1) with [tag], used as the failing replacement.
MappingRecord _failingRecord(String tag) =>
    queueRecord(tag, '2026-11-22T14:00:00+09:00', '新2');

/// Puts [oldRecord], replaces it with [newRecord], then replaces again with
/// [newRecord2] while PND is still pending.
///
/// Returns the values of the first and the second `replace`.
Future<(int, int)> _replaceTwice(String path) =>
    withStore(path, (SqliteStore store) {
      store.put(oldRecord());
      final int first = store.replace(newRecord());
      return (first, store.replace(newRecord2()));
    });

/// Puts [oldRecord], replaces it with [newRecord], then runs [read] on the
/// same store, so the lookups see the state right after `replace`.
///
/// Returns the value of [read].
Future<T> _readAfterReplace<T>(
  String path,
  T Function(SqliteStore store) read,
) => withStore(path, (SqliteStore store) {
  store.put(oldRecord());
  store.replace(newRecord());
  return read(store);
});

/// On a new DB at [path]: puts (b9, a9) with PN2's Tag, puts OLD and replaces it
/// with PND, so that the key (b1, a1) is pending.
Future<void> _setUpPendingWithOtherKey(String path) =>
    withStore(path, (SqliteStore store) {
      store.put(_recordB9(newTag2));
      store.put(oldRecord());
      store.replace(newRecord());
    });

/// On a new DB at [path]: puts OLD, replaces it with PND and breaks the queue
/// with the trusted [sql].
Future<void> _setUpPendingWithoutOldRow(String path, String sql) async {
  await putOldThenReplace(path);
  rawExecute(path, sql);
}

/// Runs `replace(record)` on a store at [path] and expects a replace failure
/// naming [reason].
Future<void> _expectReplaceFailure(
  String path,
  MappingRecord record,
  String reason,
) => withStore(path, (SqliteStore store) {
  expect(
    () => store.replace(record),
    throwsStorageFailure(_replaceFailure, reason),
  );
});

/// Like [_expectReplaceFailure], but only swallows the [StorageException], for
/// the cases that check the tables afterwards.
Future<void> _replaceIgnoringFailure(String path, MappingRecord record) =>
    withStore(path, (SqliteStore store) {
      expect(() => store.replace(record), throwsA(isA<StorageException>()));
    });

// test body

void main() {
  // SqliteStore.replace: supersedes the current row and queues the removal of its OS notification.
  group('T-WDV-RPQ: replace', () {
    group('Given: 旧行 (OLD) が current で replace した直後 (SCH-R-009 段階 1, SCH-DD-01)', () {
      group('When: 正常系 (replace(PND) を呼ぶ)', () {
        for (final (branch, row, tag, status) in _statusAfterReplaceCases) {
          test(
            '[Normal] T-WDV-RPQ-01-$branch: $row の notify_status は $status になる',
            () async {
              await withDbPath((String path) async {
                await putOldThenReplace(path);

                expect(readStatus(path, tag), status);
              });
            },
          );
        }

        test(
          '[Normal] T-WDV-RPQ-02: キューに (新行の id, 旧行の id) の 1 行だけが入る',
          () async {
            await withDbPath((String path) async {
              await putOldThenReplace(path);

              expect(readQueue(path).map((r) => (r.$2, r.$3)).toList(), [
                (readId(path, newTag), readId(path, oldTag)),
              ]);
            });
          },
        );

        test('[Normal] T-WDV-RPQ-03: 戻り値はキューの行の id である', () async {
          await withDbPath((String path) async {
            final int queueId = await putOldThenReplace(path);

            expect(readQueue(path).map((r) => r.$1).toList(), [queueId]);
          });
        });
      });

      // T-06-02
      group('When: 正常系 (replace の後に get / all / tags を呼ぶ)', () {
        // T-06-02-01
        test('[Normal] T-WDV-RPQ-04: get(b1, a1) は新行 (PND) を返す', () async {
          await withDbPath((String path) async {
            final MappingRecord? got = await _readAfterReplace(
              path,
              (SqliteStore store) => store.get('b1', 'a1'),
            );

            expect(got, newRecord());
          });
        });

        // T-06-02-02
        test(
          '[Normal] T-WDV-RPQ-05: all() は新行 (PND) だけを返し、旧行 (OLD) を含まない',
          () async {
            await withDbPath((String path) async {
              final List<MappingRecord> got = await _readAfterReplace(
                path,
                (SqliteStore store) => store.all(),
              );

              expect(got, [newRecord()]);
            });
          },
        );

        // T-06-02-03
        test('[Normal] T-WDV-RPQ-06: tags() は OLD と PND の両方を含む', () async {
          await withDbPath((String path) async {
            final Set<String> got = await _readAfterReplace(
              path,
              (SqliteStore store) => store.tags(),
            );

            expect(got, {oldTag, newTag});
          });
        });
      });
    });

    group('Given: 置換する current の行 (b1/a1) が無い (T-06-13)', () {
      group('When: 異常系 (replace を呼ぶ)', () {
        for (final (branch, label, setUp, record, _) in _noCurrentRowCases) {
          // T-06-13-01
          test(
            '[Error] T-WDV-RPQ-07-$branch: $label なら "no current row" の StorageException を投げる',
            () async {
              await withDbPath((String path) async {
                await withStore(path, setUp);

                await withStore(path, (SqliteStore store) {
                  expect(() => store.replace(record), throwsNoCurrentRow);
                });
              });
            },
          );
        }

        for (final (branch, label, setUp, record, rows) in _noCurrentRowCases) {
          // T-06-13-02
          test(
            '[Error] T-WDV-RPQ-08-$branch: $label で失敗した後、notifications とキューは変わらない',
            () async {
              await withDbPath((String path) async {
                await withStore(path, setUp);
                expect(readStatusRows(path), rows);
                expect(readQueue(path), isEmpty);

                await _replaceIgnoringFailure(path, record);

                expect(readStatusRows(path), rows);
                expect(readQueue(path), isEmpty);
              });
            },
          );
        }
      });
    });

    group('Given: 前の置換 (PND) が未完了 (pending) の状態 (T-06-14)', () {
      group('When: エッジケース (replace(PN2) をもう一度呼ぶ)', () {
        // T-06-14-01
        test('[Edge] T-WDV-RPQ-09: 前の置換後の行 (PND) は削除される', () async {
          await withDbPath((String path) async {
            await _replaceTwice(path);

            expect(readStatusRows(path).map((r) => r.$2).toList(), [
              oldTag,
              newTag2,
            ]);
          });
        });

        // T-06-14-02
        test(
          '[Edge] T-WDV-RPQ-10: キューは (PN2 の id, OLD の id) の 1 行だけになる',
          () async {
            await withDbPath((String path) async {
              await _replaceTwice(path);

              expect(readQueue(path).map((r) => (r.$2, r.$3)).toList(), [
                (readId(path, newTag2), readId(path, oldTag)),
              ]);
            });
          },
        );

        // T-06-14-03
        test('[Edge] T-WDV-RPQ-11: OLD は superseded (0) のまま、PN2 は pending (2) で追加される', () async {
          await withDbPath((String path) async {
            await _replaceTwice(path);

            expect(
              (readStatus(path, oldTag), readStatus(path, newTag2)),
              (0, 2),
            );
          });
        });

        // T-06-14-04
        test('[Edge] T-WDV-RPQ-12: 戻り値は新しいキューの行の id で、前回の戻り値より大きい', () async {
          await withDbPath((String path) async {
            final (int first, int second) = await _replaceTwice(path);

            expect(readQueue(path).map((r) => r.$1).toList(), [second]);
            expect(second, greaterThan(first));
          });
        });
      });

      group('When: エッジケース (PND と同じ Tag で replace をもう一度呼ぶ)', () {
        test('[Edge] T-WDV-RPQ-13: pending の行を先に削除するので成功し、OLD と PND の 2 行とキュー 1 行になる', () async {
          await withDbPath((String path) async {
            await putOldThenReplace(path);

            await withStore(
              path,
              (SqliteStore store) => store.replace(_failingRecord(newTag)),
            );

            expect(readTagStatuses(path), [(oldTag, 0), (newTag, 2)]);
            expect(readQueue(path).map((r) => (r.$2, r.$3)).toList(), [
              (readId(path, newTag), readId(path, oldTag)),
            ]);
          });
        });
      });
    });

    group(
      'Given: 完了してキューを purge した後にもう一度 replace する (T-06-11, AUTOINCREMENT)',
      () {
        group('When: 状態遷移 (同じキーを別の Tag で再度 replace する)', () {
          // T-06-11-01
          test(
            '[Normal] T-WDV-RPQ-14: 2 回目の戻り値は 1 回目の queueId より大きい',
            () async {
              await withDbPath((String path) async {
                final (int queueId1, int queueId2) = await withStore(path, (
                  SqliteStore store,
                ) {
                  final int first = putReplaceComplete(store);
                  // Empties the queue: without AUTOINCREMENT the id would be reused.
                  store.purgeCompletedQueue();
                  return (first, store.replace(newRecord2()));
                });

                expect(queueId2, greaterThan(queueId1));
              });
            },
          );
        });
      },
    );

    group('Given: 置換を abortReplacement で取り消した後', () {
      group('When: 状態遷移 (同じキーを再度 replace する)', () {
        test(
          '[Edge] T-WDV-RPQ-15: queueId は取り消した ID より大きく、旧行は OLD のまま',
          () async {
            await withDbPath((String path) async {
              final (
                int first,
                int second,
                List<PendingRemoval> pending,
              ) = await withStore(path, (SqliteStore store) {
                store.put(oldRecord());
                final int id = store.replace(newRecord());
                store.abortReplacement(id);
                final int next = store.replace(newRecord2());
                return (id, next, store.pendingRemovals());
              });

              expect(second, greaterThan(first));
              expectSinglePending(pending, oldTag, newRecord2());
            });
          },
        );
      });
    });

    group('Given: 置換後の Tag が別の行の Tag と衝突する', () {
      group('When: 異常系 (current (1) のキーに衝突する Tag で replace を呼ぶ)', () {
        for (final (branch, label, records, tag) in _settledCollisionCases) {
          // T-06-07-01, T-06-08-01
          test(
            '[Error] T-WDV-RPQ-16-$branch: $label なら UNIQUE の replace 失敗の StorageException を投げる',
            () async {
              await withDbPath((String path) async {
                await withStore(
                  path,
                  (SqliteStore store) => records.forEach(store.put),
                );

                await _expectReplaceFailure(
                  path,
                  _failingRecord(tag),
                  'UNIQUE',
                );
              });
            },
          );
        }

        for (final (branch, label, records, tag) in _settledCollisionCases) {
          // T-06-07-02, T-06-07-03, T-06-08-02
          test(
            '[Error] T-WDV-RPQ-17-$branch: $label で失敗した後、全行が current (1) のままでキューは空',
            () async {
              await withDbPath((String path) async {
                await withStore(
                  path,
                  (SqliteStore store) => records.forEach(store.put),
                );

                await _replaceIgnoringFailure(path, _failingRecord(tag));

                expect(readTagStatuses(path), [
                  for (final MappingRecord r in records) (r.tag, 1),
                ]);
                expect(readQueue(path), isEmpty);
              });
            },
          );
        }
      });

      group('When: 異常系 (pending のキーに衝突する Tag で replace を呼ぶ)', () {
        for (final (branch, owner, tag) in _pendingCollisionCases) {
          test(
            '[Error] T-WDV-RPQ-18-$branch: $owner の Tag なら UNIQUE の replace 失敗の StorageException を投げる',
            () async {
              await withDbPath((String path) async {
                await _setUpPendingWithOtherKey(path);

                await _expectReplaceFailure(
                  path,
                  _failingRecord(tag),
                  'UNIQUE',
                );
              });
            },
          );

          test(
            '[Error] T-WDV-RPQ-19-$branch: $owner の Tag で失敗した後、pending の行・旧行・キュー行は元のまま',
            () async {
              await withDbPath((String path) async {
                await _setUpPendingWithOtherKey(path);
                final Tables before = readTables(path);

                await _replaceIgnoringFailure(path, _failingRecord(tag));

                expect(before.$2, hasLength(1));
                expect(readStatusRows(path), before.$1);
                expect(readQueue(path), before.$2);
              });
            },
          );
        }
      });
    });

    group('Given: 置換後の Tag の長さが 40 でない (db-migration.md 2.2)', () {
      group('When: 異常系 (replace を呼ぶ)', () {
        for (final (branch, length) in _invalidTagLengthCases) {
          test(
            '[Error] T-WDV-RPQ-20-$branch: Tag が $length 文字なら CHECK の replace 失敗になり、OLD は current (1) のまま',
            () async {
              await withDbPath((String path) async {
                await withStore(
                  path,
                  (SqliteStore store) => store.put(oldRecord()),
                );

                await _expectReplaceFailure(
                  path,
                  _failingRecord('a' * length),
                  'CHECK',
                );

                expect(readTagStatuses(path), [(oldTag, 1)]);
                expect(readQueue(path), isEmpty);
              });
            },
          );
        }
      });
    });

    group('Given: replacement_queue への INSERT がトリガーで失敗する', () {
      group('When: 異常系 (replace を呼ぶ)', () {
        test('[Error] T-WDV-RPQ-21: 失敗を投げ、supersede と新行の追加が巻き戻る', () async {
          await withDbPath((String path) async {
            await withStore(
              path,
              (SqliteStore store) => store.put(oldRecord()),
            );
            rawExecute(
              path,
              'CREATE TRIGGER blocked BEFORE INSERT ON replacement_queue '
              "BEGIN SELECT RAISE(ABORT, 'blocked'); END",
            );

            await _expectReplaceFailure(path, newRecord(), 'blocked');

            expect(readTagStatuses(path), [(oldTag, 1)]);
            expect(readQueue(path), isEmpty);
          });
        });
      });
    });

    group('Given: pending の行に、旧行を持つキュー行が無い', () {
      group('When: 異常系 (pending のキーに replace を呼ぶ)', () {
        for (final (branch, label, sql) in _noQueuedOldRowCases) {
          test(
            '[Error] T-WDV-RPQ-22-$branch: $label なら "pending row has no queued old row" の StorageException を投げる',
            () async {
              await withDbPath((String path) async {
                await _setUpPendingWithoutOldRow(path, sql);

                await _expectReplaceFailure(
                  path,
                  newRecord2(),
                  'pending row has no queued old row',
                );
              });
            },
          );

          test(
            '[Error] T-WDV-RPQ-23-$branch: $label で失敗した後、notifications とキューは変わらない',
            () async {
              await withDbPath((String path) async {
                await _setUpPendingWithoutOldRow(path, sql);
                final Tables before = readTables(path);

                await _replaceIgnoringFailure(path, newRecord2());

                expect(readStatusRows(path), before.$1);
                expect(readQueue(path), before.$2);
              });
            },
          );
        }
      });
    });

    group('Given: 保留のキュー行の old_id が整数でない (外部の書き込み, 外部キー無効)', () {
      group('When: 異常系 (replace を呼ぶ)', () {
        test('[Error] T-WDV-RPQ-24: old_id が \'abc\' なら読み取り失敗の StorageException を投げ、DB は変わらない', () async {
          await withDbPath((String path) async {
            await putOldThenReplace(path);
            rawExecute(path, "UPDATE replacement_queue SET old_id = 'abc'");
            final List<int> bytesBefore = File(path).readAsBytesSync();

            await withStore(path, (SqliteStore store) {
              expect(
                () => store.replace(newRecord2()),
                throwsStorageFailure('Failed to read the mapping: ', 'old_id'),
              );
            });

            expect(File(path).readAsBytesSync(), bytesBefore);
          });
        });
      });
    });

    group('Given: 開いた後に replacement_queue テーブルが削除され SQL が失敗する', () {
      group('When: 異常系 (replace を呼ぶ)', () {
        test(
          '[Error] T-WDV-RPQ-25: "$_replaceFailure" で始まる StorageException を投げる',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.put(oldRecord());
                rawExecute(path, 'DROP TABLE replacement_queue');

                expect(
                  () => store.replace(newRecord()),
                  throwsStorageFailure(_replaceFailure, 'replacement_queue'),
                );
              });
            });
          },
        );
      });
    });
  });

  // SqliteStore.pendingRemovals: the unfinished removals in queue order.
  group('T-WDV-PDR: pendingRemovals', () {
    group('Given: 何も保存していない新しい store', () {
      group('When: エッジケース (pendingRemovals を呼ぶ)', () {
        test('[Edge] T-WDV-PDR-01: 空のリストを返す', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> got = await withStore(
              path,
              (SqliteStore store) => store.pendingRemovals(),
            );

            expect(got, isEmpty);
          });
        });
      });
    });

    group('Given: 保留が 1 件ある (T-06-03)', () {
      group('When: 正常系 (pendingRemovals を呼ぶ)', () {
        // T-06-03-01
        test(
          '[Normal] T-WDV-PDR-02: 1 件を返し、queueId・旧行の Tag・Group・置換後の値を持つ',
          () async {
            await withDbPath((String path) async {
              final (int queueId, List<PendingRemoval> got) = await withStore(
                path,
                (SqliteStore store) {
                  store.put(oldRecord());
                  final int id = store.replace(newRecord());
                  return (id, store.pendingRemovals());
                },
              );

              expect(got, [
                PendingRemoval(
                  queueId: queueId,
                  oldTag: oldTag,
                  group: kGroup,
                  record: newRecord(),
                ),
              ]);
            });
          },
        );
      });
    });

    group('Given: 保留が 2 件ある (T-06-04)', () {
      group('When: 正常系 (pendingRemovals を呼ぶ)', () {
        // T-06-04-01
        test(
          '[Normal] T-WDV-PDR-03: b1/a1、b2/a2 の順 (queueId 昇順) で 2 件を返す',
          () async {
            await withDbPath((String path) async {
              final MappingRecord newB2 = recordB2(
                newTagB2,
                '2026-11-22T14:00:00+09:00',
              );
              final List<PendingRemoval> got = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(oldRecord());
                store.put(recordB2(oldTagB2, '2026-11-22T12:30:00+09:00'));
                store.replace(newRecord());
                store.replace(newB2);
                return store.pendingRemovals();
              });

              expect(
                got.map((PendingRemoval p) => (p.oldTag, p.record)).toList(),
                [(oldTag, newRecord()), (oldTagB2, newB2)],
              );
              expect(got[0].queueId, lessThan(got[1].queueId));
            });
          },
        );
      });
    });

    group('Given: b1/a1、b2/a2、b1/a1 の順に replace した', () {
      group('When: エッジケース (pendingRemovals を呼ぶ)', () {
        test('[Edge] T-WDV-PDR-04: 置換し直した b1 が後ろになり、b2、b1 の順で返す', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> got = await withStore(path, (
              SqliteStore store,
            ) {
              putAndReplaceB1ThenB2(store);
              store.replace(newRecord2());
              return store.pendingRemovals();
            });

            expect(got.map((PendingRemoval p) => p.record).toList(), [
              newRecordB2(),
              newRecord2(),
            ]);
          });
        });
      });
    });

    group('Given: 完了済みのキュー行が残っている状態で、同じキーをもう一度 replace する (T-06-12)', () {
      group('When: 状態遷移 (pendingRemovals を呼ぶ)', () {
        // T-06-12-01
        test('[Normal] T-WDV-PDR-05: 完了済みの行は含まれず、2 回目の待機中の 1 件だけを返す', () async {
          await withDbPath((String path) async {
            final List<PendingRemoval> pending = await withStore(path, (
              SqliteStore store,
            ) {
              putReplaceComplete(store);
              store.replace(newRecord2());
              return store.pendingRemovals();
            });

            expectSinglePending(pending, newTag, newRecord2());
          });
        });
      });
    });

    group('Given: 保留の旧行または新行の列が破損した状態', () {
      group('When: 異常系 (pendingRemovals() を呼ぶ)', () {
        for (final (branch, tag, column, literal, reason)
            in _corruptColumnCases) {
          final String row = tag == oldTag ? '旧行' : '新行';
          test(
            '[Error] T-WDV-PDR-06-$branch: $row の $column が $literal なら "$reason" を含む読み取り失敗になり、DB は変わらない',
            () async {
              await withDbPath((String path) async {
                await putOldThenReplace(path);
                // column and literal are trusted SQL fragments of the table.
                final Database db = sqlite3.open(path);
                try {
                  db.execute(
                    'UPDATE notifications SET $column = $literal WHERE tag = ?',
                    [tag],
                  );
                } finally {
                  db.close();
                }
                final List<int> bytesBefore = File(path).readAsBytesSync();

                await withStore(path, (SqliteStore store) {
                  expect(
                    store.pendingRemovals,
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

    group('Given: 開いた後に replacement_queue テーブルが削除され SQL が失敗する', () {
      group('When: 異常系 (pendingRemovals を呼ぶ)', () {
        test('[Error] T-WDV-PDR-07: "Failed to read the mapping: " で始まる StorageException を投げる', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              rawExecute(path, 'DROP TABLE replacement_queue');

              expect(
                store.pendingRemovals,
                throwsStorageFailure(
                  'Failed to read the mapping: ',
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
