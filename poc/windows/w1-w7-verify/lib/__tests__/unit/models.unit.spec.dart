// src: lib/__tests__/unit/models.unit.spec.dart
// @(#) : unit tests for the shared constants and models in models.dart
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/models.dart';

/// Upper limit of the Group length (TAG-R-004).
const int _groupMaxLength = 64;

/// Builds a record; each argument defaults to the value of [_record], so a
/// differing row passes only the field it changes.
///
/// Returns a new instance on every call.
MappingRecord _buildRecord({
  String batchId = 'batch-a',
  String alarmId = 'alarm-a',
  String tag = 'tag-a',
  DateTime? at,
  String title = 'title-a',
  DateTime? registeredAt,
}) => MappingRecord(
  batchId: batchId,
  alarmId: alarmId,
  tag: tag,
  at: at ?? DateTime.utc(2026, 1, 1, 9),
  title: title,
  registeredAt: registeredAt ?? DateTime(2026, 1, 1, 8),
);

/// Base record; every MappingRecord case compares against it.
final MappingRecord _record = _buildRecord();

/// Records that differ from [_record] in exactly one field:
/// (ID branch, title, record).
final List<({String branch, String title, MappingRecord other})>
_differingRecords = [
  (branch: '01', title: 'batchId', other: _buildRecord(batchId: 'batch-b')),
  (branch: '02', title: 'alarmId', other: _buildRecord(alarmId: 'alarm-b')),
  (branch: '03', title: 'tag', other: _buildRecord(tag: 'tag-b')),
  (
    branch: '04',
    title: 'at',
    other: _buildRecord(at: DateTime.utc(2026, 1, 1, 10)),
  ),
  (branch: '05', title: 'title', other: _buildRecord(title: 'title-b')),
  (
    branch: '06',
    title: 'registeredAt',
    other: _buildRecord(registeredAt: DateTime(2026, 1, 1, 7)),
  ),
];

/// Objects that are not a [MappingRecord]: (ID branch, title, object).
final List<({String branch, String title, Object other})> _nonRecords = [
  (branch: '01', title: 'String', other: 'tag-a'),
  (
    branch: '02',
    title: '同じフィールド値の Record',
    other: (
      batchId: 'batch-a',
      alarmId: 'alarm-a',
      tag: 'tag-a',
      at: DateTime.utc(2026, 1, 1, 9),
      title: 'title-a',
      registeredAt: DateTime(2026, 1, 1, 8),
    ),
  ),
];

/// Builds a pending removal; each argument defaults to the value of
/// [_removal], so a differing row passes only the field it changes.
///
/// Returns a new instance, with a new record unless [record] is given.
PendingRemoval _buildRemoval({
  int queueId = 1,
  String oldTag = 'old-tag-a',
  String group = 'group-a',
  MappingRecord? record,
}) => PendingRemoval(
  queueId: queueId,
  oldTag: oldTag,
  group: group,
  record: record ?? _buildRecord(),
);

/// Base pending removal; every PendingRemoval case compares against it.
final PendingRemoval _removal = _buildRemoval();

/// Pending removals that differ from [_removal] in exactly one field:
/// (ID branch, title, pending removal).
final List<({String branch, String title, PendingRemoval other})>
_differingRemovals = [
  (branch: '01', title: 'queueId', other: _buildRemoval(queueId: 2)),
  (branch: '02', title: 'oldTag', other: _buildRemoval(oldTag: 'old-tag-b')),
  (branch: '03', title: 'group', other: _buildRemoval(group: 'group-b')),
  (
    branch: '04',
    title: 'record',
    other: _buildRemoval(record: _buildRecord(title: 'title-b')),
  ),
];

/// Objects that are not a [PendingRemoval]: (ID branch, title, object).
final List<({String branch, String title, Object other})> _nonRemovals = [
  (branch: '01', title: 'String', other: 'old-tag-a'),
  (
    branch: '02',
    title: '同じフィールド値の Record',
    other: (
      queueId: 1,
      oldTag: 'old-tag-a',
      group: 'group-a',
      record: _buildRecord(),
    ),
  ),
];

