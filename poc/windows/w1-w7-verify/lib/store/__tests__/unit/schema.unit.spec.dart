// src: lib/store/__tests__/unit/schema.unit.spec.dart
// @(#) : unit tests for openDatabase (schema creation and database opening)
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/store/schema.dart';

// internal helpers

/// Size in bytes of one page of a DB created by SQLite with the default settings.
const int _sqlitePageSize = 4096;

/// Corrupt existing file forms: (ID branch, title, writes the corrupt file to the given path).
///
/// - 01: 100 bytes of text that is not an SQLite file (the header check fails at the first query).
/// - 02: a real DB with a valid header whose pages after the first are overwritten,
///   so only `PRAGMA quick_check` finds it (implementation-schedule.md 2.3).
final List<(String, String, void Function(String path))> _corruptFileCases = [
  (
    '01',
    '100 バイトの SQLite でない文字列のファイル',
    (String path) => File(path).writeAsBytesSync(
      List<int>.generate(
        100,
        (int i) => 'not an sqlite db. '.codeUnitAt(i % 18),
      ),
    ),
  ),
  (
    '02',
    '先頭ヘッダーが正しく、2 ページ目以降を 0xFF で上書きしたファイル (quick_check でだけ見つかる)',
    (String path) {
      openDatabase(path).close();
      _rawExecute(
        path,
        "INSERT INTO settings (id, key, value) VALUES (1, 'machine_id', 'a1b2c3d4')",
      );
      final Uint8List bytes = File(path).readAsBytesSync();
      expect(bytes.length, greaterThan(_sqlitePageSize));
      File(
        path,
      ).writeAsBytesSync(bytes..fillRange(_sqlitePageSize, bytes.length, 0xff));
    },
  ),
];

/// notify_status values outside the allowed set 0 / 1 / 2: (ID branch, value).
const List<(String, int)> _invalidStatusCases = [('01', -1), ('02', 3)];

/// Status pairs that collide on one key: (ID branch, first row, second row); 1 = current, 2 = pending.
const List<(String, int, int)> _collidingStatusCases = [
  ('01', 1, 1),
  ('02', 1, 2),
  ('03', 2, 1),
  ('04', 2, 2),
];

/// group_name lengths at the inner edges of the CHECK: (ID branch, length).
const List<(String, int)> _acceptedGroupLengthCases = [('01', 1), ('02', 64)];

/// group_name lengths just outside the CHECK: (ID branch, length).
const List<(String, int)> _rejectedGroupLengthCases = [('01', 0), ('02', 65)];

/// SQLite extended result code of a failed CHECK constraint.
const int _constraintCheck = 275;

/// SQLite extended result code of a failed NOT NULL constraint.
const int _constraintNotNull = 1299;

/// SQLite extended result code of a failed UNIQUE constraint.
const int _constraintUnique = 2067;

/// Inserts one notifications row through [db]; the defaults make a valid row.
///
/// Precondition: [db] comes from [openDatabase].
/// - [tagSeed]: one character, repeated to make the 40-character Tag.
/// - [groupName]: the `group_name` value.
/// - [title]: the `title` value (null inserts NULL).
/// - [status]: the `notify_status` value; null omits the column, so the DEFAULT applies.
///
/// Returns when the row is stored. A violated constraint throws [SqliteException].
void _insertNotification(
  Database db, {
  String tagSeed = 'a',
  String groupName = 'kallr',
  String? title = 'title',
  int? status,
}) {
  final String column = status == null ? '' : ', notify_status';
  final String placeholder = status == null ? '' : ', ?';
  db.execute(
    'INSERT INTO notifications '
    '(group_name, tag, batch_id, alarm_id, at, title, registered_at$column) '
    "VALUES (?, ?, 'b1', 'a1', '2026-01-01T00:00:00Z', ?, "
    "'2026-01-01T00:00:00Z'$placeholder)",
    <Object?>[groupName, tagSeed * 40, title, if (status != null) status],
  );
}

