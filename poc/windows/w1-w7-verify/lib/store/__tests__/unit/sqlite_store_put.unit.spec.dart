// src: lib/store/__tests__/unit/sqlite_store_put.unit.spec.dart
// @(#) : unit tests for SqliteStore.put
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/store/sqlite_store.dart';

// helpers
import '../fake_database.dart';
import '../store_helpers.dart';

// internal helpers

// constants

/// A UTC `registeredAt`, for the cases where the store converts it to local time.
final DateTime _utcRegisteredAt = DateTime.utc(2026, 11, 22);

// functions

/// Record for the key (b1, a1) with [_utcRegisteredAt] and a Tag differing from
/// [sampleRecord].
MappingRecord _utcRegisteredRecord() => MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: '20261122090000-a1b2c3d4-cccccccccccccccc',
  at: DateTime.parse('2026-11-22T12:00:00+09:00'),
  title: 't1',
  registeredAt: _utcRegisteredAt,
);

/// Writes [_utcRegisteredRecord] with `put`.
void _putUtcRegistered(SqliteStore store) => store.put(_utcRegisteredRecord());

/// Puts [sampleRecord], then replaces it with [_utcRegisteredRecord].
void _replaceUtcRegistered(SqliteStore store) {
  store.put(sampleRecord());
  store.replace(_utcRegisteredRecord());
}

/// Record of the key (b2, a2) that reuses the Tag of [sampleRecord]
/// (UNIQUE (group_name, tag) violation).
MappingRecord _duplicateTagRecord() =>
    sampleRecord(batchId: 'b2', alarmId: 'a2', title: 't4');

// tables

/// Methods that write `registered_at`: (ID branch, method, write).
final List<(String, String, void Function(SqliteStore))> _utcWriteCases = [
  ('01', 'put', _putUtcRegistered),
  ('02', 'replace', _replaceUtcRegistered),
];

/// Accepted boundary values: (ID branch, title, record).
final List<(String, String, MappingRecord)> _boundaryRecordCases = [
  ('01', 'title が空文字', sampleRecord(title: '')),
  ('02', 'title が引用符と ; を含む', sampleRecord(title: "a'b\"c; DROP TABLE x;--")),
  (
    '03',
    'batchId と alarmId が空白 1 文字',
    sampleRecord(batchId: ' ', alarmId: ' '),
  ),
  ('04', 'at がマイクロ秒付き', sampleRecord(at: '2026-11-22T12:00:00.123456+09:00')),
];

/// Records the schema rejects on insert: (ID branch, title, record).
final List<(String, String, MappingRecord)> _invalidRecordCases = [
  ('01', 'batchId が空文字 (仕様 3.3)', sampleRecord(batchId: '')),
  ('02', 'alarmId が空文字 (仕様 3.3)', sampleRecord(alarmId: '')),
  ('03', 'Tag が 39 文字 (db-migration.md 2.2)', sampleRecord(tag: 'a' * 39)),
  ('04', 'Tag が 41 文字 (db-migration.md 2.2)', sampleRecord(tag: 'a' * 41)),
  ('05', 'Tag が空文字 (db-migration.md 2.2)', sampleRecord(tag: '')),
];

/// Tags the schema rejects when an existing row is updated: (ID branch, title, tag).
final List<(String, String, String)> _invalidUpdateTagCases = [
  ('01', '39 文字', 'a' * 39),
  ('02', '41 文字', 'a' * 41),
  ('03', '空文字', ''),
  ('04', 'b1 / a2 の Tag (UNIQUE 違反)', otherKeyRecord().tag),
];

// test body