/// Builds a report; every list is empty unless given.
///
/// Returns a report holding the given lists.
ReRegisterReport _buildReport({
  List<MappingRecord> registered = const [],
  List<({MappingRecord record, String reason})> failed = const [],
  List<MappingRecord> skippedPast = const [],
  List<MappingRecord> alreadyPresent = const [],
}) => ReRegisterReport(
  registered: registered,
  failed: failed,
  skippedPast: skippedPast,
  alreadyPresent: alreadyPresent,
);

/// Reports with exactly one non-empty list other than failed:
/// (ID branch, list name, report).
final List<({String branch, String title, ReRegisterReport report})>
_reportsWithoutFailure = [
  (
    branch: '01',
    title: 'registered',
    report: _buildReport(registered: [_record]),
  ),
  (
    branch: '02',
    title: 'skippedPast',
    report: _buildReport(skippedPast: [_record]),
  ),
  (
    branch: '03',
    title: 'alreadyPresent',
    report: _buildReport(alreadyPresent: [_record]),
  ),
];

/// Tests for models.dart: the kGroup constant, value equality of the record
/// models and the exit code of ReRegisterReport.
void main() {
  /// kGroup: fixed value and length limit.
  group('T-WDV-MDL: kGroup', () {
    group('When: 値を参照する', () {
      test('[Normal] T-WDV-MDL-01: kGroup は kallr で、上限 64 文字以下である', () {
        expect(kGroup, 'kallr');
        expect(kGroup.length, lessThanOrEqualTo(_groupMaxLength));
      });
    });
  });

  /// MappingRecord: value equality over its six fields.
  group('T-WDV-MPR: MappingRecord', () {
    /// Equality: decided by every field.
    group('==', () {
      test('[Normal] T-WDV-MPR-01: 同一値なら等しい', () {
        expect(_record == _buildRecord(), isTrue);
      });

      for (final (:branch, :title, :other) in _differingRecords) {
        test('[Normal] T-WDV-MPR-02-$branch: $title だけが違うと等しくない', () {
          expect(_record == other, isFalse);
        });
      }

      for (final (:branch, :title, :other) in _nonRecords) {
        test('[Edge] T-WDV-MPR-04-$branch: 別の型 ($title) とは等しくない', () {
          expect(_record == other, isFalse);
        });
      }
    });

    /// hashCode: equal values give equal hash codes.
    group('hashCode', () {
      test('[Normal] T-WDV-MPR-03: 同一値なら hashCode が一致する', () {
        expect(_record.hashCode, _buildRecord().hashCode);
      });
    });
  });

  /// PendingRemoval: value equality over its four fields.
  group('T-WDV-PRM: PendingRemoval', () {
    /// Equality: decided by every field.
    group('==', () {
      test('[Normal] T-WDV-PRM-01: 同一値なら等しい', () {
        expect(_removal == _buildRemoval(), isTrue);
      });

      for (final (:branch, :title, :other) in _differingRemovals) {
        test('[Normal] T-WDV-PRM-02-$branch: $title だけが違うと等しくない', () {
          expect(_removal == other, isFalse);
        });
      }

      for (final (:branch, :title, :other) in _nonRemovals) {
        test('[Edge] T-WDV-PRM-04-$branch: 別の型 ($title) とは等しくない', () {
          expect(_removal == other, isFalse);
        });
      }
    });

    /// hashCode: equal values give equal hash codes.
    group('hashCode', () {
      test('[Normal] T-WDV-PRM-03: 同一値なら hashCode が一致する', () {
        expect(_removal.hashCode, _buildRemoval().hashCode);
      });
    });
  });

  /// ReRegisterReport: process exit code of a re-registration run.
  group('T-WDV-RRR: ReRegisterReport', () {
    /// exitCode: decided only by whether failed is empty.
    group('exitCode', () {
      test('[Edge] T-WDV-RRR-01: すべてのリストが空なら 0 である', () {
        expect(_buildReport().exitCode, 0);
      });

      test('[Error] T-WDV-RRR-02: failed が空でなければ 2 である', () {
        final report = _buildReport(
          failed: [(record: _record, reason: 'rejected')],
        );
        expect(report.exitCode, 2);
      });

      for (final (:branch, :title, :report) in _reportsWithoutFailure) {
        test('[Normal] T-WDV-RRR-03-$branch: $title だけが空でなければ 0 である', () {
          expect(report.exitCode, 0);
        });
      }
    });
  });
}
