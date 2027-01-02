// src: lib/store/__tests__/unit/sqlite_store_machine_id.unit.spec.dart
// @(#) : unit tests for SqliteStore.machineId (MachineIdProvider)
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
import 'package:w1_w7_verify/store/sqlite_store.dart';

// helpers
import '../fake_database.dart';
import '../store_helpers.dart';

// internal helpers

// constants

/// Pattern of a machine id: 8 lowercase hex digits.
final RegExp _machineIdPattern = RegExp(r'^[0-9a-f]{8}$');

/// Valid stored rows: (ID branch, title, row id, stored value).
const List<(String, String, int, String)> _validStoredRowCases = [
  (
    '01',
    'returns the stored value and creates no new value (TAG-R-008)',
    1,
    'a1b2c3d4',
  ),
  ('02', 'reads the value by key when the row id is not 1', 42, 'a1b2c3d4'),
  ('03', 'accepts all zeros (TAG-R-010)', 1, '00000000'),
  ('04', 'accepts the maximum value (TAG-R-010)', 1, 'ffffffff'),
  ('05', 'accepts the digit/letter seam (TAG-R-010)', 1, '89abcdef'),
];

/// Stored values that are not 8 lowercase hex digits: (ID branch, title, value).
const List<(String, String, String)> _invalidStoredValueCases = [
  ('01', '7 桁', 'a1b2c3d'),
  ('02', '大文字', 'A1B2C3D4'),
  ('03', '9 桁', 'a1b2c3d4e'),
  ('04', '空文字', ''),
  ('05', '`/` を含む値 (`0` の直前の文字)', '0123456/'),
  ('06', '`:` を含む値 (`9` の直後の文字)', '0123456:'),
  ('07', 'バッククォートを含む値 (`a` の直前の文字)', '0123456`'),
  ('08', '`g` を含む値 (`f` の直後の文字)', '0123456g'),
  ('09', '末尾に改行がある値', 'a1b2c3d4\n'),
  ('10', '先頭に改行がある値', '\na1b2c3d4'),
  ('11', '先頭に空白がある値', ' a1b2c3d4'),
  ('12', '末尾に空白がある値', 'a1b2c3d4 '),
  ('13', '全角数字を含む値', 'a1b2c3d４'),
];

/// Stored `machine_id` rows whose value is not readable text: (ID branch, title,
/// SQL preparing the row, `typeof(value)`, `hex(value)`, message part).
const List<(String, String, List<String>, String, String, String)>
_nonTextValueCases = [
  (
    '01',
    'a BLOB (hex 6131623263336434)',
    [
      "INSERT INTO settings (key, value) VALUES ('machine_id', x'6131623263336434')",
    ],
    'blob',
    '6131623263336434',
    'expected text but found Uint8List',
  ),
  (
    '02',
    'NULL in an existing nullable settings table',
    // user_version 1 with all three tables: open runs no DDL, so this nullable
    // `value` column stays. The other two tables only need to exist.
    [
      'PRAGMA user_version = 1',
      'CREATE TABLE notifications (id INTEGER PRIMARY KEY)',
      'CREATE TABLE replacement_queue (id INTEGER PRIMARY KEY)',
      'CREATE TABLE settings (id INTEGER PRIMARY KEY AUTOINCREMENT, key TEXT NOT NULL, value TEXT)',
      'CREATE UNIQUE INDEX settings_key ON settings(key)',
      "INSERT INTO settings (key, value) VALUES ('machine_id', NULL)",
    ],
    'null',
    '',
    'expected text but found Null',
  ),
  (
    '03',
    "TEXT that is not valid UTF-8 (CAST(x'ff' AS TEXT))",
    [
      "INSERT INTO settings (key, value) VALUES ('machine_id', CAST(x'ff' AS TEXT))",
    ],
    'text',
    'FF',
    'not valid UTF-8',
  ),
];