/// Matches a function that throws a [SqliteException] with the extended result code [code].
///
/// Precondition: none.
/// - [code]: the expected `extendedResultCode`.
///
/// Returns the matcher.
Matcher _throwsConstraint(int code) => throwsA(
  isA<SqliteException>().having(
    (SqliteException e) => e.extendedResultCode,
    'extendedResultCode',
    code,
  ),
);

/// Lists the sorted names of the entries in the directory of [path] (detects `-journal` / `-wal` / `-shm` leftovers).
List<String> _siblingNames(String path) =>
    (Directory(File(path).parent.path)
        .listSync()
        .map(
          (FileSystemEntity e) =>
              e.uri.pathSegments.where((String s) => s.isNotEmpty).last,
        )
        .toList()
      ..sort());

/// Creates a valid SQLite file at [path] with one table and one row, then sets `PRAGMA user_version`.
///
/// Precondition: [path] does not exist yet. The connection is closed before returning.
/// - [path]: the DB file path.
/// - [version]: the value stored in `user_version`.
/// - [table]: the name of the only table (default `legacy`).
void _createForeignVersionDb(
  String path,
  int version, {
  String table = 'legacy',
}) {
  final Database db = sqlite3.open(path);
  try {
    db.execute('CREATE TABLE $table (id INTEGER PRIMARY KEY, note TEXT)');
    db.execute("INSERT INTO $table (note) VALUES ('keep me')");
    db.execute('PRAGMA user_version = $version');
  } finally {
    db.close();
  }
}

/// Creates a fresh temp directory, runs [body] with a DB path in it, then deletes it.
Future<void> _withDbPath(Future<void> Function(String path) body) async {
  final Directory dir = Directory.systemTemp.createTempSync('kallr_sch_');
  try {
    await body('${dir.path}${Platform.pathSeparator}mappings.sqlite3');
  } finally {
    dir.deleteSync(recursive: true);
  }
}

/// Bytes of the regular file that blocks the parent directory of a DB path.
const List<int> _blockerBytes = <int>[0x6b, 0x65, 0x65, 0x70];

/// Runs [body] with a DB path whose parent is an existing regular file.
///
/// Precondition: none; a fresh temp directory is created and deleted afterwards.
/// - [body]: receives the DB path and the blocking file, which holds [_blockerBytes].
///
/// Returns when [body] has completed and the temp directory is deleted.
Future<void> _withBlockedDbPath(
  Future<void> Function(String path, File blocker) body,
) => _withDbPath((String blockerPath) async {
  final File blocker = File(blockerPath)..writeAsBytesSync(_blockerBytes);
  await body('$blockerPath${Platform.pathSeparator}x.sqlite3', blocker);
});

/// Returns the OS error message of creating the parent directory of [path].
///
/// Precondition: the creation fails (see [_withBlockedDbPath]); the message is
/// read from the running OS because its text depends on platform and locale.
/// - [path]: the DB file path.
///
/// Fails the test when the creation succeeds.
String _parentCreationOsError(String path) {
  try {
    File(path).parent.createSync(recursive: true);
  } on FileSystemException catch (e) {
    return e.osError!.message;
  }
  fail('creating the parent directory of "$path" did not fail');
}

/// Runs one SQL statement on [path] through a raw connection, then closes it.
///
/// Precondition: [path] holds an SQLite file, and no connection holds a write on it.
/// - [path]: the DB file path.
/// - [sql]: one statement, with no parameters.
///
/// Returns when the statement has run and the connection is closed. A failing
/// statement throws [SqliteException] (the connection is still closed).
void _rawExecute(String path, String sql) {
  final Database db = sqlite3.open(path);
  try {
    db.execute(sql);
  } finally {
    db.close();
  }
}

/// Creates a DB at [path] that makes the DDL of [openDatabase] fail part way.
///
/// Precondition: [path] does not exist yet. `user_version` is 1, so the DDL is
/// reached (version 0 with tables is rejected earlier); the only table,
/// `settings`, has no `key` column, so creating its index fails.
/// - [path]: the DB file path.
///
/// Returns when the file is written and no connection is open.
void _createConflictingSettingsDb(String path) {
  _rawExecute(path, 'PRAGMA user_version = 1');
  _rawExecute(path, 'CREATE TABLE settings (x TEXT)');
}

