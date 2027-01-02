// src: lib/store/__tests__/unit/sqlite_access.unit.spec.dart
// @(#) : unit tests for SqliteAccess (SQL execution base layer)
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
import 'package:w1_w7_verify/store/sqlite_access.dart';

// helpers
import '../store_helpers.dart';

// internal helpers

// types

/// A file DB with the empty table `t (v INTEGER)` and the access wrapping it.
typedef _FileDb = ({String path, Database db, SqliteAccess access});

// functions

/// Opens a [_FileDb] in a new temp directory; both are released at tear-down.
_FileDb _openFileDb() {
  final Directory dir = Directory.systemTemp.createTempSync('sqa_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final String path = '${dir.path}/t.db';
  final Database db = sqlite3.open(path)..execute('CREATE TABLE t (v INTEGER)');
  final SqliteAccess access = SqliteAccess(db);
  addTearDown(access.close);
  return (path: path, db: db, access: access);
}

/// Opens an in-memory DB, runs [statements] on it and wraps it; closed at
/// tear-down.
(Database, SqliteAccess) _openMemoryDb(List<String> statements) {
  final Database db = sqlite3.openInMemory();
  for (final String sql in statements) {
    db.execute(sql);
  }
  final SqliteAccess access = SqliteAccess(db);
  addTearDown(access.close);
  return (db, access);
}

// tables

/// Failures inside a transaction body after an INSERT: (ID branch, title,
/// failing step, matcher of the error that reaches the caller).
final List<(String, String, void Function(Database), Matcher)>
_bodyFailureCases = [
  (
    '01',
    'SqliteException は prefix を付けた StorageException にして投げる',
    (Database db) => db.select('SELECT a FROM missing'),
    isStorageException(allOf(startsWith('p: '), contains('no such table'))),
  ),
  (
    '02',
    'StateError は StorageException に変換せずそのまま投げる',
    (Database db) => throw StateError('boom'),
    isA<StateError>().having((StateError e) => e.message, 'message', 'boom'),
  ),
];

/// Raw calls with invalid SQL: (ID branch, method, call).
final List<(String, String, void Function(SqliteAccess))> _rawCallCases = [
  ('01', 'select', (SqliteAccess a) => a.select('SELECT a FROM missing')),
  ('02', 'execute', (SqliteAccess a) => a.execute('DELETE FROM missing')),
];

// test body

void main() {
  // SqliteAccess: runs SQL on the database it owns, converts SqliteException and
  // keeps transactions atomic.
  group('T-WDV-SQA: SqliteAccess', () {
    // guard: converts only SqliteException.
    group('Given: 成功する action [T-19-01]', () {
      group('When: 正常系 (guard(p: , action) を呼ぶ)', () {
        test('[Normal] T-WDV-SQA-01: action の戻り値をそのまま返す', () {
          final (_, SqliteAccess access) = _openMemoryDb(const []);

          expect(access.guard('p: ', () => 42), 42);
        });
      });
    });

    group('Given: 存在しないテーブルを SELECT する action [T-19]', () {
      group('When: 異常系 (guard(p: , action) を呼ぶ)', () {
        test('[Error] T-WDV-SQA-02: StorageException を投げ、メッセージは prefix の後ろに SQLite のメッセージが続く', () {
          final (_, SqliteAccess access) = _openMemoryDb(const []);

          expect(
            () => access.guard(
              'p: ',
              () => access.select('SELECT a FROM missing'),
            ),
            throwsA(
              isStorageException(
                allOf(startsWith('p: '), contains('no such table')),
              ),
            ),
          );
        });
      });
    });

    group('Given: StateError を投げる action [T-19-07]', () {
      group('When: 異常系 (guard(p: , action) を呼ぶ)', () {
        test(
          '[Error] T-WDV-SQA-03: StorageException に変換せず StateError のまま投げる',
          () {
            final (_, SqliteAccess access) = _openMemoryDb(const []);
            final StateError error = StateError('boom');

            expect(
              () => access.guard<int>('p: ', () => throw error),
              throwsA(same(error)),
            );
          },
        );
      });
    });

    // transact: commits the body's changes or rolls all of them back.
    group('Given: 1 行を INSERT して 42 を返す body [T-19-02]', () {
      group('When: 正常系 (transact(p: , body) を呼ぶ)', () {
        test('[Normal] T-WDV-SQA-04: body の戻り値を返す', () {
          final (Database db, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (v INTEGER)',
          ]);

          expect(
            access.transact('p: ', () {
              db.execute('INSERT INTO t (v) VALUES (1)');
              return 42;
            }),
            42,
          );
        });

        test('[Normal] T-WDV-SQA-05: 変更が確定し、別の接続から読める', () {
          final _FileDb f = _openFileDb();

          f.access.transact(
            'p: ',
            () => f.db.execute('INSERT INTO t (v) VALUES (7)'),
          );

          expect(
            rawSelect(f.path, 'SELECT v FROM t').map((Row r) => r['v']),
            <Object?>[7],
          );
        });
      });
    });

    group('Given: 1 行を INSERT した後に失敗する body [T-19-08] [T-19-09]', () {
      group('When: 異常系 (transact(p: , body) を呼ぶ)', () {
        for (final (branch, title, failure, thrown) in _bodyFailureCases) {
          test(
            '[Error] T-WDV-SQA-06-$branch: $title。INSERT した行は取り消され、トランザクションも閉じる',
            () {
              final _FileDb f = _openFileDb();

              expect(
                () => f.access.transact('p: ', () {
                  f.db.execute('INSERT INTO t (v) VALUES (1)');
                  failure(f.db);
                }),
                throwsA(thrown),
              );

              expect(f.db.autocommit, isTrue);
              expect(f.db.select('SELECT v FROM t'), isEmpty);
            },
          );
        }
      });
    });

    group('Given: 外側のトランザクションが BEGIN 済みで 1 行を INSERT 済み [T-19-10]', () {
      group('When: エッジケース (transact(p: , body) を呼ぶと BEGIN が失敗する)', () {
        test('[Error] T-WDV-SQA-07: StorageException を投げ、外側のトランザクションは取り消されず、COMMIT すると別の接続から読める', () {
          final _FileDb f = _openFileDb();
          f.access.execute('BEGIN');
          f.access.execute('INSERT INTO t (v) VALUES (1)');

          expect(
            () => f.access.transact('p: ', () => 42),
            throwsA(isStorageException(startsWith('p: '))),
          );

          f.access.execute('COMMIT');
          expect(
            rawSelect(f.path, 'SELECT v FROM t').map((Row r) => r['v']),
            <Object?>[1],
          );
        });
      });
    });

    group('Given: 遅延外部キーに反する行を INSERT する body', () {
      group('When: 異常系 (transact(p: , body) の COMMIT が失敗する)', () {
        test(
          '[Error] T-WDV-SQA-08: StorageException を投げ、行は取り消され、トランザクションも閉じる',
          () {
            final (Database db, SqliteAccess access) = _openMemoryDb([
              'PRAGMA foreign_keys = ON',
              'CREATE TABLE p (id INTEGER PRIMARY KEY)',
              'CREATE TABLE c (pid INTEGER REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED)',
            ]);

            expect(
              () => access.transact(
                'p: ',
                () => access.execute('INSERT INTO c (pid) VALUES (1)'),
              ),
              throwsA(isStorageException('p: FOREIGN KEY constraint failed')),
            );

            expect(db.autocommit, isTrue);
            expect(db.select('SELECT pid FROM c'), isEmpty);
          },
        );
      });
    });

    group('Given: INSERT OR ROLLBACK の違反でトランザクションが自動で取り消される body', () {
      group('When: 異常系 (transact(p: , body) の ROLLBACK も失敗する)', () {
        test('[Error] T-WDV-SQA-09: ROLLBACK の失敗ではなく、元のエラーを StorageException にして投げる', () {
          final (Database db, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE u (v INTEGER UNIQUE)',
            'INSERT INTO u (v) VALUES (1)',
          ]);

          expect(
            () => access.transact(
              'p: ',
              () => access.execute('INSERT OR ROLLBACK INTO u (v) VALUES (1)'),
            ),
            throwsA(isStorageException('p: UNIQUE constraint failed: u.v')),
          );

          expect(db.autocommit, isTrue);
        });
      });
    });

    // select / execute: bind the parameters and pass errors through.
    group('Given: a = 1 と a = 2 の 2 行があるテーブル [T-19-03]', () {
      group('When: 正常系 (select(sql, [2]) で値をバインドする)', () {
        test('[Normal] T-WDV-SQA-10: 条件に合う a = 2 の 1 行だけを返す', () {
          final (_, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (a INTEGER)',
            'INSERT INTO t (a) VALUES (1), (2)',
          ]);

          final ResultSet rows = access.select('SELECT a FROM t WHERE a = ?', [
            2,
          ]);

          expect(rows.map((Row r) => r['a']), <Object?>[2]);
        });
      });
    });

    group('Given: 行が 1 件も無い空のテーブル [T-19-11]', () {
      group('When: エッジケース (select(sql, [1]) で条件に合う行を探す)', () {
        test('[Edge] T-WDV-SQA-11: 例外を投げず、空の結果を返す', () {
          final (_, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (a INTEGER)',
          ]);

          final ResultSet rows = access.select('SELECT a FROM t WHERE a = ?', [
            1,
          ]);

          expect(rows, isEmpty);
        });
      });
    });

    group('Given: ? を含まない SQL `SELECT 1 AS n` [T-19-12]', () {
      group('When: エッジケース (params を省略して select を呼ぶ)', () {
        test('[Edge] T-WDV-SQA-12: n = 1 の 1 行を返す', () {
          final (_, SqliteAccess access) = _openMemoryDb(const []);

          final ResultSet rows = access.select('SELECT 1 AS n');

          expect(rows.map((Row r) => r['n']), <Object?>[1]);
        });
      });
    });

    group('Given: 3 行のうち 2 行に当たる UPDATE を execute した直後 [T-19-04]', () {
      group('When: 正常系 (execute の後に updatedRows を読む)', () {
        test('[Normal] T-WDV-SQA-13: updatedRows が 2 である', () {
          final (_, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (a INTEGER)',
            'INSERT INTO t (a) VALUES (1), (2), (3)',
          ]);

          access.execute('UPDATE t SET a = a + 10 WHERE a >= ?', [2]);

          expect(access.updatedRows, 2);
        });
      });
    });

    group('Given: どの行にも当たらない UPDATE を execute した直後', () {
      group('When: エッジケース (execute の後に updatedRows を読む)', () {
        test('[Edge] T-WDV-SQA-14: updatedRows が 0 である', () {
          final (_, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (a INTEGER)',
          ]);
          access.execute('INSERT INTO t (a) VALUES (1)');

          access.execute('UPDATE t SET a = 2 WHERE a = ?', [9]);

          expect(access.updatedRows, 0);
        });
      });
    });

    group('Given: AUTOINCREMENT のテーブルに 2 行を INSERT した直後 [T-19-05]', () {
      group('When: 正常系 (execute の後に lastInsertRowId を読む)', () {
        test('[Normal] T-WDV-SQA-15: lastInsertRowId が最後に追加した行の id である', () {
          final (_, SqliteAccess access) = _openMemoryDb([
            'CREATE TABLE t (id INTEGER PRIMARY KEY AUTOINCREMENT, v TEXT)',
          ]);

          access.execute("INSERT INTO t (v) VALUES ('x')");
          access.execute("INSERT INTO t (v) VALUES ('y')");

          expect(access.lastInsertRowId, 2);
        });
      });
    });

    group('Given: 不正な SQL (guard の外)', () {
      group('When: 異常系 (select / execute を呼ぶ)', () {
        for (final (branch, method, call) in _rawCallCases) {
          test(
            '[Error] T-WDV-SQA-16-$branch: $method は SqliteException をそのまま投げる',
            () {
              final (_, SqliteAccess access) = _openMemoryDb(const []);

              expect(() => call(access), throwsA(isA<SqliteException>()));
            },
          );
        }
      });
    });

    // close: releases the database.
    group('Given: close 済みの SqliteAccess', () {
      group('When: 異常系 (select を呼ぶ)', () {
        test('[Error] T-WDV-SQA-17: StateError を投げる', () {
          final SqliteAccess access = SqliteAccess(sqlite3.openInMemory())
            ..close();

          expect(() => access.select('SELECT 1'), throwsStateError);
        });
      });
    });
  });
}