/// Save-failure cases (fake Database): (ID branch, title, SQL prefix -> failure
/// thrown, expected write path after the first call, matcher of the thrown error).
final List<(String, String, Map<String, Object>, List<String>, Matcher)>
_saveFailureCases = [
  (
    '01',
    'INSERT throws StateError: rolls back and rethrows it unchanged',
    {'INSERT': StateError('insert bug')},
    ['BEGIN', 'INSERT', 'ROLLBACK'],
    isA<StateError>().having(
      (StateError e) => e.message,
      'message',
      'insert bug',
    ),
  ),
  (
    '02',
    'INSERT throws SqliteException while ROLLBACK also fails: throws the INSERT failure as StorageException, not the ROLLBACK failure',
    {
      'INSERT': blocked('insert blocked'),
      'ROLLBACK': blocked('rollback blocked'),
    },
    ['BEGIN', 'INSERT', 'ROLLBACK'],
    isStorageException(
      allOf(
        contains('insert blocked'),
        contains('save machine_id'),
        isNot(contains('rollback blocked')),
      ),
    ),
  ),
  (
    '03',
    'BEGIN throws SqliteException: throws StorageException without INSERT, ROLLBACK or COMMIT',
    {'BEGIN': blocked('begin blocked')},
    // The transaction never started: nothing to roll back, since a ROLLBACK
    // could undo another transaction that is already open.
    ['BEGIN'],
    isStorageException(
      allOf(contains('save machine_id'), contains('begin blocked')),
    ),
  ),
  (
    '04',
    'INSERT throws StateError while ROLLBACK also fails: rethrows the StateError unchanged, not the ROLLBACK failure',
    {
      'INSERT': StateError('insert bug'),
      'ROLLBACK': blocked('rollback blocked'),
    },
    ['BEGIN', 'INSERT', 'ROLLBACK'],
    isA<StateError>().having(
      (StateError e) => e.message,
      'message',
      'insert bug',
    ),
  ),
  (
    '05',
    'COMMIT throws SqliteException: rolls back and throws StorageException with the SQLite message',
    {'COMMIT': blocked('commit blocked')},
    ['BEGIN', 'INSERT', 'COMMIT', 'ROLLBACK'],
    isStorageException(
      allOf(contains('save machine_id'), contains('commit blocked')),
    ),
  ),
  (
    '06',
    'COMMIT throws StateError: rolls back and rethrows it unchanged',
    {'COMMIT': StateError('commit bug')},
    ['BEGIN', 'INSERT', 'COMMIT', 'ROLLBACK'],
    isA<StateError>().having(
      (StateError e) => e.message,
      'message',
      'commit bug',
    ),
  ),
  (
    '07',
    'INSERT throws SqliteException and ROLLBACK succeeds: rolls back, never commits and throws StorageException',
    {'INSERT': blocked('insert blocked')},
    ['BEGIN', 'INSERT', 'ROLLBACK'],
    isStorageException(
      allOf(contains('save machine_id'), contains('insert blocked')),
    ),
  ),
];

// functions

/// Shows [value] with its line breaks as `\n` / `\r` so it fits on one line of a
/// test name.
String _escaped(String value) =>
    value.replaceAll('\r', r'\r').replaceAll('\n', r'\n');

/// Matcher for the [StorageException] of a rejected stored value.
final Matcher _throwsInvalidStored = throwsA(
  isStorageException(startsWith('Stored machine_id is invalid: ')),
);

// test body

