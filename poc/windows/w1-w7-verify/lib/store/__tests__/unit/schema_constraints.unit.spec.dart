// src: lib/store/__tests__/unit/schema_constraints.unit.spec.dart
// @(#) : unit tests for the constraints and indexes of the schema openDatabase creates
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/store/schema.dart';

// helpers
import '../store_helpers.dart';

// internal helpers

// constants

/// SQLite extended result code of a failed CHECK constraint.
const int _constraintCheck = 275;

/// SQLite extended result code of a failed FOREIGN KEY constraint.
const int _constraintForeignKey = 787;

/// SQLite extended result code of a failed NOT NULL constraint.
const int _constraintNotNull = 1299;

/// SQLite extended result code of a failed UNIQUE constraint.
const int _constraintUnique = 2067;

// tables

/// notify_status values outside the allowed set 0 / 1 / 2: (ID branch, value).
const List<(String, int)> _invalidStatusCases = [('01', -1), ('02', 3)];

/// Status pairs that collide on one key: (ID branch, first row, second row); 1 = current, 2 = pending.
const List<(String, int, int)> _collidingStatusCases = [
  ('01', 1, 1),
  ('02', 1, 2),
  ('03', 2, 1),
  ('04', 2, 2),
];

/// Status pairs that may share one key: (ID branch, first row, second row); 0 = superseded.
const List<(String, int, int)> _coexistingStatusCases = [
  ('01', 0, 0),
  ('02', 1, 0),
  ('03', 0, 2),
];

/// Accepted lengths at the edges of the CHECKs: (ID branch, column, length).
const List<(String, String, int)> _acceptedLengthCases = [
  ('01', 'group_name', 1),
  ('02', 'group_name', 64),
  ('03', 'tag', 40),
];

/// Lengths just outside the CHECKs: (ID branch, column, length).
const List<(String, String, int)> _rejectedLengthCases = [
  ('01', 'group_name', 0),
  ('02', 'group_name', 65),
  ('03', 'tag', 39),
  ('04', 'tag', 41),
  ('05', 'tag', 0),
  ('06', 'batch_id', 0),
  ('07', 'alarm_id', 0),
];

/// NOT NULL columns of `notifications`: (ID branch, column).
const List<(String, String)> _notNullColumnCases = [
  ('01', 'group_name'),
  ('02', 'tag'),
  ('03', 'batch_id'),
  ('04', 'alarm_id'),
  ('05', 'at'),
  ('06', 'title'),
  ('07', 'registered_at'),
];

/// `settings` rows that a constraint rejects: (ID branch, label, SQL values,
/// expected result code).
const List<(String, String, String, int)> _rejectedSettingCases = [
  ('01', 'key が空文字', "('', 'v')", _constraintCheck),
  ('02', 'key が NULL', "(NULL, 'v')", _constraintNotNull),
  ('03', 'value が NULL', "('k', NULL)", _constraintNotNull),
];

// functions

/// Runs [body] with a connection from [openDatabase] on a new DB, then closes it.
Future<void> _withOpenDb(void Function(Database db) body) =>
    withDbPath((String path) async {
      final Database db = openDatabase(path);
      try {
        body(db);
      } finally {
        db.close();
      }
    });

/// Inserts one notifications row through [db]; the defaults make a valid row.
///
/// - [tagSeed]: one character, repeated to make the 40-character Tag.
/// - [status]: the `notify_status` value; null omits the column, so the DEFAULT applies.
/// - [override]: column values replacing the defaults (a null value inserts NULL).
///
/// A violated constraint throws [SqliteException].
void _insertNotification(
  Database db, {
  String tagSeed = 'a',
  int? status,
  Map<String, Object?> override = const {},
}) {
  final Map<String, Object?> row = {
    'group_name': 'kallr',
    'tag': tagSeed * 40,
    'batch_id': 'b1',
    'alarm_id': 'a1',
    'at': '2026-01-01T00:00:00Z',
    'title': 'title',
    'registered_at': '2026-01-01T00:00:00Z',
    'notify_status': ?status,
    ...override,
  };
  db.execute(
    'INSERT INTO notifications (${row.keys.join(', ')}) '
    'VALUES (${List.filled(row.length, '?').join(', ')})',
    row.values.toList(),
  );
}

/// Inserts notifications rows 1 (key b1/a1, superseded) and 2 (current), then
/// the queue row (new 2, old 1).
void _insertQueuedPair(Database db) {
  _insertNotification(db, tagSeed: 'a', status: 0);
  _insertNotification(db, tagSeed: 'b', status: 2);
  db.execute('INSERT INTO replacement_queue (new_id, old_id) VALUES (2, 1)');
}

/// Reads every `replacement_queue` row through [db] as `[new_id, old_id]`.
List<List<Object?>> _queueRows(Database db) => db
    .select('SELECT new_id, old_id FROM replacement_queue ORDER BY id')
    .map((Row r) => <Object?>[r['new_id'], r['old_id']])
    .toList();

/// Counts the notifications rows through [db].
int _notificationCount(Database db) =>
    db.select('SELECT COUNT(*) AS n FROM notifications').single['n'] as int;

/// Matches a function that throws a [SqliteException] with the extended result code [code].
Matcher _throwsConstraint(int code) => throwsA(
  isA<SqliteException>().having(
    (SqliteException e) => e.extendedResultCode,
    'extendedResultCode',
    code,
  ),
);

// test body

