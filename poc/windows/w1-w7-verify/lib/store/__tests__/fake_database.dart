// src: lib/store/__tests__/fake_database.dart
// @(#) : hand-written fake Database and failure builders for the store specs
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:sqlite3/sqlite3.dart';
import 'package:test/fake.dart';

/// Hand-written fake [Database]: only [execute] and [select] are implemented
/// (any other call fails via [Fake]). Records every SQL string in [executedSql].
///
/// [failOn] is called with every SQL string after it is recorded; a non-null
/// result is thrown, null means the statement succeeds. Without [failOn]
/// everything succeeds and [select] returns no row (column `value`).
class FakeDatabase extends Fake implements Database {
  /// Creates a fake that throws what [failOn] returns.
  FakeDatabase({this.failOn});

  /// Decides per SQL string whether to throw (see the class doc).
  final Object? Function(String sql)? failOn;

  /// Every SQL string passed to [execute] or [select], in call order.
  final List<String> executedSql = [];

  /// Records [sql] and throws what [failOn] returns for it.
  @override
  void execute(String sql, [List<Object?> parameters = const []]) {
    _record(sql);
  }

  /// Records [sql], throws what [failOn] returns for it, else returns no row.
  @override
  ResultSet select(String sql, [List<Object?> parameters = const []]) {
    _record(sql);
    return ResultSet(['value'], [null], []);
  }

  void _record(String sql) {
    executedSql.add(sql);
    final Object? failure = failOn?.call(sql);
    if (failure != null) {
      throw failure;
    }
  }
}

/// Builds the [SqliteException] a [FakeDatabase] failure throws.
///
/// [message] is copied by the code under test into its `StorageException`.
/// The error code is the generic one (1).
SqliteException blocked(String message) =>
    SqliteException(extendedResultCode: 1, message: message);

/// Builds a [FakeDatabase.failOn] function from a map of SQL prefix to the
/// object to throw.
///
/// The first entry whose key is a prefix of the SQL decides; no match means the
/// statement succeeds.
Object? Function(String) failOn(Map<String, Object> bySql) =>
    (String sql) => bySql.entries
        .where((MapEntry<String, Object> e) => sql.startsWith(e.key))
        .map((MapEntry<String, Object> e) => e.value)
        .firstOrNull;

/// Builds a [FakeDatabase.failOn] function that fails only the first `INSERT`.
///
/// The returned function keeps state, so build one per fake.
Object? Function(String) failInsertOnce() {
  bool failed = false;
  return (String sql) {
    if (failed || !sql.startsWith('INSERT')) return null;
    failed = true;
    return blocked('insert blocked');
  };
}

/// Returns the write path of [fake]: the statements from the first `BEGIN`
/// onward, with every `INSERT ...` collapsed to `INSERT` and every `UPDATE ...`
/// to `UPDATE`.
List<String> writePath(FakeDatabase fake) =>
    fake.executedSql.skipWhile((String s) => s != 'BEGIN').map((String s) {
      if (s.startsWith('INSERT')) return 'INSERT';
      if (s.startsWith('UPDATE')) return 'UPDATE';
      return s;
    }).toList();
