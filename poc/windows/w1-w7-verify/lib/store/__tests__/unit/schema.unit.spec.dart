// src: lib/store/__tests__/unit/schema.unit.spec.dart
// @(#) : unit tests for openDatabase (creating, opening and rejecting database files)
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

// helpers
import '../store_helpers.dart';

// internal helpers

// constants

/// Size in bytes of one page of a DB created by SQLite with the default settings.
const int _sqlitePageSize = 4096;

/// The tables of the schema, sorted by name.
const List<String> _schemaTables = [
  'notifications',
  'replacement_queue',
  'settings',
];

/// Bytes of the regular file that blocks the parent directory of a DB path.
const List<int> _blockerBytes = <int>[0x6b, 0x65, 0x65, 0x70];

// tables

/// States that openDatabase initializes: (ID branch, category, state, prepares
/// the file at the given path).
final List<(String, String, String, void Function(String path))>
_initialStateCases = [
  ('01', 'Normal', 'ファイルが無い (SCH-R-027, 初回の利用)', (String path) {}),
  (
    '02',
    'Edge',
    '0 バイトの既存ファイル (db-migration.md 3.1: empty -> initial)',
    (String path) => File(path).writeAsBytesSync(<int>[]),
  ),
  (
    '03',
    'Edge',
    '0 バイトでなく、スキーマオブジェクトが無い user_version 0 のファイル',
    (String path) {
      rawExecute(path, 'CREATE TABLE dropped (id INTEGER PRIMARY KEY)');
      rawExecute(path, 'DROP TABLE dropped');
      expect(File(path).lengthSync(), greaterThan(0));
    },
  ),
];