void main() {
  // openDatabase (DDL): the constraints and indexes of the created tables
  // (db-migration.md 2.2), probed with raw inserts.
  group('T-WDV-SCD: openDatabase schema constraints', () {
    group('Given: new DB (db-migration.md 2.2)', () {
      group('When: 正常系 (insert rows the constraints allow)', () {
        test('[Normal] T-WDV-SCD-01: notify_status defaults to 1', () async {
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

        for (final (branch, first, second) in _coexistingStatusCases) {
          test(
            '[Normal] T-WDV-SCD-02-$branch: notify_status $first and $second for the same key are both stored',
            () async {
              await _withOpenDb((Database db) {
                _insertNotification(db, tagSeed: 'a', status: first);
                _insertNotification(db, tagSeed: 'b', status: second);

                expect(_notificationCount(db), 2);
              });
            },
          );
        }

        test('[Normal] T-WDV-SCD-03: the same Tag in another group_name is accepted', () async {
          await _withOpenDb((Database db) {
            _insertNotification(db, status: 0);
            _insertNotification(
              db,
              status: 0,
              override: {'group_name': 'other'},
            );

            expect(_notificationCount(db), 2);
          });
        });

        test('[Normal] T-WDV-SCD-04: the index replacement_queue_pending exists on replacement_queue', () async {
          await _withOpenDb((Database db) {
            expect(
              db
                  .select(
                    "SELECT tbl_name FROM sqlite_master WHERE type = 'index' "
                    "AND name = 'replacement_queue_pending'",
                  )
                  .map((Row r) => r['tbl_name'])
                  .toList(),
              ['replacement_queue'],
            );
          });
        });
      });

      group('When: エッジケース (lengths at the CHECK boundaries)', () {
        for (final (branch, column, length) in _acceptedLengthCases) {
          test(
            '[Edge] T-WDV-SCD-05-$branch: a $column of length $length is accepted',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () =>
                      _insertNotification(db, override: {column: 'g' * length}),
                  returnsNormally,
                );
              });
            },
          );
        }

        for (final (branch, column, length) in _rejectedLengthCases) {
          test(
            '[Error] T-WDV-SCD-06-$branch: a $column of length $length fails the CHECK',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () =>
                      _insertNotification(db, override: {column: 'g' * length}),
                  _throwsConstraint(_constraintCheck),
                );
              });
            },
          );
        }
      });

      group('When: 異常系 (insert rows the constraints reject)', () {
        for (final (branch, status) in _invalidStatusCases) {
          test(
            '[Error] T-WDV-SCD-07-$branch: notify_status $status fails the CHECK',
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

        for (final (branch, first, second) in _collidingStatusCases) {
          test(
            '[Error] T-WDV-SCD-08-$branch: notify_status $second after $first for the same key '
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

        test('[Error] T-WDV-SCD-09: the same Tag in the same group_name violates UNIQUE', () async {
          await _withOpenDb((Database db) {
            _insertNotification(db, status: 0);

            // Superseded rows are outside notifications_current.
            expect(
              () => _insertNotification(db, status: 0),
              _throwsConstraint(_constraintUnique),
            );
          });
        });

        for (final (branch, column) in _notNullColumnCases) {
          test(
            '[Error] T-WDV-SCD-10-$branch: a NULL $column fails NOT NULL',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () => _insertNotification(db, override: {column: null}),
                  _throwsConstraint(_constraintNotNull),
                );
              });
            },
          );
        }

        for (final (branch, label, values, code) in _rejectedSettingCases) {
          test(
            '[Error] T-WDV-SCD-11-$branch: a settings row whose $label is rejected',
            () async {
              await _withOpenDb((Database db) {
                expect(
                  () => db.execute(
                    'INSERT INTO settings (key, value) VALUES $values',
                  ),
                  _throwsConstraint(code),
                );
              });
            },
          );
        }
      });
    });

    group('Given: settings already has a machine_id row', () {
      group(
        'When: 異常系 (a second row with the same key machine_id is INSERTed)',
        () {
          test('[Error] T-WDV-SCD-12: the INSERT is rejected by the unique constraint on settings.key and one row remains', () async {
            await _withOpenDb((Database db) {
              db.execute(
                "INSERT INTO settings (key, value) VALUES ('machine_id', 'a1b2c3d4')",
              );

              expect(
                () => db.execute(
                  "INSERT INTO settings (key, value) VALUES ('machine_id', 'b2c3d4e5')",
                ),
                _throwsConstraint(_constraintUnique),
              );

              expect(
                db
                    .select('SELECT key, value FROM settings')
                    .map((Row r) => <Object?>[r['key'], r['value']])
                    .toList(),
                [
                  ['machine_id', 'a1b2c3d4'],
                ],
              );
            });
          });
        },
      );
    });

    group('Given: notifications と replacement_queue の行 (外部キー)', () {
      group('When: 異常系 (存在しない new_id を INSERT する)', () {
        test('[Error] T-WDV-SCD-13: 外部キー制約で拒否される', () async {
          await _withOpenDb((Database db) {
            expect(
              () => db.execute(
                'INSERT INTO replacement_queue (new_id, old_id) VALUES (99, NULL)',
              ),
              _throwsConstraint(_constraintForeignKey),
            );
          });
        });
      });

      group('When: 状態遷移 (参照される notifications の行を DELETE する)', () {
        test(
          '[Normal] T-WDV-SCD-14: 新行 (new_id) の削除はキュー行も削除する (CASCADE)',
          () async {
            await _withOpenDb((Database db) {
              _insertQueuedPair(db);

              db.execute('DELETE FROM notifications WHERE id = 2');

              expect(_queueRows(db), isEmpty);
            });
          },
        );

        test('[Normal] T-WDV-SCD-15: 旧行 (old_id) の削除は old_id を NULL にする (SET NULL)', () async {
          await _withOpenDb((Database db) {
            _insertQueuedPair(db);

            db.execute('DELETE FROM notifications WHERE id = 1');

            expect(_queueRows(db), [
              [2, null],
            ]);
          });
        });
      });
    });
  });
}
