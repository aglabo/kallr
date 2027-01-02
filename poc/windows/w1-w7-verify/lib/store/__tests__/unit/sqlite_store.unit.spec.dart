// src: lib/store/__tests__/unit/sqlite_store.unit.spec.dart
// @(#) : unit tests for SqliteStore reads, remove and close (MappingTable)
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
import '../fake_database.dart';
import '../store_helpers.dart';

// internal helpers

// constants

/// Message prefix of a failed read of the mapping table.
const String _readFailurePrefix = 'Failed to read the mapping: ';

/// BLOB literals the schema accepts, by `notifications` column.
const Map<String, String> _blobLiterals = {
  'batch_id': "x'6231'",
  'alarm_id': "x'6131'",
  'tag': 'zeroblob(40)',
  'at': "x'78'",
  'title': "x'7431'",
  'registered_at': "x'78'",
};

/// SQL expression for TEXT that is not valid UTF-8.
const String _invalidUtf8 = "CAST(x'ff' AS TEXT)";

/// SQL expression for 40 characters of invalid UTF-8 TEXT (the `tag` CHECK).
final String _invalidUtf8Tag = "CAST(x'${'ff' * 40}' AS TEXT)";

/// Records that must round-trip through put and get: (ID branch, title, record).
final List<(String, String, MappingRecord)> _roundTripCases = [
  ('01', 'サンプルの項目を同じ値のまま返す (SCH-R-025)', sampleRecord()),
  (
    '02',
    'title "会議の開始" (UTF-8) をそのまま返す (SCH-E-23)',
    sampleRecord(title: '会議の開始'),
  ),
];

// types

/// A call on the store, given as the method under test.
typedef _Call = Object? Function(SqliteStore store);

// functions

/// Calls [SqliteStore.get] for the key of [sampleRecord].
Object? _readGet(SqliteStore store) => store.get('b1', 'a1');

/// Calls [SqliteStore.all].
Object? _readAll(SqliteStore store) => store.all();

/// Calls [SqliteStore.tags].
Object? _readTags(SqliteStore store) => store.tags();

/// Calls [SqliteStore.remove] for the key of [sampleRecord].
Object? _callRemove(SqliteStore store) {
  store.remove('b1', 'a1');
  return null;
}

/// Reads after `remove(b1, a1)`: (ID branch, method, read, expected matcher).
final List<(String, String, _Call, Matcher)> _readAfterRemoveCases = [
  ('01', 'get(b1, a1) は null を返す', _readGet, isNull),
  ('02', 'all() は空のリストを返す', _readAll, equals(<MappingRecord>[])),
  ('03', 'tags() は空の Set を返す', _readTags, equals(<String>{})),
];

/// Keys that match (b1, a1) only partly or not at all: (ID branch, batchId, alarmId).
const List<(String, String, String)> _unmatchedKeyCases = [
  ('01', 'b1', 'a9'),
  ('02', 'b9', 'a1'),
  ('03', 'B1', 'a1'),
  ('04', 'b1', 'A1'),
  ('05', '', 'a1'),
  ('06', 'b1', ''),
];

/// Reads of an empty table: (ID branch, method, read, expected matcher).
final List<(String, String, _Call, Matcher)> _emptyReadCases = [
  ('01', 'all() は空のリストを返す', _readAll, equals(<MappingRecord>[])),
  ('02', 'tags() は空の Set を返す', _readTags, equals(<String>{})),
];