/// Runs [body] with a connection from [openDatabase] on a new DB, then closes it.
///
/// Precondition: none; the DB lives in a fresh temp directory that is deleted afterwards.
/// - [body]: receives the open connection.
///
/// Returns when [body] has completed and the temp directory is deleted.
Future<void> _withOpenDb(void Function(Database db) body) =>
    _withDbPath((String path) async {
      final Database db = openDatabase(path);
      try {
        body(db);
      } finally {
        db.close();
      }
    });

/// Reads `PRAGMA user_version` of [path] through a raw connection.
///
/// Precondition: [path] holds an SQLite file, and no connection from [openDatabase] on it is open.
int _readUserVersion(String path) {
  final Database db = sqlite3.open(path);
  try {
    return db.select('PRAGMA user_version').single['user_version'] as int;
  } finally {
    db.close();
  }
}

/// Reads the sorted names of the tables in [path] through a raw connection.
///
/// Precondition: [path] holds an SQLite file, and no connection from [openDatabase] on it is open.
/// Internal tables (`sqlite_sequence` etc.) are excluded.
List<String> _readTableNames(String path) {
  final Database db = sqlite3.open(path);
  try {
    return db
        .select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name",
        )
        .map((Row r) => r['name'] as String)
        .toList();
  } finally {
    db.close();
  }
}