/// Corrupt existing files: (ID branch, title, text of the failure message,
/// writes the corrupt file to the given path).
///
/// - 01: 100 bytes of text that is not an SQLite file (the header check fails at the first query).
/// - 02: a real DB with a valid header whose pages after the first are overwritten,
///   so only `PRAGMA quick_check` finds it (implementation-schedule.md 2.3).
/// - 03: a readable DB holding a row that breaks a CHECK, so `quick_check`
///   reports it as a result row instead of failing.
final List<(String, String, String, void Function(String path))>
_corruptFileCases = [
  (
    '01',
    '100 バイトの SQLite でない文字列のファイル',
    'file is not a database',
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
    'database disk image is malformed',
    (String path) {
      openDatabase(path).close();
      rawExecute(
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
  (
    '03',
    'CHECK 制約に違反する行を持つファイル (quick_check が結果行で報告する)',
    'is corrupt: CHECK constraint failed',
    (String path) {
      openDatabase(path).close();
      final Database db = sqlite3.open(path);
      try {
        db.execute('PRAGMA ignore_check_constraints = ON');
        db.execute("INSERT INTO settings (key, value) VALUES ('', 'v')");
      } finally {
        db.close();
      }
    },
  ),
];

/// Files rejected by the version gate: (ID branch, user_version, name of the only
/// table or null for a file with no schema object, text of the failure message).
const List<(String, int, String?, String)> _rejectedVersionCases = [
  ('01', 2, 'legacy', 'undefined schema version 2 '),
  ('02', -1, 'legacy', 'undefined schema version -1 '),
  ('03', 2, null, 'undefined schema version 2 '),
  ('04', 2147483647, 'legacy', 'undefined schema version 2147483647 '),
  ('05', 0, 'other', 'has tables but no known schema version (user_version 0)'),
];

// functions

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

/// Creates a valid SQLite file at [path] with `PRAGMA user_version` = [version].
///
/// Precondition: [path] does not exist yet. With [table], the file also holds
/// that table with one row; with null it holds no schema object.
void _createVersionedDb(String path, int version, String? table) {
  if (table != null) {
    rawExecute(path, 'CREATE TABLE $table (id INTEGER PRIMARY KEY, note TEXT)');
    rawExecute(path, "INSERT INTO $table (note) VALUES ('keep me')");
  }
  rawExecute(path, 'PRAGMA user_version = $version');
}

/// Returns the DDL of a table [name] that has only an `id` column.
String _idTableSql(String name) =>
    'CREATE TABLE $name (id INTEGER PRIMARY KEY)';

/// Creates a DB at [path] with `user_version` 1 and runs [statements] on it.
///
/// Precondition: [path] does not exist yet.
void _createVersionOneDb(String path, List<String> statements) {
  for (final String sql in ['PRAGMA user_version = 1', ...statements]) {
    rawExecute(path, sql);
  }
}

/// Creates a `user_version` 1 DB at [path] whose only table is `settings`,
/// with a column unrelated to the schema.
///
/// Precondition: [path] does not exist yet.
void _createSettingsOnlyDb(String path) =>
    _createVersionOneDb(path, ['CREATE TABLE settings (x TEXT)']);

/// Reads the sorted names of the tables in [path] (internal `sqlite_*` tables
/// excluded). No connection from [openDatabase] on it may be open.
List<String> _readTableNames(String path) => rawSelect(
  path,
  "SELECT name FROM sqlite_master WHERE type = 'table' "
  "AND name NOT LIKE 'sqlite_%' ORDER BY name",
).map((Row r) => r['name'] as String).toList();

/// Matches a function that throws a [StorageException] whose message contains
/// both [path] and [text].
Matcher _throwsOpenFailure(String path, String text) =>
    throwsA(isStorageException(allOf(contains(path), contains(text))));

/// Matches a function that throws the [StorageException] of a blank path.
final Matcher _throwsBlankPath = throwsA(
  isStorageException(contains('path is empty or blank')),
);

/// Expects [openDatabase] on [path] to throw a [StorageException] containing
/// [path] and [text], and to leave the bytes of the file unchanged.
///
/// Precondition: [path] is an existing file that no connection holds open.
void _expectRejectedUnchanged(String path, String text) {
  final Uint8List before = File(path).readAsBytesSync();

  expect(() => openDatabase(path), _throwsOpenFailure(path, text));

  expect(File(path).readAsBytesSync(), before);
}

/// Runs [body] with a DB path whose parent is an existing regular file.
///
/// - [body]: receives the DB path and the blocking file, which holds [_blockerBytes].
///
/// Returns when [body] has completed and the temp directory is deleted.
Future<void> _withBlockedDbPath(
  Future<void> Function(String path, File blocker) body,
) => withDbPath((String blockerPath) async {
  final File blocker = File(blockerPath)..writeAsBytesSync(_blockerBytes);
  await body('$blockerPath${Platform.pathSeparator}x.sqlite3', blocker);
});

/// Returns the OS error message of creating the parent directory of [path].
///
/// Precondition: the creation fails (see [_withBlockedDbPath]); the message is
/// read from the running OS because its text depends on platform and locale.
/// Fails the test when the creation succeeds.
String _parentCreationOsError(String path) {
  try {
    File(path).parent.createSync(recursive: true);
  } on FileSystemException catch (e) {
    return e.osError!.message;
  }
  fail('creating the parent directory of "$path" did not fail');
}

// test body

void main() {
  // openDatabase: opens (creating if needed) the DB file and ensures the schema.
  group('T-WDV-SCH: openDatabase', () {
    group('Given: 初期化の対象になる状態のパス', () {
      group('When: 正常系 (openDatabase する)', () {
        for (final (branch, category, state, prepare) in _initialStateCases) {
          test(
            '[$category] T-WDV-SCH-01-$branch: $state なら PRAGMA user_version が 1 になる (SCH-R-027)',
            () async {
              await withDbPath((String path) async {
                prepare(path);

                openDatabase(path).close();

                expect(readUserVersion(path), 1);
              });
            },
          );
        }

        for (final (branch, category, state, prepare) in _initialStateCases) {
          test(
            '[$category] T-WDV-SCH-02-$branch: $state なら notifications / replacement_queue / settings の 3 テーブルだけが作られる (SCH-R-027)',
            () async {
              await withDbPath((String path) async {
                prepare(path);

                openDatabase(path).close();

                expect(_readTableNames(path), _schemaTables);
              });
            },
          );
        }
      });
    });

    group('Given: 行を保存済みの正常な DB', () {
      group('When: 正常系 (もう一度 openDatabase する)', () {
        test('[Normal] T-WDV-SCH-03: 行と user_version 1 を保持する', () async {
          await withDbPath((String path) async {
            openDatabase(path).close();
            rawExecute(
              path,
              "INSERT INTO settings (id, key, value) VALUES (1, 'machine_id', 'a1b2c3d4')",
            );

            openDatabase(path).close();

            expect(readSettings(path), [
              [1, 'machine_id', 'a1b2c3d4'],
            ]);
            expect(readUserVersion(path), 1);
          });
        });
      });
    });

    group('Given: 開いた接続 (SCH-R-027, 接続ごとの設定)', () {
      group('When: 正常系 (PRAGMA foreign_keys を読む)', () {
        // PRAGMA foreign_keys is per connection, so it is read from the
        // connection openDatabase returns, not from a second connection.
        test('[Normal] T-WDV-SCH-04: 値が 1 (ON) である (SCH-R-027)', () async {
          await withDbPath((String path) async {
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
            '[Normal] T-WDV-SCH-05: 例外を投げず、親ディレクトリと DB ファイルが作られる (SCH-R-029)',
            () async {
              await withDbPath((String base) async {
                final String sep = Platform.pathSeparator;
                final Directory parent = Directory(
                  '${File(base).parent.path}${sep}a${sep}b${sep}c',
                );
                final String path = '${parent.path}${sep}x.sqlite3';
                expect(parent.existsSync(), isFalse);

                openDatabase(path).close();

                expect(parent.existsSync(), isTrue);
                expect(File(path).existsSync(), isTrue);
              });
            },
          );
        });
      },
    );

    group('Given: 壊れた既存ファイル (SCH-R-027, SCH-E-20)', () {
      group('When: 異常系 (openDatabase する)', () {
        for (final (branch, title, message, prepare) in _corruptFileCases) {
          test(
            '[Error] T-WDV-SCH-06-$branch: $title は "$message" を示す StorageException になり、'
            'バイト列を変えず -journal / -wal / -shm も残さずハンドルを解放する (SCH-R-027, SCH-E-20)',
            () async {
              await withDbPath((String path) async {
                prepare(path);
                final Uint8List before = File(path).readAsBytesSync();

                expect(
                  () => openDatabase(path),
                  _throwsOpenFailure(path, message),
                );

                expect(File(path).readAsBytesSync(), before);
                expect(_siblingNames(path), ['mappings.sqlite3']);
                // A leaked handle keeps the file locked on Windows. This assertion
                // can only fail on Windows (POSIX allows deleting open files).
                expect(() => File(path).deleteSync(), returnsNormally);
              });
            },
          );
        }
      });
    });

    group('Given: 版が定義外、または版 0 でテーブルがある既存ファイル (db-migration.md 3.1)', () {
      group('When: 異常系 (openDatabase する)', () {
        for (final (branch, version, table, message) in _rejectedVersionCases) {
          final String state = 'user_version $version (${table ?? 'テーブル無し'})';

          test(
            '[Error] T-WDV-SCH-07-$branch: $state はパスと "$message" を示す StorageException を投げる (SCH-R-027)',
            () async {
              await withDbPath((String path) async {
                _createVersionedDb(path, version, table);

                expect(
                  () => openDatabase(path),
                  _throwsOpenFailure(path, message),
                );
              });
            },
          );

          test(
            '[Error] T-WDV-SCH-08-$branch: $state で失敗してもバイト列・テーブル・版が同じで -journal / -wal / -shm も残らない (SCH-R-027)',
            () async {
              await withDbPath((String path) async {
                _createVersionedDb(path, version, table);
                final Uint8List before = File(path).readAsBytesSync();

                expect(
                  () => openDatabase(path),
                  throwsA(isA<StorageException>()),
                );

                expect(File(path).readAsBytesSync(), before);
                expect(_readTableNames(path), [?table]);
                expect(readUserVersion(path), version);
                expect(_siblingNames(path), ['mappings.sqlite3']);
              });
            },
          );
        }
      });
    });

    group('Given: 版 1 で 3 テーブルが揃っていない DB ファイル', () {
      group('When: 異常系 (openDatabase する)', () {
        group('Then: [N-031-01] - 何も書かずに拒否する', () {
          test('[Error] T-WDV-SCH-14: settings だけが無ければ、パスと "missing tables: settings" を示す '
              'StorageException になり、バイト列を変えず -journal / -wal / -shm も残さずハンドルを解放する', () async {
            await withDbPath((String path) async {
              _createVersionOneDb(path, [
                _idTableSql('notifications'),
                _idTableSql('replacement_queue'),
              ]);

              _expectRejectedUnchanged(path, 'missing tables: settings');

              expect(_siblingNames(path), ['mappings.sqlite3']);
              // A leaked handle keeps the file locked on Windows. This assertion
              // can only fail on Windows (POSIX allows deleting open files).
              expect(() => File(path).deleteSync(), returnsNormally);
            });
          });

          test('[Error] T-WDV-SCH-09: settings だけがあれば、パスと残り 2 テーブルの不足を示す StorageException を投げ、ハンドルを解放する', () async {
            await withDbPath((String path) async {
              _createSettingsOnlyDb(path);

              expect(
                () => openDatabase(path),
                _throwsOpenFailure(
                  path,
                  'missing tables: notifications, replacement_queue',
                ),
              );

              // A leaked handle keeps the file locked on Windows. This assertion
              // can only fail on Windows (POSIX allows deleting open files).
              expect(() => File(path).deleteSync(), returnsNormally);
            });
          });

          test(
            '[Error] T-WDV-SCH-10: 拒否した後も settings テーブルと user_version 1 だけが残る',
            () async {
              await withDbPath((String path) async {
                _createSettingsOnlyDb(path);

                expect(
                  () => openDatabase(path),
                  throwsA(isA<StorageException>()),
                );

                expect(_readTableNames(path), ['settings']);
                expect(readUserVersion(path), 1);
              });
            },
          );

          test('[Edge] T-WDV-SCH-15: スキーマオブジェクトが無ければ、パスと 3 テーブルの不足を示す StorageException を投げ、バイト列を変えない', () async {
            await withDbPath((String path) async {
              _createVersionOneDb(path, []);

              _expectRejectedUnchanged(
                path,
                'missing tables: ${_schemaTables.join(', ')}',
              );
            });
          });

          test('[Edge] T-WDV-SCH-16: settings がビューならテーブルと数えず、"missing tables: settings" を示す StorageException を投げ、バイト列を変えない', () async {
            await withDbPath((String path) async {
              _createVersionOneDb(path, [
                _idTableSql('notifications'),
                _idTableSql('replacement_queue'),
                'CREATE VIEW settings AS SELECT 1 AS id',
              ]);

              _expectRejectedUnchanged(path, 'missing tables: settings');
            });
          });
        });
      });
    });

    group('Given: 版 1 で 3 テーブルが揃う DB ファイル', () {
      group('When: 正常系 (openDatabase する)', () {
        group('Then: [N-031-01] - DDL を実行せずに開く', () {
          test(
            '[Normal] T-WDV-SCH-17: 列が id だけで索引が無くても例外を投げず、バイト列を変えない',
            () async {
              await withDbPath((String path) async {
                _createVersionOneDb(
                  path,
                  _schemaTables.map(_idTableSql).toList(),
                );
                final Uint8List before = File(path).readAsBytesSync();

                expect(() => openDatabase(path).close(), returnsNormally);

                expect(File(path).readAsBytesSync(), before);
              });
            },
          );
        });
      });
    });

    group('Given: 空か空白だけの DB パス', () {
      group('When: 異常系 (openDatabase する)', () {
        group('Then: [N-031-02] - 何も開かず作らずに拒否する', () {
          test('[Error] T-WDV-SCH-18: 空文字なら "path is empty or blank" を示す StorageException を投げる', () {
            expect(() => openDatabase(''), _throwsBlankPath);
          });

          test('[Edge] T-WDV-SCH-19: 空白・タブ・改行だけなら "path is empty or blank" を示す StorageException を投げ、その名前の項目を作らない', () {
            const String path = ' \t\n ';

            expect(() => openDatabase(path), _throwsBlankPath);

            expect(
              FileSystemEntity.typeSync(path),
              FileSystemEntityType.notFound,
            );
          });
        });
      });
    });

    group('Given: 親が既存の通常ファイルである DB パス', () {
      group('When: 異常系 (親ディレクトリを作れない)', () {
        test(
          '[Error] T-WDV-SCH-11: パスと OS エラーを持つ StorageException を投げる',
          () async {
            await _withBlockedDbPath((String path, File blocker) async {
              final String osError = _parentCreationOsError(path);

              expect(
                () => openDatabase(path),
                _throwsOpenFailure(path, osError),
              );
            });
          },
        );

        test('[Error] T-WDV-SCH-12: 邪魔をしているファイルは変わらない', () async {
          await _withBlockedDbPath((String path, File blocker) async {
            expect(() => openDatabase(path), throwsA(isA<StorageException>()));

            expect(blocker.readAsBytesSync(), _blockerBytes);
          });
        });
      });
    });

    group('Given: 既存のディレクトリである DB パス', () {
      group('When: 異常系 (openDatabase する)', () {
        test('[Error] T-WDV-SCH-13: パスを示す StorageException を投げる', () async {
          await withDbPath((String path) async {
            Directory(path).createSync();

            expect(
              () => openDatabase(path),
              _throwsOpenFailure(path, 'Failed to open or initialize'),
            );
          });
        });
      });
    });
  });
}