void main() {
  // SqliteStore.machineId: generates, saves, reads back and caches the machine
  // id in the settings table, and reports read/save failures as StorageException.
  group('T-WDV-MID: machineId', () {
    // Generation on a database without a machine_id row.
    group('Given: new DB whose settings has no machine_id row', () {
      group('When: 正常系 (machineId is called for the first time)', () {
        test('[Normal] T-WDV-MID-01: returns 8 lowercase hex digits and saves it as exactly one machine_id row (TAG-R-009, TAG-DD-03, IDX-DD-01)', () async {
          await withDbPath((String path) async {
            final String id = await withStore(
              path,
              (SqliteStore store) => store.machineId(),
            );

            expect(id, matches(_machineIdPattern));
            expect(readSettings(path), [
              [1, 'machine_id', id],
            ]);
          });
        });

        test('[Normal] T-WDV-MID-02: every one of 256 generated ids is 8 lowercase hex digits and they are almost all different (TAG-R-009)', () {
          final List<String> ids = List<String>.generate(256, (_) {
            final SqliteStore store = SqliteStore.open(':memory:');
            try {
              return store.machineId();
            } finally {
              store.close();
            }
          });

          expect(ids, hasLength(256));
          expect(ids, everyElement(matches(_machineIdPattern)));
          // 32 random bits: 6 or more collisions in 256 draws do not happen.
          expect(ids.toSet().length, greaterThan(250));
        });
      });
    });

    // A stored value is returned as it is.
    group('Given: DB whose settings already has a machine_id row', () {
      group('When: 正常系 (machineId is called)', () {
        for (final (branch, title, rowId, stored) in _validStoredRowCases) {
          test('[Normal] T-WDV-MID-03-$branch: $title '
              '(id $rowId, "$stored")', () async {
            await withDbPath((String path) async {
              final String id = await withStore(
                path,
                (SqliteStore store) => store.machineId(),
                open: (String p) => openWithStoredRow(p, rowId, stored),
              );

              expect(id, stored);
              expect(readSettings(path), [
                [rowId, 'machine_id', stored],
              ]);
            });
          });
        }
      });
    });

    group('Given: temp-file DB whose machineId was obtained and the store was closed', () {
      group('When: 正常系 (the DB is reopened at the same path and machineId is called)', () {
        test('[Normal] T-WDV-MID-04: returns the same value as the first call and keeps a single row (TAG-R-008, AC-011)', () async {
          await withDbPath((String path) async {
            final String v1 = await withStore(
              path,
              (SqliteStore store) => store.machineId(),
            );
            final String v2 = await withStore(
              path,
              (SqliteStore store) => store.machineId(),
            );

            expect(v1, matches(_machineIdPattern));
            expect(v2, v1);
            // Both stores are closed: still exactly one row, same value.
            expect(readSettings(path), [
              [1, 'machine_id', v1],
            ]);
          });
        });
      });
    });

    // The value is cached per instance.
    group('Given: new temp-file DB and one SqliteStore instance', () {
      group('When: 正常系 (machineId is called twice on the same instance)', () {
        test('[Normal] T-WDV-MID-05: serves the second call from the instance cache even if the stored row changes (impl §3 step 4)', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              final String v1 = store.machineId();

              rawExecute(
                path,
                "UPDATE settings SET value = 'ffffffff' WHERE key = 'machine_id'",
              );

              expect(readSettings(path).single[2], 'ffffffff');
              expect(store.machineId(), v1);
            });
          });
        });

        test('[Normal] T-WDV-MID-06: serves the second call from the instance cache after reading a stored value (impl §3 step 4)', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              expect(store.machineId(), 'a1b2c3d4');

              rawExecute(
                path,
                "UPDATE settings SET value = 'ffffffff' WHERE key = 'machine_id'",
              );

              expect(readSettings(path).single[2], 'ffffffff');
              expect(store.machineId(), 'a1b2c3d4');
            }, open: (String p) => openWithStoredRow(p, 1, 'a1b2c3d4'));
          });
        });
      });
    });

    group('Given: a store that obtained its machine id and was closed', () {
      group('When: エッジケース (machineId is called again)', () {
        test('[Edge] T-WDV-MID-07: returns the cached value without using the closed database', () {
          final SqliteStore store = SqliteStore.open(':memory:');
          final String first = store.machineId();
          store.close();

          expect(store.machineId(), first);
        });
      });
    });

    // An invalid stored value is neither repaired, replaced nor cached.
    group('Given: DB whose settings holds an invalid machine_id value', () {
      group('When: 異常系 (machineId is called)', () {
        for (final (branch, title, stored) in _invalidStoredValueCases) {
          test(
            '[Error] T-WDV-MID-08-$branch: $title なら StorageException を投げ、行は変わらない '
            '("${_escaped(stored)}", TAG-R-010)',
            () async {
              await withDbPath((String path) async {
                await withStore(path, (SqliteStore store) {
                  expect(() => store.machineId(), _throwsInvalidStored);
                }, open: (String p) => openWithStoredRow(p, 1, stored));

                expect(readSettings(path), [
                  [1, 'machine_id', stored],
                ]);
              });
            },
          );
        }
      });
    });

    group('Given: DB whose settings holds machine_id "zzzzzzzz" and machineId() threw StorageException', () {
      group('When: 異常系 (the state after the failed call is inspected)', () {
        test('[Error] T-WDV-MID-09: leaves the existing row unchanged and adds no row (TAG-R-010, TAG-DD-04)', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              expect(() => store.machineId(), _throwsInvalidStored);
            }, open: (String p) => openWithStoredRow(p, 1, 'zzzzzzzz'));

            expect(readSettings(path), [
              [1, 'machine_id', 'zzzzzzzz'],
            ]);
          });
        });

        test('[Error] T-WDV-MID-10: does not cache the invalid value, so a repaired row is read on the next call (TAG-R-010)', () async {
          await withDbPath((String path) async {
            await withStore(path, (SqliteStore store) {
              expect(() => store.machineId(), _throwsInvalidStored);

              rawExecute(
                path,
                "UPDATE settings SET value = 'a1b2c3d4' WHERE key = 'machine_id'",
              );

              expect(store.machineId(), 'a1b2c3d4');
            }, open: (String p) => openWithStoredRow(p, 1, 'zzzzzzzz'));
          });
        });
      });
    });

    group('Given: DB whose settings holds a machine_id value that is not readable text', () {
      group('When: 異常系 (machineId is called)', () {
        for (final (branch, title, setup, type, hex, reason)
            in _nonTextValueCases) {
          test(
            '[Error] T-WDV-MID-11-$branch: $title throws StorageException, keeps the row and caches nothing (TAG-R-010, TAG-DD-04)',
            () async {
              await withDbPath((String path) async {
                // The nullable-table case prepares the file before the schema.
                if (type != 'null') SqliteStore.open(path).close();
                for (final String sql in setup) {
                  rawExecute(path, sql);
                }

                await withStore(path, (SqliteStore store) {
                  final Matcher rejected = throwsA(
                    isStorageException(
                      allOf(
                        startsWith('Stored machine_id is invalid: '),
                        contains(reason),
                      ),
                    ),
                  );
                  expect(() => store.machineId(), rejected);
                  expect(() => store.machineId(), rejected);
                });

                // Read back without decoding the text: selecting `value` itself
                // would throw a FormatException.
                final ResultSet rows = rawSelect(
                  path,
                  'SELECT key, typeof(value) AS t, hex(value) AS h FROM settings',
                );
                expect(
                  rows.map((Row r) => (r['key'], r['t'], r['h'])).toList(),
                  [('machine_id', type, hex)],
                );
              });
            },
          );
        }
      });
    });

    // Failed reads and saves (fake Database).
    group('Given: settings has no machine_id row and a write step fails (fake Database)', () {
      group('When: 異常系 (machineId is called)', () {
        for (final (branch, title, fails, path, thrown) in _saveFailureCases) {
          test(
            '[Error] T-WDV-MID-12-$branch: $title, returns no value and caches nothing (TAG-R-009, IDX-DD-01)',
            () {
              final FakeDatabase fake = FakeDatabase(failOn: failOn(fails));
              final SqliteStore store = SqliteStore.fromDatabase(fake);

              expect(() => store.machineId(), throwsA(thrown));

              expect(writePath(fake), path);

              // Nothing was cached: the second call looks up again and begins a
              // new transaction.
              fake.executedSql.clear();
              expect(() => store.machineId(), throwsA(thrown));
              expect(fake.executedSql.first, startsWith('SELECT'));
              expect(writePath(fake), path);
            },
          );
        }
      });
    });

    group('Given: the machine_id SELECT fails (fake Database)', () {
      group('When: 異常系 (machineId is called)', () {
        test('[Error] T-WDV-MID-13: throws StorageException with the SQLite message, saves nothing and caches nothing (TAG-R-010, TAG-DD-04)', () {
          final FakeDatabase fake = FakeDatabase(
            failOn: failOn({'SELECT': blocked('read blocked')}),
          );
          final SqliteStore store = SqliteStore.fromDatabase(fake);
          final Matcher rejected = throwsA(
            isStorageException('Failed to read machine_id: read blocked'),
          );

          expect(() => store.machineId(), rejected);
          expect(
            fake.executedSql.any(
              (String s) => s == 'BEGIN' || s.startsWith('INSERT'),
            ),
            isFalse,
          );

          // The failure is not cached: the second call reads again and fails.
          fake.executedSql.clear();
          expect(() => store.machineId(), rejected);
          expect(fake.executedSql, hasLength(1));
        });
      });
    });

    group('Given: the first INSERT of machine_id fails (fake Database)', () {
      group('When: 正常系 (machineId is called again after the failure)', () {
        test('[Normal] T-WDV-MID-14: saves a new id in a committed transaction and returns it (TAG-R-009)', () {
          final FakeDatabase fake = FakeDatabase(failOn: failInsertOnce());
          final SqliteStore store = SqliteStore.fromDatabase(fake);
          expect(
            () => store.machineId(),
            throwsA(
              isStorageException('Failed to save machine_id: insert blocked'),
            ),
          );
          fake.executedSql.clear();

          final String id = store.machineId();

          expect(id, matches(_machineIdPattern));
          expect(writePath(fake), ['BEGIN', 'INSERT', 'COMMIT']);
        });

        test('[Normal] T-WDV-MID-15: caches the saved id, so the next call returns it without running SQL (impl §3 step 4)', () {
          final FakeDatabase fake = FakeDatabase(failOn: failInsertOnce());
          final SqliteStore store = SqliteStore.fromDatabase(fake);
          expect(
            () => store.machineId(),
            throwsA(
              isStorageException('Failed to save machine_id: insert blocked'),
            ),
          );
          final String saved = store.machineId();
          fake.executedSql.clear();

          final String cached = store.machineId();

          expect(cached, saved);
          expect(fake.executedSql, isEmpty);
        });
      });
    });

    group('Given: settings holds only other settings (no machine_id row)', () {
      /// Creates the schema, inserts the `other` row, calls [SqliteStore.machineId]
      /// on a reopened store and returns the id and the table read back.
      Future<(String, List<List<Object?>>)> generateAndRead(String path) async {
        SqliteStore.open(path).close();
        rawExecute(
          path,
          "INSERT INTO settings (key, value) VALUES ('other', 'x')",
        );

        final String id = await withStore(
          path,
          (SqliteStore store) => store.machineId(),
        );
        return (id, readSettings(path));
      }

      group('When: 正常系 (machineId is called)', () {
        test('[Normal] T-WDV-MID-16: a new machine id is generated and saved as a machine_id row', () async {
          await withDbPath((String path) async {
            final (String id, List<List<Object?>> rows) = await generateAndRead(
              path,
            );

            expect(id, matches(_machineIdPattern));
            expect(rows, hasLength(2));
            expect(
              rows.map((List<Object?> r) => r[1]),
              containsAll(['other', 'machine_id']),
            );
            expect(
              rows.singleWhere((List<Object?> r) => r[1] == 'machine_id')[2],
              id,
            );
          });
        });

        test(
          '[Normal] T-WDV-MID-17: the other row is left unchanged',
          () async {
            await withDbPath((String path) async {
              final (_, List<List<Object?>> rows) = await generateAndRead(path);

              final List<Object?> other = rows.singleWhere(
                (List<Object?> r) => r[1] == 'other',
              );
              expect(other, [1, 'other', 'x']);
            });
          },
        );
      });
    });

    group('Given: the database file was deleted after the first machineId()', () {
      group(
        'When: 正常系 (SqliteStore.open at the same path and machineId is called)',
        () {
          test('[Normal] T-WDV-MID-18: a new machine id is generated and saved (TAG-DD-04)', () async {
            await withDbPath((String path) async {
              final String v1 = await withStore(
                path,
                (SqliteStore store) => store.machineId(),
              );

              for (final String suffix in ['', '-journal', '-wal', '-shm']) {
                final File file = File('$path$suffix');
                if (file.existsSync()) {
                  file.deleteSync();
                }
              }

              final String v2 = await withStore(
                path,
                (SqliteStore store) => store.machineId(),
              );

              expect(v2, matches(_machineIdPattern));
              // The id source is random 32 bits and cannot be injected: a false
              // failure needs a collision (probability 1 / 2^32).
              expect(v2, isNot(v1));
              expect(readSettings(path), [
                [1, 'machine_id', v2],
              ]);
            });
          });
        },
      );
    });
  });
}