void main() {
  // openDatabase: opens (creating if needed) the DB file and ensures the schema.
  group('T-WDV-SCH: openDatabase', () {
    group('Given: 存在しないパスの new.sqlite3 (SCH-R-027, 初回の利用)', () {
      group('When: 正常系 (openDatabase する)', () {
        test('[Normal] T-WDV-SCH-01: そのパスにファイルが作られる (SCH-R-027)', () async {
          await _withDbPath((String path) async {
            expect(File(path).existsSync(), isFalse);

            openDatabase(path).close();

            expect(File(path).existsSync(), isTrue);
          });
        });

        test(
          '[Normal] T-WDV-SCH-02: PRAGMA user_version が 1 になる (SCH-R-027)',
          () async {
            await _withDbPath((String path) async {
              expect(File(path).existsSync(), isFalse);

              openDatabase(path).close();

              expect(_readUserVersion(path), 1);
            });
          },
        );

        test('[Normal] T-WDV-SCH-03: notifications / replacement_queue / settings の 3 テーブルだけが作られる (SCH-R-027)', () async {
          await _withDbPath((String path) async {
            expect(File(path).existsSync(), isFalse);

            openDatabase(path).close();

            expect(_readTableNames(path), [
              'notifications',
              'replacement_queue',
              'settings',
            ]);
          });
        });
      });
    });

    group('Given: 開いた接続 (SCH-R-027, 接続ごとの設定)', () {
      group('When: 正常系 (PRAGMA foreign_keys を読む)', () {
        // PRAGMA foreign_keys is per connection, so it is read from the
        // connection openDatabase returns, not from a second connection.
        test('[Normal] T-WDV-SCH-06: 値が 1 (ON) である (SCH-R-027)', () async {
          await _withDbPath((String path) async {
            final Database db = openDatabase(path);
            try {
              expect(
                db.select('PRAGMA foreign_keys').single['foreign_keys'],
                1,
              );
            } finally {
              db.close();
            }
          });
        });
      });
    });

    group(
      'Given: 親ディレクトリ a/b/c が存在しないパス <tmp>/a/b/c/x.sqlite3 (SCH-R-029)',
      () {
        group('When: 正常系 (openDatabase する)', () {
          test(
            '[Normal] T-WDV-SCH-07: 例外を投げず、親ディレクトリと DB ファイルが作られる (SCH-R-029)',
            () async {
              final Directory tmp = Directory.systemTemp.createTempSync(
                'kallr_db_',
              );
              try {
                final String sep = Platform.pathSeparator;
                final Directory parent = Directory(
                  '${tmp.path}${sep}a${sep}b${sep}c',
                );
                final String path = '${parent.path}${sep}x.sqlite3';
                expect(parent.existsSync(), isFalse);

                openDatabase(path).close();

                expect(parent.existsSync(), isTrue);
                expect(File(path).existsSync(), isTrue);
              } finally {
                tmp.deleteSync(recursive: true);
              }
            },
          );
        });
      },
    );

    group(
      'Given: DB パスに 0 バイトの既存ファイルがある (db-migration.md 3.1: empty -> initial)',
      () {
        group('When: 正常系 (openDatabase する)', () {
          test('[Normal] T-WDV-SCH-04: 例外を投げず、PRAGMA user_version が 1 になる (SCH-R-027)', () async {
            await _withDbPath((String path) async {
              File(path).writeAsBytesSync(<int>[]);
              expect(File(path).lengthSync(), 0);

              openDatabase(path).close();

              expect(_readUserVersion(path), 1);
            });
          });

          test('[Normal] T-WDV-SCH-05: notifications / replacement_queue / settings の 3 テーブルが作られる (SCH-R-027)', () async {
            await _withDbPath((String path) async {
              File(path).writeAsBytesSync(<int>[]);
              expect(File(path).lengthSync(), 0);

              openDatabase(path).close();

              expect(_readTableNames(path), [
                'notifications',
                'replacement_queue',
                'settings',
              ]);
            });
          });
        });
      },
    );

    group('Given: 壊れた既存ファイル (SCH-R-027, SCH-E-20)', () {
      group('When: 異常系 (openDatabase する)', () {
        for (final (String branch, String title, void Function(String) prepare)
            in _corruptFileCases) {
          test('[Error] T-WDV-SCH-08-$branch: $title は StorageException を投げる '
              '(SCH-R-027, SCH-E-20)', () async {
            await _withDbPath((String path) async {
              prepare(path);
              expect(
                () => openDatabase(path),
                throwsA(isA<StorageException>()),
              );
            });
          });

          test('[Error] T-WDV-SCH-09-$branch: $title は '
              'openDatabase が失敗しても作り直さず、バイト列・長さが同じで '
              '-journal / -wal / -shm も残らない (SCH-R-027, SCH-E-20)', () async {
            await _withDbPath((String path) async {
              prepare(path);
              final Uint8List before = File(path).readAsBytesSync();

              expect(
                () => openDatabase(path),
                throwsA(isA<StorageException>()),
              );

              expect(File(path).existsSync(), isTrue);
              expect(File(path).readAsBytesSync(), before);
              expect(_siblingNames(path), ['mappings.sqlite3']);
            });
          });
        }
      });
    });

    group(
      'Given: user_version が 2 (未定義の版) の正常な既存ファイル (db-migration.md 3.1)',
      () {
        group('When: 異常系 (openDatabase する)', () {
          test(
            '[Error] T-WDV-SCH-10: 版とパスを示す StorageException を投げる (SCH-R-027)',
            () async {
              await _withDbPath((String path) async {
                _createForeignVersionDb(path, 2);

                expect(
                  () => openDatabase(path),
                  throwsA(
                    isA<StorageException>().having(
                      (StorageException e) => e.message,
                      'message',
                      allOf(contains('schema version 2'), contains(path)),
                    ),
                  ),
                );
              });
            },
          );

          test('[Error] T-WDV-SCH-11: openDatabase が失敗してもバイト列・テーブル・版が同じで -journal / -wal / -shm も残らない (SCH-R-027)', () async {
            await _withDbPath((String path) async {
              _createForeignVersionDb(path, 2);
              final Uint8List before = File(path).readAsBytesSync();

              expect(
                () => openDatabase(path),
                throwsA(isA<StorageException>()),
              );

              expect(File(path).readAsBytesSync(), before);
              expect(_readTableNames(path), ['legacy']);
              expect(_readUserVersion(path), 2);
              expect(_siblingNames(path), ['mappings.sqlite3']);
            });
          });
        });
      },
    );

    group('Given: user_version が 0 で別のテーブル other がある既存ファイル (別のアプリの DB, db-migration.md 3.1)', () {
      group('When: 異常系 (openDatabase する)', () {
        test('[Error] T-WDV-SCH-12: テーブルがあるのに版が未設定なので、パスを示す StorageException を投げる (SCH-R-027)', () async {
          await _withDbPath((String path) async {
            _createForeignVersionDb(path, 0, table: 'other');

            expect(
              () => openDatabase(path),
              throwsA(
                isA<StorageException>().having(
                  (StorageException e) => e.message,
                  'message',
                  contains(path),
                ),
              ),
            );
          });
        });

        test('[Error] T-WDV-SCH-13: openDatabase が失敗してもバイト列・テーブル・版が同じで -journal / -wal / -shm も残らない (SCH-R-027)', () async {
          await _withDbPath((String path) async {
            _createForeignVersionDb(path, 0, table: 'other');
            final Uint8List before = File(path).readAsBytesSync();

            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            expect(File(path).readAsBytesSync(), before);
            expect(_readTableNames(path), ['other']);
            expect(_readUserVersion(path), 0);
            expect(_siblingNames(path), ['mappings.sqlite3']);
          });
        });
      });
    });

    group('Given: DB file whose settings table has no key column', () {
      group('When: 異常系 (openDatabase fails while creating the schema)', () {
        test('[Error] T-WDV-SCH-14: openDatabase throws StorageException and releases the file handle', () async {
          await _withDbPath((String path) async {
            _createConflictingSettingsDb(path);

            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            // A leaked handle keeps the file locked on Windows. This assertion
            // can only fail on Windows (POSIX allows deleting open files).
            expect(() => File(path).deleteSync(), returnsNormally);
          });
        });

        test('[Error] T-WDV-SCH-18: the failed DDL is rolled back and only the settings table remains', () async {
          await _withDbPath((String path) async {
            _createConflictingSettingsDb(path);

            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            expect(_readTableNames(path), ['settings']);
          });
        });

        test(
          '[Error] T-WDV-SCH-19: user_version stays 1 after the failed DDL',
          () async {
            await _withDbPath((String path) async {
              _createConflictingSettingsDb(path);

              expect(
                () => openDatabase(path),
                throwsA(isA<StorageException>()),
              );

              expect(_readUserVersion(path), 1);
            });
          },
        );
      });
    });

    group('Given: file whose bytes are not an SQLite database', () {
      group('When: 異常系 (openDatabase on the corrupt file)', () {
        test('[Error] T-WDV-SCH-15: openDatabase throws StorageException and leaves the file untouched', () async {
          await _withDbPath((String path) async {
            final List<int> corrupt = List.filled(200, 0x41);
            File(path).writeAsBytesSync(corrupt);

            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            expect(File(path).readAsBytesSync(), corrupt);
            // A leaked handle keeps the file locked on Windows. This assertion
            // can only fail on Windows (POSIX allows deleting open files).
            expect(() => File(path).deleteSync(), returnsNormally);
          });
        });
      });
    });

    group('Given: DB path whose parent is an existing regular file', () {
      group('When: 異常系 (openDatabase cannot create the parent directory)', () {
        test('[Error] T-WDV-SCH-16: openDatabase throws StorageException with the path and the OS error', () async {
          await _withBlockedDbPath((String path, File blocker) async {
            final String osError = _parentCreationOsError(path);

            expect(
              () => openDatabase(path),
              throwsA(
                isA<StorageException>().having(
                  (StorageException e) => e.message,
                  'message',
                  allOf(contains(path), contains(osError)),
                ),
              ),
            );
          });
        });

        test('[Error] T-WDV-SCH-17: openDatabase leaves the blocking file unchanged', () async {
          await _withBlockedDbPath((String path, File blocker) async {
            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            expect(blocker.readAsBytesSync(), _blockerBytes);
          });
        });
      });
    });

    group('Given: new DB and raw inserts into notifications (db-migration.md 2.2)', () {
      group('When: 正常系 (insert rows the constraints allow)', () {
        test('[Normal] T-WDV-SCH-21: notify_status defaults to 1', () async {
          await _withOpenDb((Database db) {
            _insertNotification(db);

            expect(
              db
                  .select('SELECT notify_status FROM notifications')
                  .single['notify_status'],
              1,
            );
          });
        });

        test('[Normal] T-WDV-SCH-23: two superseded rows for one key are both stored', () async {
          await _withOpenDb((Database db) {
            _insertNotification(db, tagSeed: 'a', status: 0);
            _insertNotification(db, tagSeed: 'b', status: 0);

            expect(
              db.select('SELECT COUNT(*) AS n FROM notifications').single['n'],
              2,
            );
          });
        });
      });

      group('When: 異常系 (insert rows the constraints reject)', () {
        for (final (String branch, int status) in _invalidStatusCases) {
          test(
            '[Error] T-WDV-SCH-20-$branch: notify_status $status fails the CHECK',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () => _insertNotification(db, status: status),
                  _throwsConstraint(_constraintCheck),
                );
              });
            },
          );
        }

        for (final (String branch, int first, int second)
            in _collidingStatusCases) {
          test(
            '[Error] T-WDV-SCH-22-$branch: notify_status $second after $first for the same key '
            'violates the unique index',
            () async {
              await _withOpenDb((Database db) {
                _insertNotification(db, tagSeed: 'a', status: first);

                // The Tags differ, so only notifications_current can collide.
                expect(
                  () => _insertNotification(db, tagSeed: 'b', status: second),
                  _throwsConstraint(_constraintUnique),
                );
              });
            },
          );
        }

        test('[Error] T-WDV-SCH-26: a NULL title fails NOT NULL', () async {
          await _withOpenDb((Database db) {
            expect(
              () => _insertNotification(db, title: null),
              _throwsConstraint(_constraintNotNull),
            );
          });
        });
      });

      group('When: エッジケース (group_name length at the CHECK boundaries)', () {
        for (final (String branch, int length) in _acceptedGroupLengthCases) {
          test(
            '[Edge] T-WDV-SCH-24-$branch: a group_name of length $length is accepted',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () => _insertNotification(db, groupName: 'g' * length),
                  returnsNormally,
                );
              });
            },
          );
        }

        for (final (String branch, int length) in _rejectedGroupLengthCases) {
          test(
            '[Edge] T-WDV-SCH-25-$branch: a group_name of length $length fails the CHECK',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () => _insertNotification(db, groupName: 'g' * length),
                  _throwsConstraint(_constraintCheck),
                );
              });
            },
          );
        }
      });
    });

    group('Given: existing file with user_version -1 and a table', () {
      group('When: 異常系 (openDatabase on the negative version)', () {
        test('[Error] T-WDV-SCH-27: openDatabase throws StorageException naming schema version -1', () async {
          await _withDbPath((String path) async {
            _createForeignVersionDb(path, -1);

            expect(
              () => openDatabase(path),
              throwsA(
                isA<StorageException>().having(
                  (StorageException e) => e.message,
                  'message',
                  contains('schema version -1'),
                ),
              ),
            );
          });
        });
      });
    });

    group('Given: existing database with no schema object', () {
      group('When: 異常系 (openDatabase with user_version 2)', () {
        test('[Error] T-WDV-SCH-28: openDatabase throws StorageException naming schema version 2', () async {
          await _withDbPath((String path) async {
            _rawExecute(path, 'PRAGMA user_version = 2');

            expect(
              () => openDatabase(path),
              throwsA(
                isA<StorageException>().having(
                  (StorageException e) => e.message,
                  'message',
                  contains('schema version 2'),
                ),
              ),
            );
          });
        });
      });

      group('When: エッジケース (openDatabase with user_version 1)', () {
        test('[Edge] T-WDV-SCH-29: openDatabase accepts it and creates the three tables', () async {
          await _withDbPath((String path) async {
            _rawExecute(path, 'PRAGMA user_version = 1');
            expect(_readTableNames(path), isEmpty);

            openDatabase(path).close();

            expect(_readTableNames(path), [
              'notifications',
              'replacement_queue',
              'settings',
            ]);
          });
        });
      });
    });
  });
}
