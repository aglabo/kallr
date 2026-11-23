// src: lib/cli/__tests__/unit/format.unit.spec.dart
// @(#) : unit tests for formatListLine
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/cli/format.dart';

// helpers
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers

/// Rows of a value holding a separator and the field `list` writes for it.
const _separatorCases = <({String name, String value, String field})>[
  (name: 'a tab', value: 'x\ty', field: 'x y'),
  (name: 'a CR', value: 'x\ry', field: 'x y'),
  (name: 'an LF', value: 'x\ny', field: 'x y'),
  (name: 'CR LF', value: 'x\r\ny', field: 'x  y'),
  (name: 'separators at both ends', value: '\tx\n', field: ' x '),
];

/// Rows of a value without tab, CR or LF, which `list` writes as it is.
const _passThroughCases = <({String name, String value})>[
  (name: 'non-ASCII text', value: '起床 ⏰ é'),
  (name: 'spaces', value: '  a  b  '),
  (name: 'backslash escapes as text', value: r'a\tb\r\n'),
  (name: 'other control characters', value: 'a\u000Bb\u000Cc\u2028d'),
  (name: 'an empty value', value: ''),
];

/// The record fields that hold caller-supplied text, and their position in the
/// `list` line.
const _textFields = <({String name, int index})>[
  (name: 'batchId', index: 0),
  (name: 'alarmId', index: 1),
  (name: 'title', index: 4),
];

/// A Tag holding every separator, and the field `list` writes for it.
const _separatedTag = 'x\ty\rz\nw\r\nv';
const _separatedTagField = 'x y z w  v';

/// Builds an `ok` entry that has a record only, whose batchId, alarmId, title
/// and Tag are `b1`, `a1`, `t` and `T1` unless given.
///
/// Returns the new entry.
ScheduleEntry _recordEntry({
  String batchId = 'b1',
  String alarmId = 'a1',
  String title = 't',
  String tag = 'T1',
}) => ScheduleEntry(
  state: EntryState.ok,
  record: MappingRecord(
    batchId: batchId,
    alarmId: alarmId,
    tag: tag,
    at: DateTime.utc(2026, 12, 1, 9),
    title: title,
    registeredAt: DateTime(2026, 11, 30, 12),
  ),
);

/// Builds an entry like [_recordEntry] with [value] in the text field [name]
/// (one of [_textFields]).
///
/// Returns the new entry.
ScheduleEntry _entryWith(String name, String value) => switch (name) {
  'batchId' => _recordEntry(batchId: value),
  'alarmId' => _recordEntry(alarmId: value),
  _ => _recordEntry(title: value),
};

/// Builds an `orphan` entry: a toast with the Tag [tag] and no record.
///
/// Returns the new entry.
ScheduleEntry _orphanEntry({String tag = 'T2'}) => ScheduleEntry(
  state: EntryState.orphan,
  toast: ScheduledToast(
    tag: tag,
    group: kGroup,
    at: DateTime.utc(2026, 12, 1, 9),
  ),
);

/// The fields `list` writes for [_recordEntry] with [field] at [index]; the
/// notification time (4th field) matches anything.
///
/// Returns a new list of 6 matchers or values.
List<Object> _expectedFields(int index, String field) =>
    <Object>['b1', 'a1', 'T1', anything, 't', 'ok']..[index] = field;

// test body

/// `formatListLine` formats one schedule entry as one tab separated line.
void main() {
  /// Separators inside a value never add a field or a line.
  group('T-WDV-FLL: formatListLine', () {
    for (final (i, c) in _separatorCases.indexed) {
      for (final (j, f) in _textFields.indexed) {
        final branch = '${i * _textFields.length + j + 1}'.padLeft(2, '0');
        test(
          '[Edge] T-WDV-FLL-01-$branch: ${c.name} in ${f.name} -> spaces',
          () {
            final line = formatListLine(_entryWith(f.name, c.value));
            expect(line.split('\t'), _expectedFields(f.index, c.field));
          },
        );
      }
    }

    for (final (i, c) in _passThroughCases.indexed) {
      for (final (j, f) in _textFields.indexed) {
        final branch = '${i * _textFields.length + j + 1}'.padLeft(2, '0');
        test(
          '[Normal] T-WDV-FLL-02-$branch: ${c.name} in ${f.name} -> as is',
          () {
            final line = formatListLine(_entryWith(f.name, c.value));
            expect(line.split('\t'), _expectedFields(f.index, c.value));
          },
        );
      }
    }

    test('[Edge] T-WDV-FLL-03: orphan (toast only) -> 6 fields with -', () {
      final line = formatListLine(_orphanEntry());
      expect(line.split('\t'), ['-', '-', 'T2', anything, '-', 'orphan']);
    });

    test('[Edge] T-WDV-FLL-04: separators in the Tag -> spaces', () {
      final entry = _recordEntry(tag: _separatedTag);
      final fields = formatListLine(entry).split('\t');
      expect(fields, ['b1', 'a1', _separatedTagField, anything, 't', 'ok']);
      expect(entry.record!.tag, _separatedTag);
    });

    test('[Edge] T-WDV-FLL-05: separators in an orphan Tag -> spaces', () {
      final entry = _orphanEntry(tag: _separatedTag);
      final fields = formatListLine(entry).split('\t');
      expect(fields, ['-', '-', _separatedTagField, anything, '-', 'orphan']);
      expect(entry.toast!.tag, _separatedTag);
    });
  });
}
