// src: lib/store/__tests__/store_helpers.dart
// @(#) : shared helpers for the store specs (temp DB, raw access, samples)
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:async';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/store/sqlite_store.dart';

// temp DB and store lifecycle

/// Creates a fresh temp directory, runs [body] with a DB path in it, then deletes it.
///
/// [body] receives the path of a DB file that does not exist yet. Every store and
/// raw connection on it must be closed before [body] returns (Windows keeps an
/// open file locked).
Future<void> withDbPath(Future<void> Function(String path) body) async {
  final Directory dir = Directory.systemTemp.createTempSync('kallr_store_');
  try {
    await body('${dir.path}${Platform.pathSeparator}mappings.sqlite3');
  } finally {
    dir.deleteSync(recursive: true);
  }
}

/// Opens a store on [path], runs [body] with it, and always closes the store.
///
/// Precondition: [path] is a DB file path that no raw connection holds locked.
/// The store is closed in a `finally`, so it is closed even when [body] throws.
/// Read the table back with a raw connection AFTER this returns.
///
/// [body] receives the opened store; it may be sync or async.
/// [open] opens the store (default [SqliteStore.open]); pass
/// `(p) => openWithStoredRow(p, id, value)` to start from a stored row.
/// Returns the value [body] returned.
Future<T> withStore<T>(
  String path,
  FutureOr<T> Function(SqliteStore store) body, {
  SqliteStore Function(String path)? open,
}) async {
  final SqliteStore store = (open ?? SqliteStore.open)(path);
  try {
    return await body(store);
  } finally {
    store.close();
  }
}

/// Creates the schema, inserts a `machine_id` row with [rowId] and [value]
/// directly, and returns the opened store. Every intermediate Database is closed.
SqliteStore openWithStoredRow(String path, int rowId, String value) {
  SqliteStore.open(path).close();
  final Database db = sqlite3.open(path);
  try {
    db.execute(
      "INSERT INTO settings (id, key, value) VALUES (?, 'machine_id', ?)",
      [rowId, value],
    );
  } finally {
    db.close();
  }
  return SqliteStore.open(path);
}

// raw access (behind the store's back)

/// Runs one SQL statement on [path] through a raw connection, then closes it.
///
/// Precondition: [path] holds an SQLite file (or does not exist yet), and no
/// [SqliteStore] write is in progress on it.
/// - [path]: the DB file path.
/// - [sql]: one statement, with no parameters.
///
/// A failing statement throws [SqliteException] (the connection is still closed).
void rawExecute(String path, String sql) {
  final Database db = sqlite3.open(path);
  try {
    db.execute(sql);
  } finally {
    db.close();
  }
}

/// Runs the query [sql] on [path] through a raw connection and returns the rows
/// after closing it. No store on [path] may hold an open write transaction.
ResultSet rawSelect(String path, String sql) {
  final Database db = sqlite3.open(path);
  try {
    return db.select(sql);
  } finally {
    db.close();
  }
}

/// Reads all `settings` rows of [path] as (id, key, value) triples, by id.
List<List<Object?>> readSettings(String path) => rawSelect(
  path,
  'SELECT id, key, value FROM settings ORDER BY id',
).map((Row r) => <Object?>[r['id'], r['key'], r['value']]).toList();

/// Reads `PRAGMA user_version` of [path].
int readUserVersion(String path) =>
    rawSelect(path, 'PRAGMA user_version').single['user_version'] as int;

/// Reads [column] (a trusted column name of the test) of the only
/// `notifications` row of [path].
Object? readNotificationColumn(String path, String column) =>
    rawSelect(path, 'SELECT $column FROM notifications').single[column];

/// Reads every `notifications` row of [path] as (batch_id, alarm_id, tag, at,
/// title, registered_at) tuples, ordered by id.
List<(String, String, String, String, String, String)> readNotificationRows(
  String path,
) =>
    rawSelect(
          path,
          'SELECT batch_id, alarm_id, tag, at, title, registered_at '
          'FROM notifications ORDER BY id',
        )
        .map(
          (Row r) => (
            r['batch_id'] as String,
            r['alarm_id'] as String,
            r['tag'] as String,
            r['at'] as String,
            r['title'] as String,
            r['registered_at'] as String,
          ),
        )
        .toList();