void main() {
  // SqliteStore.put: inserts the record of a new key or updates the current row
  // of an existing key, in one transaction.
  group('T-WDV-PUT: SqliteStore.put', () {
    // Column formats of the inserted row.
    group('Given: 新規の項目 (SCH-DD-02)', () {
      group('When: 正常系 (put する)', () {
        test('[Normal] T-WDV-PUT-01: notifications.group_name に kallr を入れる (SCH-DD-02)', () async {
          await withDbPath((String path) async {
            await withStore(
              path,
              (SqliteStore store) => store.put(sampleRecord()),
            );

            expect(readNotificationColumn(path, 'group_name'), 'kallr');
          });
        });

        test('[Normal] T-WDV-PUT-02: notifications.at を UTC の ISO 8601 で保存する (SCH-DD-02)', () async {
          await withDbPath((String path) async {
            await withStore(
              path,
              (SqliteStore store) => store.put(sampleRecord()),
            );

            expect(
              readNotificationColumn(path, 'at'),
              '2026-11-22T03:00:00.000Z',
            );
          });
        });
      });
    });

    group(
      'Given: registeredAt が 2026-11-22T09:00:00 (ローカル) の項目 (SCH-DD-04)',
      () {
        group('When: 正常系 (put して get(b1, a1) を呼ぶ)', () {
          test('[Normal] T-WDV-PUT-03: registered_at をオフセット無しのローカル日時で保存し、ローカルのまま返す (SCH-DD-04)', () async {
            await withDbPath((String path) async {
              final MappingRecord? found = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(sampleRecord());
                return store.get('b1', 'a1');
              });

              expect(
                readNotificationColumn(path, 'registered_at'),
                '2026-11-22T09:00:00.000',
              );
              expect(found!.registeredAt.isUtc, isFalse);
            });
          });
        });
      },
    );

    group('Given: registeredAt が UTC の項目 (SCH-DD-04)', () {
      group('When: 正常系 (書き込んで notifications の行を直接読む)', () {
        for (final (branch, method, write) in _utcWriteCases) {
          test('[Normal] T-WDV-PUT-04-$branch: $method は registered_at を '
              'Z の無いローカル日時にして保存する (SCH-DD-04)', () async {
            await withDbPath((String path) async {
              await withStore(path, write);

              // The newest row is the one written with the UTC value.
              final String stored = readNotificationRows(path).last.$6;
              // Fails an unconverted UTC value even where the zone is UTC.
              expect(stored, isNot(endsWith('Z')));
              expect(stored, _utcRegisteredAt.toLocal().toIso8601String());
            });
          });
        }
      });
    });

    group('Given: 受理される境界値の項目', () {
      group('When: エッジケース (put して get を呼ぶ)', () {
        for (final (branch, title, record) in _boundaryRecordCases) {
          test('[Edge] T-WDV-PUT-05-$branch: $title でも、同じ値のまま返す', () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.put(record);

                expect(store.get(record.batchId, record.alarmId), record);
              });
            });
          });
        }
      });
    });

    // A put on an existing key updates the row in place.
    group(
      'Given: b1 / a1 を put 済みで、同じキーに別の tag・at・title で put する (SCH-R-025)',
      () {
        group('When: 正常系 (get(b1, a1) を呼ぶ)', () {
          test('[Normal] T-WDV-PUT-06: 2 回目の値で上書きされる (SCH-R-025)', () async {
            await withDbPath((String path) async {
              final MappingRecord? found = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(sampleRecord());
                store.put(overwritingRecord());
                return store.get('b1', 'a1');
              });

              expect(found, overwritingRecord());
            });
          });
        });
      },
    );

    group('Given: b1 / a1 を put 済みで notifications.id を控えた (SCH-R-025)', () {
      group('When: 正常系 (同じキーに別の tag で put する)', () {
        test(
          '[Normal] T-WDV-PUT-07: 上書きでも notifications.id は変わらない (SCH-R-025)',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.put(sampleRecord());
              });
              final Object? idBefore = readNotificationColumn(path, 'id');

              await withStore(
                path,
                (SqliteStore store) => store.put(overwritingRecord()),
              );

              expect(readNotificationColumn(path, 'id'), idBefore);
            });
          },
        );
      });
    });

    group(
      'Given: b1 / a1 が Tag T1 で put 済み (同じキー・同じ Tag で title だけ変えて put)',
      () {
        group('When: エッジケース (同じ Tag のまま title を t2 にして put する)', () {
          test('[Edge] T-WDV-PUT-08: 自分自身の Tag との重複は UNIQUE 違反にならず、get の title が t2 になる', () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.put(sampleRecord());

                expect(
                  () => store.put(sampleRecord(title: 't2')),
                  returnsNormally,
                );
                expect(store.get('b1', 'a1'), sampleRecord(title: 't2'));
              });
            });
          });
        });
      },
    );

    group('Given: b1 / a1 が pending の行を持つ (put の後に replace)', () {
      group('When: 正常系 (同じキーに別の tag・at・title で put する)', () {
        test('[Normal] T-WDV-PUT-09: pending の行を id を変えずに上書きし、notify_status は 2 のままになる', () async {
          await withDbPath((String path) async {
            await withStore(path, putThenReplace);
            final rowsBefore = readStatusRows(path);

            await withStore(
              path,
              (SqliteStore store) => store.put(putOnPendingRecord()),
            );

            expect(rowsBefore, [
              (1, sampleRecord().tag, 0),
              (2, overwritingRecord().tag, 2),
            ]);
            expect(readStatusRows(path), [
              (1, sampleRecord().tag, 0),
              (2, putOnPendingRecord().tag, 2),
            ]);
          });
        });

        test('[Normal] T-WDV-PUT-10: キューの行は残り、pendingRemovals の record は put した値になる', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              final int queueId = putThenReplace(store);

              store.put(putOnPendingRecord());

              expect(
                store.pendingRemovals().map(
                  (PendingRemoval p) => (p.queueId, p.oldTag, p.record),
                ),
                [(queueId, sampleRecord().tag, putOnPendingRecord())],
              );
            });
          });
        });

        test(
          '[Normal] T-WDV-PUT-11: 上書き前の pending の tag は tags() から消える',
          () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                putThenReplace(store);

                store.put(putOnPendingRecord());

                expect(store.tags(), {
                  sampleRecord().tag,
                  putOnPendingRecord().tag,
                });
              });
            });
          },
        );
      });
    });

    group('Given: b1 / a1 に superseded の行だけがある', () {
      group('When: 正常系 (別の Tag で同じキーに put する)', () {
        test(
          '[Normal] T-WDV-PUT-12: superseded の行を残し、新しい current の行を追加する',
          () async {
            await withDbPath((String path) async {
              await withStore(path, leaveOnlySupersededRow);

              await withStore(
                path,
                (SqliteStore store) => store.put(putOnPendingRecord()),
              );

              expect(readStatusRows(path), [
                (1, sampleRecord().tag, 0),
                (3, putOnPendingRecord().tag, 1),
              ]);
            });
          },
        );
      });

      group('When: 異常系 (superseded の行の Tag を再利用して put する)', () {
        test(
          '[Error] T-WDV-PUT-13: 保存失敗の StorageException を投げ、行は変わらない',
          () async {
            await withDbPath((String path) async {
              await withStore(path, leaveOnlySupersededRow);
              final rowsBefore = readStatusRows(path);

              await withStore(path, (SqliteStore store) {
                expect(() => store.put(sampleRecord()), throwsSaveFailure);
              });

              expect(readStatusRows(path), rowsBefore);
            });
          },
        );
      });
    });

    // Rejected writes leave the table as it was.
    group('Given: b1 / a1 が Tag T1 を持つ状態 (SCH-R-025, SCH-R-026)', () {
      group('When: 異常系 (b2 / a2 を同じ Tag T1 で put して失敗した後)', () {
        test('[Error] T-WDV-PUT-14: 保存失敗の StorageException を投げ、b1 / a1 の行は全項目そのままで b2 / a2 の行は作られず、続けて有効な put ができる (SCH-R-025, SCH-R-026)', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              store.put(sampleRecord());
              final rowsBefore = readNotificationRows(path);

              expect(() => store.put(_duplicateTagRecord()), throwsSaveFailure);

              expect(store.get('b1', 'a1'), sampleRecord());
              expect(store.get('b2', 'a2'), isNull);
              expect(store.all(), [sampleRecord()]);
              expect(readNotificationRows(path), rowsBefore);
              expect(rowsBefore.length, 1);

              // The failed put left no open transaction: a valid put succeeds.
              final MappingRecord valid = sampleRecord(
                batchId: 'b2',
                alarmId: 'a2',
                tag: '20261122090000-a1b2c3d4-bbbbbbbbbbbbbbbb',
              );
              store.put(valid);
              expect(store.all(), unorderedEquals([sampleRecord(), valid]));
            });
          });
        });
      });
    });

    group('Given: スキーマの制約に反する新規の項目', () {
      group('When: 異常系 (put して失敗した後)', () {
        for (final (branch, title, record) in _invalidRecordCases) {
          test(
            '[Error] T-WDV-PUT-15-$branch: $title なら保存失敗の StorageException を投げ、'
            'notifications に行は作られない (SCH-R-026)',
            () async {
              await withDbPath((String path) async {
                await withStore(path, (SqliteStore store) {
                  expect(() => store.put(record), throwsSaveFailure);

                  expect(store.all(), isEmpty);
                });
                expect(readNotificationRows(path), isEmpty);
              });
            },
          );
        }
      });
    });

    group('Given: b1 / a1 と b1 / a2 を put 済み (UPDATE の経路)', () {
      group('When: 異常系 (b1 / a1 に受理されない Tag で put する)', () {
        for (final (branch, title, tag) in _invalidUpdateTagCases) {
          test(
            '[Error] T-WDV-PUT-16-$branch: Tag が $title なら保存失敗の StorageException を投げ、'
            '2 行とも変わらない (SCH-R-026)',
            () async {
              await withDbPath((String path) async {
                await withStore(path, (SqliteStore store) {
                  store.put(sampleRecord());
                  store.put(otherKeyRecord());
                });
                final rowsBefore = readNotificationRows(path);

                await withStore(path, (SqliteStore store) {
                  expect(
                    () => store.put(sampleRecord(tag: tag, title: 'changed')),
                    throwsSaveFailure,
                  );
                });

                expect(rowsBefore, hasLength(2));
                expect(readNotificationRows(path), rowsBefore);
              });
            },
          );
        }
      });
    });

    group('Given: UPDATE が SqliteException で失敗する (fake Database)', () {
      group('When: 異常系 (put する)', () {
        test('[Error] T-WDV-PUT-17: 保存失敗の StorageException を投げ、INSERT せず ROLLBACK する', () {
          final FakeDatabase fake = FakeDatabase(
            failOn: failOn({'UPDATE': blocked('update blocked')}),
          );
          final SqliteStore store = SqliteStore.fromDatabase(fake);

          expect(
            () => store.put(sampleRecord()),
            throwsA(
              isStorageException('Failed to save the mapping: update blocked'),
            ),
          );
          expect(writePath(fake), ['BEGIN', 'UPDATE', 'ROLLBACK']);
        });
      });
    });
  });
}
