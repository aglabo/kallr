// src: lib/store/__tests__/replacement_queue_helpers.dart
// @(#) : shared helpers for the replacement queue specs (records, scenarios, reads)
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
import 'store_helpers.dart';

// Tags

/// Tag of the old (current) row used by the replace cases (OLD).
const String oldTag = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Tag of the new (pending) row used by the replace cases (PND).
const String newTag = '20261122093000-a1b2c3d4-0123456789abcdef';

/// Tag of the second new (pending) row, replacing PND (PN2).
const String newTag2 = '20261122100000-a1b2c3d4-0123456789abcdef';

/// Tag of the old row of the key (b2, a2).
const String oldTagB2 = '20261122091000-a1b2c3d4-0123456789abcdef';

/// Tag of the new (pending) row of the key (b2, a2).
const String newTagB2 = '20261122103000-a1b2c3d4-0123456789abcdef';

// records

/// Record of the key (b1, a1) with [tag], [at] and [title]; `registeredAt` is fixed.
MappingRecord queueRecord(String tag, String at, String title) => MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: tag,
  at: DateTime.parse(at),
  title: title,
  registeredAt: DateTime.parse('2026-11-22T09:00:00'),
);

/// Old record (OLD) that is current before the replace.
MappingRecord oldRecord() =>
    queueRecord(oldTag, '2026-11-22T12:00:00+09:00', '旧');

/// New record (PND) that replaces [oldRecord].
MappingRecord newRecord() =>
    queueRecord(newTag, '2026-11-22T13:00:00+09:00', '新');

/// Second new record (PN2) that replaces [newRecord] while it is still pending.
MappingRecord newRecord2() =>
    queueRecord(newTag2, '2026-11-22T14:00:00+09:00', '新2');

/// Record of the key (b2, a2) with [tag] and [at].
MappingRecord recordB2(String tag, String at) => MappingRecord(
  batchId: 'b2',
  alarmId: 'a2',
  tag: tag,
  at: DateTime.parse(at),
  title: 'b2',
  registeredAt: DateTime.parse('2026-11-22T09:00:00'),
);

/// New record of the key (b2, a2) that replaces its old row (same values in every use).
MappingRecord newRecordB2() => recordB2(newTagB2, '2026-11-22T13:30:00+09:00');

// scenarios

/// Puts [oldRecord] and replaces it with [newRecord] on a store at [path].
///
/// Returns the value of `replace`. Read the tables back AFTER this returns.
Future<int> putOldThenReplace(String path) =>
    withStore(path, (SqliteStore store) {
      store.put(oldRecord());
      return store.replace(newRecord());
    });

/// On [store]: puts [oldRecord], replaces it with [newRecord] and completes the
/// removal of the queued old row.
///
/// Returns the queueId of that (now completed) queue row.
int putReplaceComplete(SqliteStore store) {
  store.put(oldRecord());
  final int queueId = store.replace(newRecord());
  store.completeRemoval(queueId);
  return queueId;
}

/// On [store]: puts [oldRecord], replaces it with [newRecord], then puts the old
/// row of (b2, a2) and replaces it with [newRecordB2]. Both removals stay pending.
///
/// Returns the queueId of the first (b1, a1) replace.
int putAndReplaceB1ThenB2(SqliteStore store) {
  store.put(oldRecord());
  final int queueId1 = store.replace(newRecord());
  store.put(recordB2(oldTagB2, '2026-11-22T12:30:00+09:00'));
  store.replace(newRecordB2());
  return queueId1;
}

// raw reads

/// Both tables as (`notifications` rows, `replacement_queue` rows).
typedef Tables = (List<(int, String, int)>, List<(int, int, int?)>);

/// Reads every `replacement_queue` row of [path] as (id, new_id, old_id), by id.
List<(int, int, int?)> readQueue(String path) =>
    rawSelect(
          path,
          'SELECT id, new_id, old_id FROM replacement_queue ORDER BY id',
        )
        .map((r) => (r['id'] as int, r['new_id'] as int, r['old_id'] as int?))
        .toList();

/// Reads both tables of the DB at [path]; no store on it may hold an open
/// transaction. See [readStatusRows] and [readQueue].
Tables readTables(String path) => (readStatusRows(path), readQueue(path));

/// Reads (tag, notify_status) of every `notifications` row of [path], by id.
List<(String, int)> readTagStatuses(String path) => [
  for (final (_, String tag, int status) in readStatusRows(path)) (tag, status),
];

/// Reads `notify_status` of the only `notifications` row of [path] tagged [tag].
int readStatus(String path, String tag) =>
    readTagStatuses(path).singleWhere((r) => r.$1 == tag).$2;

/// Reads the physical id of the only `notifications` row of [path] tagged [tag].
int readId(String path, String tag) =>
    readStatusRows(path).singleWhere((r) => r.$2 == tag).$1;

// matchers

/// Matcher for a [StorageException] thrown by a closure, whose message starts
/// with [prefix] and contains [reason].
Matcher throwsStorageFailure(String prefix, String reason) =>
    throwsA(isStorageException(allOf(startsWith(prefix), contains(reason))));

/// Expects [pending] to hold exactly one removal, with [tag] as its old Tag and
/// [record] as its new record.
void expectSinglePending(
  List<PendingRemoval> pending,
  String tag,
  MappingRecord record,
) {
  expect(pending, hasLength(1));
  expect(pending.single.oldTag, tag);
  expect(pending.single.record, record);
}