/// Reads every `notifications` row of [path] as (id, tag, notify_status),
/// ordered by id, superseded rows included.
List<(int, String, int)> readStatusRows(String path) =>
    rawSelect(
          path,
          'SELECT id, tag, notify_status FROM notifications ORDER BY id',
        )
        .map(
          (Row r) =>
              (r['id'] as int, r['tag'] as String, r['notify_status'] as int),
        )
        .toList();

/// Counts the `replacement_queue` rows of [path].
int readQueueRowCount(String path) =>
    rawSelect(path, 'SELECT count(*) AS n FROM replacement_queue').single['n']
        as int;

// sample records

/// Sample [MappingRecord] of the key (b1, a1) (tasks-schedule.md T-05);
/// every field can be overridden.
MappingRecord sampleRecord({
  String batchId = 'b1',
  String alarmId = 'a1',
  String tag = '20261122090000-a1b2c3d4-0123456789abcdef',
  String at = '2026-11-22T12:00:00+09:00',
  String title = 't1',
}) => MappingRecord(
  batchId: batchId,
  alarmId: alarmId,
  tag: tag,
  at: DateTime.parse(at),
  title: title,
  registeredAt: DateTime.parse('2026-11-22T09:00:00'),
);

/// Second record for the key (b1, a1): other tag, at and title than [sampleRecord].
MappingRecord overwritingRecord() => sampleRecord(
  tag: '20261122090000-a1b2c3d4-fedcba9876543210',
  at: '2026-11-23T08:30:00+09:00',
  title: 't2',
);

/// Record for the key (b1, a2): a different alarm of the same batch as [sampleRecord].
MappingRecord otherKeyRecord() => sampleRecord(
  alarmId: 'a2',
  tag: '20261122090000-a1b2c3d4-aaaaaaaaaaaaaaaa',
  at: '2026-11-24T10:00:00+09:00',
  title: 't3',
);

/// Record for the key (b[n], a[n]); its Tag is made from [tagSeed] (default [n])
/// so Tags stay unique.
MappingRecord keyedRecord(int n, {int? tagSeed}) => sampleRecord(
  batchId: 'b$n',
  alarmId: 'a$n',
  tag: '20261122090000-a1b2c3d4-${(tagSeed ?? n).toString().padLeft(16, '0')}',
  title: 't$n',
);

/// Third record for the key (b1, a1), put over the pending row that
/// [putThenReplace] leaves: its tag, at and title differ from both earlier ones.
MappingRecord putOnPendingRecord() => sampleRecord(
  tag: '20261122090000-a1b2c3d4-dddddddddddddddd',
  at: '2026-11-25T15:45:00+09:00',
  title: 't5',
);

// scenarios

/// Puts [sampleRecord] and replaces it with [overwritingRecord].
///
/// Precondition: [store] has no row for the key (b1, a1).
/// Returns the queue id of the replacement.
int putThenReplace(SqliteStore store) {
  store.put(sampleRecord());
  return store.replace(overwritingRecord());
}

/// Leaves only a superseded row for the key (b1, a1): [putThenReplace], then
/// remove, which deletes the pending row (its queue row goes with it).
///
/// Precondition: [store] has no row for the key (b1, a1).
void leaveOnlySupersededRow(SqliteStore store) {
  putThenReplace(store);
  store.remove('b1', 'a1');
}

// matchers

/// Matches a [StorageException] whose message satisfies [message].
Matcher isStorageException(Object? message) => isA<StorageException>().having(
  (StorageException e) => e.message,
  'message',
  message,
);

/// Matcher for the [StorageException] thrown by a failed `put`.
final Matcher throwsSaveFailure = throwsA(
  isStorageException(startsWith('Failed to save the mapping: ')),
);

/// Matcher for the [StorageException] of a `replace` without a current row.
final Matcher throwsNoCurrentRow = throwsA(
  isStorageException(
    startsWith('Failed to replace the mapping: no current row'),
  ),
);