/// Corrupt rows that fail a read: (ID branch, method, column, SQL literal, read,
/// text the failure message must contain). The key columns are left out of the
/// get() rows: a BLOB key never matches the text key.
final List<(String, String, String, String, _Call, String)> _corruptRowCases = [
  ('01', 'all()', 'batch_id', _blobLiterals['batch_id']!, _readAll, 'batch_id'),
  ('02', 'all()', 'alarm_id', _blobLiterals['alarm_id']!, _readAll, 'alarm_id'),
  ('03', 'all()', 'tag', _blobLiterals['tag']!, _readAll, 'tag'),
  ('04', 'all()', 'at', _blobLiterals['at']!, _readAll, 'at'),
  ('05', 'all()', 'title', _blobLiterals['title']!, _readAll, 'title'),
  (
    '06',
    'all()',
    'registered_at',
    _blobLiterals['registered_at']!,
    _readAll,
    'registered_at',
  ),
  ('07', 'get()', 'tag', _blobLiterals['tag']!, _readGet, 'tag'),
  ('08', 'get()', 'at', _blobLiterals['at']!, _readGet, 'at'),
  ('09', 'get()', 'title', _blobLiterals['title']!, _readGet, 'title'),
  (
    '10',
    'get()',
    'registered_at',
    _blobLiterals['registered_at']!,
    _readGet,
    'registered_at',
  ),
  ('11', 'get()', 'at', "'x'", _readGet, 'at'),
  ('12', 'get()', 'registered_at', "'x'", _readGet, 'registered_at'),
  ('13', 'all()', 'at', "'x'", _readAll, 'at'),
  ('14', 'all()', 'registered_at', "'x'", _readAll, 'registered_at'),
  ('15', 'all()', 'at', "''", _readAll, 'at'),
  ('16', 'tags()', 'tag', _blobLiterals['tag']!, _readTags, 'tag'),
  ('17', 'get()', 'title', _invalidUtf8, _readGet, 'not valid UTF-8'),
  ('18', 'get()', 'at', _invalidUtf8, _readGet, 'not valid UTF-8'),
  ('19', 'all()', 'title', _invalidUtf8, _readAll, 'not valid UTF-8'),
  ('20', 'all()', 'batch_id', _invalidUtf8, _readAll, 'not valid UTF-8'),
  ('21', 'all()', 'tag', _invalidUtf8Tag, _readAll, 'not valid UTF-8'),
  ('22', 'tags()', 'tag', _invalidUtf8Tag, _readTags, 'not valid UTF-8'),
];

/// SQLite failure cases (fake Database): (ID branch, method, prefix of the
/// failing SQL, call, expected message prefix).
const List<(String, String, String, _Call, String)> _sqliteFailureCases = [
  ('01', 'get()', 'SELECT', _readGet, _readFailurePrefix),
  ('02', 'all()', 'SELECT', _readAll, _readFailurePrefix),
  ('03', 'tags()', 'SELECT', _readTags, _readFailurePrefix),
  ('04', 'remove()', 'DELETE', _callRemove, 'Failed to remove the mapping: '),
];

/// Puts [sampleRecord], sets [column] of its row to the SQL [literal] through a
/// raw connection, then expects [read] to fail without changing the DB file.
///
/// - [column]: a trusted `notifications` column name of the test.
/// - [literal]: a trusted SQL expression stored in the column.
/// - [read]: the store method under test.
/// - [reason]: text the failure message must contain.
///
/// Returns when every assertion has passed.
Future<void> _expectReadFailure(
  String column,
  String literal,
  _Call read,
  String reason,
) => withDbPath((String path) async {
  await withStore(path, (SqliteStore store) => store.put(sampleRecord()));
  rawExecute(path, 'UPDATE notifications SET $column = $literal');
  final List<int> bytesBefore = File(path).readAsBytesSync();

  await withStore(path, (SqliteStore store) {
    expect(
      () => read(store),
      throwsA(
        isStorageException(
          allOf(startsWith(_readFailurePrefix), contains(reason)),
        ),
      ),
    );
  });

  expect(File(path).readAsBytesSync(), bytesBefore);
});

/// Puts [sampleRecord] and marks its row superseded through a raw connection,
/// so the key (b1, a1) holds no current row.
Future<void> _putSupersededRow(String path) async {
  await withStore(path, (SqliteStore store) => store.put(sampleRecord()));
  rawExecute(path, 'UPDATE notifications SET notify_status = 0');
}

// test body

void main() {
  // SqliteStore as MappingTable: reads the stored notifications back, removes
  // them and releases the database.
  group('T-WDV-MAP: MappingTable', () {
    // get(): returns the current record of exactly the given key.
    group('Given: 空の対応表に put した後', () {
      group('When: 正常系 (get(b1, a1) を呼ぶ)', () {
        for (final (branch, title, record) in _roundTripCases) {
          test('[Normal] T-WDV-MAP-01-$branch: $title', () async {
            await withDbPath((String path) async {
              final MappingRecord? found = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(record);
                return store.get('b1', 'a1');
              });

              expect(found, record);
            });
          });
        }
      });
    });

    group('Given: b1 / a1 だけ put 済み', () {
      group('When: 異常系 (キーが一部だけ一致または不一致の get を呼ぶ)', () {
        for (final (branch, batchId, alarmId) in _unmatchedKeyCases) {
          test(
            '[Error] T-WDV-MAP-02-$branch: get("$batchId", "$alarmId") は null を返す',
            () async {
              await withDbPath((String path) async {
                await withStore(path, (SqliteStore store) {
                  store.put(sampleRecord());

                  expect(store.get(batchId, alarmId), isNull);
                });
              });
            },
          );
        }
      });
    });

    // all() / tags(): every current record and every Tag.
    group('Given: 異なるキー b1 / a1 と b1 / a2 を put 済み', () {
      group('When: 正常系 (all() を呼ぶ)', () {
        test('[Normal] T-WDV-MAP-03: 2 件の MappingRecord を返す', () async {
          await withDbPath((String path) async {
            final List<MappingRecord> records = await withStore(path, (
              SqliteStore store,
            ) {
              store.put(sampleRecord());
              store.put(otherKeyRecord());
              return store.all();
            });

            expect(
              records,
              unorderedEquals([sampleRecord(), otherKeyRecord()]),
            );
          });
        });
      });

      group('When: 正常系 (tags() を呼ぶ)', () {
        test('[Normal] T-WDV-MAP-04: 2 件の Tag を含む Set を返す', () async {
          await withDbPath((String path) async {
            final Set<String> tags = await withStore(path, (SqliteStore store) {
              store.put(sampleRecord());
              store.put(otherKeyRecord());
              return store.tags();
            });

            expect(tags, {sampleRecord().tag, otherKeyRecord().tag});
          });
        });
      });
    });

    group('Given: 何も put していない対応表', () {
      group('When: エッジケース (読み取りを呼ぶ)', () {
        for (final (branch, title, read, expected) in _emptyReadCases) {
          test('[Edge] T-WDV-MAP-05-$branch: $title', () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                expect(read(store), expected);
              });
            });
          });
        }
      });
    });

    group('Given: b3 / a3, b1 / a1, b2 / a2 の順に put 済み (キーの順と挿入順が食い違う)', () {
      group('When: 正常系 (all() を呼ぶ)', () {
        test(
          '[Normal] T-WDV-MAP-06: 挿入順 (notifications.id の昇順) で返し、キーの順にはならない',
          () async {
            await withDbPath((String path) async {
              final List<MappingRecord> records = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(keyedRecord(3));
                store.put(keyedRecord(1));
                store.put(keyedRecord(2));
                return store.all();
              });

              expect(records, [keyedRecord(3), keyedRecord(1), keyedRecord(2)]);
            });
          },
        );
      });
    });

    group('Given: b1 / a1, b2 / a2, b3 / a3 の順に put 済み', () {
      group(
        'When: 正常系 (b1 / a1 を replace し completeRemoval してから all() を呼ぶ)',
        () {
          test(
            '[Normal] T-WDV-MAP-07: 置換した項目は新しい行 id の位置 (末尾) に並び、置換前の位置には戻らない',
            () async {
              await withDbPath((String path) async {
                final List<MappingRecord> records = await withStore(path, (
                  SqliteStore store,
                ) {
                  store.put(keyedRecord(1));
                  store.put(keyedRecord(2));
                  store.put(keyedRecord(3));
                  final int queueId = store.replace(keyedRecord(1, tagSeed: 9));
                  store.completeRemoval(queueId);
                  return store.all();
                });

                expect(records, [
                  keyedRecord(2),
                  keyedRecord(3),
                  keyedRecord(1, tagSeed: 9),
                ]);
              });
            },
          );
        },
      );

      group('When: 正常系 (b1 / a1 を同じキーで put し直してから all() を呼ぶ)', () {
        // put updates the current row in place (UPDATE, not DELETE + INSERT), so
        // the id is kept and the overwritten record keeps its position.
        test(
          '[Normal] T-WDV-MAP-08: 上書きした項目は元の位置のまま 1 件だけ返す (SCH-R-025)',
          () async {
            await withDbPath((String path) async {
              final List<MappingRecord> records = await withStore(path, (
                SqliteStore store,
              ) {
                store.put(keyedRecord(1));
                store.put(keyedRecord(2));
                store.put(keyedRecord(3));
                store.put(overwritingRecord());
                return store.all();
              });

              expect(records, [
                overwritingRecord(),
                keyedRecord(2),
                keyedRecord(3),
              ]);
            });
          },
        );
      });
    });

    // A superseded row is no longer the record of its key, but the OS may still
    // hold its notification.
    group('Given: b1 / a1 に superseded の行だけがある', () {
      group('When: 異常系 (get(b1, a1) を呼ぶ)', () {
        test('[Error] T-WDV-MAP-09: null を返す', () async {
          await withDbPath((String path) async {
            await _putSupersededRow(path);

            await withStore(path, (SqliteStore store) {
              expect(store.get('b1', 'a1'), isNull);
            });
          });
        });
      });

      group('When: エッジケース (all() / tags() を呼ぶ)', () {
        test('[Edge] T-WDV-MAP-10: all() は空で、tags() はその Tag を含む', () async {
          await withDbPath((String path) async {
            await _putSupersededRow(path);

            await withStore(path, (SqliteStore store) {
              expect(store.all(), isEmpty);
              expect(store.tags(), {sampleRecord().tag});
            });
          });
        });
      });

      group('When: エッジケース (remove(b1, a1) を呼ぶ)', () {
        test('[Edge] T-WDV-MAP-11: 例外を投げず、superseded の行は残る', () async {
          await withDbPath((String path) async {
            await _putSupersededRow(path);
            final rowsBefore = readStatusRows(path);

            await withStore(path, (SqliteStore store) {
              expect(() => store.remove('b1', 'a1'), returnsNormally);
            });

            expect(rowsBefore, [(1, sampleRecord().tag, 0)]);
            expect(readStatusRows(path), rowsBefore);
          });
        });
      });

      group('When: エッジケース (title が BLOB に壊れた状態で all() を呼ぶ)', () {
        test('[Edge] T-WDV-MAP-12: 対象外の行は読まないので、空のリストを返す', () async {
          await withDbPath((String path) async {
            await _putSupersededRow(path);
            rawExecute(
              path,
              "UPDATE notifications SET title = ${_blobLiterals['title']}",
            );

            await withStore(path, (SqliteStore store) {
              expect(store.all(), isEmpty);
            });
          });
        });
      });

      group('When: 異常系 (tag が BLOB に壊れた状態で tags() を呼ぶ)', () {
        test('[Error] T-WDV-MAP-13: superseded の行も読むので、読み取り失敗の StorageException を投げる', () async {
          await withDbPath((String path) async {
            await _putSupersededRow(path);
            rawExecute(
              path,
              "UPDATE notifications SET tag = ${_blobLiterals['tag']}",
            );

            await withStore(path, (SqliteStore store) {
              expect(
                () => store.tags(),
                throwsA(
                  isStorageException(
                    allOf(startsWith(_readFailurePrefix), contains('tag')),
                  ),
                ),
              );
            });
          });
        });
      });
    });

    // remove(): deletes the current row of exactly the given key.
    group('Given: b1 / a1 を put 済み', () {
      group('When: 正常系 (remove(b1, a1) の後に読み取る)', () {
        for (final (branch, title, read, expected) in _readAfterRemoveCases) {
          test('[Normal] T-WDV-MAP-14-$branch: remove した後の $title', () async {
            await withDbPath((String path) async {
              await withStore(path, (SqliteStore store) {
                store.put(sampleRecord());
                store.remove('b1', 'a1');

                expect(read(store), expected);
              });
            });
          });
        }
      });
    });

    group('Given: b1 / a1, b1 / a2, b2 / a1 を put 済み (キーの片側が同じ項目がある)', () {
      group('When: 正常系 (remove(b1, a1) を呼ぶ)', () {
        test(
          '[Normal] T-WDV-MAP-15: b1 / a1 だけを削除し、b1 / a2 と b2 / a1 は残る',
          () async {
            await withDbPath((String path) async {
              final MappingRecord sameAlarm = sampleRecord(
                batchId: 'b2',
                tag: keyedRecord(2).tag,
              );

              await withStore(path, (SqliteStore store) {
                store.put(sampleRecord());
                store.put(otherKeyRecord());
                store.put(sameAlarm);

                store.remove('b1', 'a1');

                expect(store.all(), [otherKeyRecord(), sameAlarm]);
              });
            });
          },
        );
      });
    });

    group('Given: b1 / a1 だけ put 済み (存在しないキーの remove)', () {
      group('When: エッジケース (一致しないキーの remove を呼ぶ)', () {
        test('[Edge] T-WDV-MAP-16: 例外を投げず、b1 / a1 は get・all・notifications の行とも全項目そのままになる', () async {
          await withDbPath((String path) async {
            late final List<(String, String, String, String, String, String)>
            rowsBefore;
            await withStore(path, (SqliteStore store) {
              store.put(sampleRecord());
              rowsBefore = readNotificationRows(path);

              // b9/a9: neither field matches; b1/a9: only batchId; b9/a1: only alarmId.
              expect(() => store.remove('b9', 'a9'), returnsNormally);
              store.remove('b1', 'a9');
              store.remove('b9', 'a1');

              expect(store.get('b1', 'a1'), sampleRecord());
              expect(store.all(), [sampleRecord()]);
            });

            expect(rowsBefore, hasLength(1));
            expect(readNotificationRows(path), rowsBefore);
          });
        });
      });
    });

    // open(): starts empty on a new file and keeps the content of an existing one.
    group('Given: 存在しないパスの new.sqlite3 (SCH-R-027, 初回の利用)', () {
      group('When: 正常系 (SqliteStore.open する)', () {
        test(
          '[Normal] T-WDV-MAP-17: 空の対応表として始まり all() は空のリストを返す (SCH-R-027)',
          () async {
            await withDbPath((String path) async {
              expect(File(path).existsSync(), isFalse);

              final List<MappingRecord> records = await withStore(
                path,
                (SqliteStore store) => store.all(),
              );

              expect(records, isEmpty);
            });
          },
        );
      });
    });

    group('Given: b1 / a1 を put して閉じた正常な既存ファイル (SCH-R-027)', () {
      group('When: 正常系 (同じパスを SqliteStore.open して get(b1, a1) を呼ぶ)', () {
        test('[Normal] T-WDV-MAP-18: put した項目と等しい MappingRecord を返し、user_version は 1 のままになる (SCH-R-027)', () async {
          await withDbPath((String path) async {
            await withStore(
              path,
              (SqliteStore store) => store.put(sampleRecord()),
            );
            // The first store is closed by withStore: the file exists on disk.
            expect(File(path).existsSync(), isTrue);

            final MappingRecord? found = await withStore(
              path,
              (SqliteStore store) => store.get('b1', 'a1'),
            );

            expect(found, sampleRecord());
            expect(readUserVersion(path), 1);
          });
        });
      });
    });

    group('Given: --db 相当の指定パス <tmp>/custom/x.sqlite3 (親ディレクトリあり) (SCH-R-029, SCH-E-26, SCH-DD-12)', () {
      group('When: 正常系 (SqliteStore.open して b1 / a1 を put する)', () {
        test('[Normal] T-WDV-MAP-19: 指定したパスのファイルに項目が保存され、他の DB ファイルは作られない (SCH-R-029, SCH-E-26, SCH-DD-12)', () async {
          final Directory tmp = Directory.systemTemp.createTempSync(
            'kallr_db_',
          );
          try {
            final Directory custom = Directory(
              '${tmp.path}${Platform.pathSeparator}custom',
            )..createSync();
            final String path =
                '${custom.path}${Platform.pathSeparator}x.sqlite3';

            await withStore(
              path,
              (SqliteStore store) => store.put(sampleRecord()),
            );

            // A raw connection (not the store) sees the row in the file at [path].
            expect(
              rawSelect(
                path,
                'SELECT batch_id, alarm_id FROM notifications',
              ).map((Row r) => (r['batch_id'], r['alarm_id'])).toList(),
              [('b1', 'a1')],
            );
            // The whole temp tree holds only the specified file.
            expect(
              tmp
                  .listSync(recursive: true)
                  .whereType<File>()
                  .map((File f) => f.path)
                  .toList(),
              [path],
            );
          } finally {
            tmp.deleteSync(recursive: true);
          }
        });
      });
    });

    // Corrupt stored values: a read that meets one fails and changes nothing.
    group('Given: 1 列が壊れた行 (BLOB / 解釈できない日時 / 不正な UTF-8)', () {
      group('When: 異常系 (get(b1, a1) / all() / tags() を呼ぶ)', () {
        for (final (branch, method, column, literal, read, reason)
            in _corruptRowCases) {
          test('[Error] T-WDV-MAP-20-$branch: $column が $literal なら $method は '
              '"$reason" を含む読み取り失敗の StorageException を投げ、DB は変わらない', () async {
            await _expectReadFailure(column, literal, read, reason);
          });
        }
      });
    });

    group('Given: b1 / a1 の行が壊れていて、b2 / a2 の行は正常', () {
      group('When: エッジケース (get(b2, a2) を呼ぶ)', () {
        test('[Edge] T-WDV-MAP-21: 壊れた行を読まず、b2 / a2 を返す', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              store.put(sampleRecord());
              store.put(keyedRecord(2));
            });
            rawExecute(
              path,
              "UPDATE notifications SET at = 'x' WHERE batch_id = 'b1'",
            );

            await withStore(path, (SqliteStore store) {
              expect(store.get('b2', 'a2'), keyedRecord(2));
            });
          });
        });
      });
    });

    // A SqliteException of the database is reported as a StorageException.
    group('Given: SQL の実行が SqliteException で失敗する (fake Database)', () {
      group('When: 異常系 (読み取りまたは remove を呼ぶ)', () {
        for (final (branch, method, sqlPrefix, call, messagePrefix)
            in _sqliteFailureCases) {
          test(
            '[Error] T-WDV-MAP-22-$branch: $method は "$messagePrefix" で始まる StorageException を投げる',
            () {
              final SqliteStore store = SqliteStore.fromDatabase(
                FakeDatabase(
                  failOn: failOn({sqlPrefix: blocked('sql blocked')}),
                ),
              );

              expect(
                () => call(store),
                throwsA(
                  isStorageException(
                    allOf(startsWith(messagePrefix), contains('sql blocked')),
                  ),
                ),
              );
            },
          );
        }
      });
    });

    // close(): releases the underlying database.
    group('Given: a store wrapping an open in-memory Database', () {
      group('When: 正常系 (close is called once)', () {
        test('[Normal] T-WDV-MAP-23: 下層の Database は閉じられ、以後は使えない', () {
          final Database db = sqlite3.openInMemory();
          final SqliteStore store = SqliteStore.fromDatabase(db);

          store.close();

          expect(() => db.select('SELECT 1'), throwsStateError);
        });
      });
    });

    group('Given: close 済みの store', () {
      group('When: 異常系 (get(b1, a1) を呼ぶ)', () {
        test(
          '[Error] T-WDV-MAP-24: StorageException に変換せず StateError を投げる',
          () {
            final SqliteStore store = SqliteStore.open(':memory:')..close();

            expect(
              () => store.get('b1', 'a1'),
              throwsA(allOf(isStateError, isNot(isA<StorageException>()))),
            );
          },
        );
      });
    });
  });
}
