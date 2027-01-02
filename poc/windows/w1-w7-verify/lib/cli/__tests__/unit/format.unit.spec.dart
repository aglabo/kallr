// src: lib/cli/__tests__/unit/format.unit.spec.dart
// @(#) : unit tests for the output formats of the CLI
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
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/environment/w5_check.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';

// internal helpers

// constants

/// Rows of a value holding a separator and the field `list` writes for it.
const _separatorCases = <({String name, String value, String field})>[
  (name: 'a tab', value: 'x\ty', field: 'x y'),
  (name: 'a CR', value: 'x\ry', field: 'x y'),
  (name: 'an LF', value: 'x\ny', field: 'x y'),
  (name: 'CR LF', value: 'x\r\ny', field: 'x  y'),
  (name: 'separators at both ends', value: '\tx\n', field: ' x '),
  (name: 'separators only', value: '\t\r\n', field: '   '),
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

/// `show` check results and the five lines `show` writes for each.
const _availabilityCases = <({String name, Availability input, String lines})>[
  (
    name: 'ok',
    input: Availability.ok(),
    lines:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: enabled\n'
        'ok: true\n'
        'reason: -',
  ),
  (
    name: 'disabledForApplication',
    input: Availability(
      registered: true,
      displayNameSet: true,
      setting: NotificationSetting.disabledForApplication,
      ok: false,
      reason: 'r1',
    ),
    lines:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: disabledForApplication\n'
        'ok: false\n'
        'reason: r1',
  ),
  (
    name: 'disabledForUser',
    input: Availability(
      registered: true,
      displayNameSet: true,
      setting: NotificationSetting.disabledForUser,
      ok: false,
      reason: 'r2',
    ),
    lines:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: disabledForUser\n'
        'ok: false\n'
        'reason: r2',
  ),
  (
    name: 'disabledByGroupPolicy',
    input: Availability(
      registered: true,
      displayNameSet: true,
      setting: NotificationSetting.disabledByGroupPolicy,
      ok: false,
      reason: 'r3',
    ),
    lines:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: disabledByGroupPolicy\n'
        'ok: false\n'
        'reason: r3',
  ),
  (
    name: 'disabledByManifest',
    input: Availability(
      registered: true,
      displayNameSet: true,
      setting: NotificationSetting.disabledByManifest,
      ok: false,
      reason: 'r4',
    ),
    lines:
        'registered: true\n'
        'displayNameSet: true\n'
        'setting: disabledByManifest\n'
        'ok: false\n'
        'reason: r4',
  ),
  (
    name: 'no setting and no reason',
    input: Availability(registered: false, displayNameSet: false, ok: false),
    lines:
        'registered: false\n'
        'displayNameSet: false\n'
        'setting: (not evaluated)\n'
        'ok: false\n'
        'reason: -',
  ),
];

/// W5 verdicts and the text `w5-check` writes for each.
const _statusCases = <({W5FieldStatus status, String text})>[
  (status: W5FieldStatus.match, text: 'match'),
  (status: W5FieldStatus.mismatch, text: 'mismatch'),
  (status: W5FieldStatus.unclear, text: 'unclear'),
  (status: W5FieldStatus.notChecked, text: 'not checked'),
];

/// W5 values holding a separator and the text `w5-check` writes for each.
const _w5SeparatorCases = <({String name, String value, String text})>[
  (name: 'a tab', value: 'x\ty', text: 'x y'),
  (name: 'a CR', value: 'x\ry', text: 'x y'),
  (name: 'an LF', value: 'x\ny', text: 'x y'),
  (name: 'CR LF', value: 'x\r\ny', text: 'x  y'),
  (
    name: 'an injected line',
    value: 'x\npermission: match',
    text: 'x permission: match',
  ),
];

// functions

/// Builds a record whose batchId, alarmId, title and Tag are `b1`, `a1`, `t`
/// and `T1` unless given, due at [at] (2026-12-01T09:00Z when omitted).
///
/// Returns the new record.
MappingRecord _record({
  String batchId = 'b1',
  String alarmId = 'a1',
  String title = 't',
  String tag = 'T1',
  DateTime? at,
}) => MappingRecord(
  batchId: batchId,
  alarmId: alarmId,
  tag: tag,
  at: at ?? DateTime.utc(2026, 12, 1, 9),
  title: title,
  registeredAt: DateTime(2026, 11, 30, 12),
);

/// Builds an `ok` entry that has a record only; see [_record] for the defaults.
///
/// Returns the new entry.
ScheduleEntry _recordEntry({
  String batchId = 'b1',
  String alarmId = 'a1',
  String title = 't',
  String tag = 'T1',
}) => ScheduleEntry(
  state: EntryState.ok,
  record: _record(batchId: batchId, alarmId: alarmId, title: title, tag: tag),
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

/// Builds a scheduled toast with the Tag [tag], due at [at] (2026-12-01T09:00Z
/// when omitted).
///
/// Returns the new toast.
ScheduledToast _toast({String tag = 'T2', DateTime? at}) => ScheduledToast(
  tag: tag,
  group: kGroup,
  at: at ?? DateTime.utc(2026, 12, 1, 9),
);

/// Builds an `orphan` entry: a toast with the Tag [tag] and no record.
///
/// Returns the new entry.
ScheduleEntry _orphanEntry({String tag = 'T2'}) => ScheduleEntry(
  state: EntryState.orphan,
  toast: _toast(tag: tag),
);

/// The fields `list` writes for [_recordEntry] with [field] at [index]; the
/// notification time (4th field) matches anything.
///
/// Returns a new list of 6 matchers or values.
List<Object> _expectedFields(int index, String field) =>
    <Object>['b1', 'a1', 'T1', anything, 't', 'ok']..[index] = field;

/// Builds a report of the lists given, each empty when omitted.
///
/// Returns the new report.
ReRegisterReport _report({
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

/// Formats a W5 report of one `aumid` field with the values given.
///
/// Returns the formatted text.
String _formatOne({
  W5FieldStatus status = W5FieldStatus.mismatch,
  String? recorded,
  String? observed,
}) => formatW5Report(
  W5Report(
    fields: [
      W5FieldResult(
        field: 'aumid',
        status: status,
        recorded: recorded,
        observed: observed,
      ),
    ],
  ),
);

// test body

/// Output formats of the CLI: one line per `list` entry, and the text of `show`,
/// `re-register-all` and `w5-check`.
void main() {
  /// `formatListLine` formats one schedule entry as one tab separated line.
  group('T-WDV-FLL: formatListLine', () {
    group('Given: a record text field', () {
      group('When: the entry is formatted', () {
        group('Then: separators never add a field or a line', () {
          for (final (i, c) in _separatorCases.indexed) {
            for (final (j, f) in _textFields.indexed) {
              final branch = '${i * _textFields.length + j + 1}'.padLeft(
                2,
                '0',
              );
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
              final branch = '${i * _textFields.length + j + 1}'.padLeft(
                2,
                '0',
              );
              test(
                '[Normal] T-WDV-FLL-02-$branch: ${c.name} in ${f.name} -> as is',
                () {
                  final line = formatListLine(_entryWith(f.name, c.value));
                  expect(line.split('\t'), _expectedFields(f.index, c.value));
                },
              );
            }
          }
        });
      });
    });

    group('Given: an entry with a toast only (orphan)', () {
      group('When: the entry is formatted', () {
        group('Then: the table fields are -', () {
          test('[Edge] T-WDV-FLL-03: orphan -> 6 fields with -', () {
            final line = formatListLine(_orphanEntry());
            expect(line.split('\t'), ['-', '-', 'T2', anything, '-', 'orphan']);
          });
        });
      });
    });

    group('Given: a Tag with separators', () {
      group('When: the entry is formatted', () {
        group('Then: the Tag field has spaces and the entry is unchanged', () {
          test('[Edge] T-WDV-FLL-04-01: record Tag -> spaces', () {
            final entry = _recordEntry(tag: _separatedTag);
            final fields = formatListLine(entry).split('\t');
            expect(fields, [
              'b1',
              'a1',
              _separatedTagField,
              anything,
              't',
              'ok',
            ]);
            expect(entry.record!.tag, _separatedTag);
          });

          test('[Edge] T-WDV-FLL-04-02: orphan Tag -> spaces', () {
            final entry = _orphanEntry(tag: _separatedTag);
            final fields = formatListLine(entry).split('\t');
            expect(fields, [
              '-',
              '-',
              _separatedTagField,
              anything,
              '-',
              'orphan',
            ]);
            expect(entry.toast!.tag, _separatedTag);
          });
        });
      });
    });

    group('Given: a record and a toast of different Tags and times', () {
      group('When: the entry is formatted', () {
        group('Then: the Tag of the record and the time of the toast', () {
          test('[Edge] T-WDV-FLL-05: ok entry -> record Tag, toast time', () {
            final toastAt = DateTime.utc(2026, 12, 2, 10);
            final entry = ScheduleEntry(
              state: EntryState.ok,
              record: _record(),
              toast: _toast(tag: 'T9', at: toastAt),
            );
            final fields = formatListLine(entry).split('\t');
            expect(fields[2], 'T1');
            expect(DateTime.parse(fields[3]), toastAt);
          });
        });
      });
    });

    group('Given: a stale entry', () {
      group('When: the entry is formatted', () {
        group('Then: the state field is stale', () {
          test('[Normal] T-WDV-FLL-06: record only -> state stale', () {
            final entry = ScheduleEntry(
              state: EntryState.stale,
              record: _record(),
            );
            final fields = formatListLine(entry).split('\t');
            expect(fields, ['b1', 'a1', 'T1', anything, 't', 'stale']);
          });
        });
      });
    });

    group('Given: a notification time with seconds and microseconds', () {
      group('When: the entry is formatted', () {
        group('Then: local ISO 8601 with offset of that instant', () {
          test('[Normal] T-WDV-FLL-07: time field -> +hh:mm, same instant', () {
            final at = DateTime.utc(2026, 12, 1, 9, 30, 45, 123, 456);
            final entry = ScheduleEntry(
              state: EntryState.stale,
              record: _record(at: at),
            );
            final field = formatListLine(entry).split('\t')[3];
            expect(
              field,
              matches(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:45\.123456[+-]\d\d:\d\d$'),
            );
            expect(DateTime.parse(field), at);
          });
        });
      });
    });
  });

  /// `formatAvailability` formats the check result of `show`.
  group('T-WDV-FAV: formatAvailability', () {
    group('Given: a check result', () {
      group('When: it is formatted', () {
        group('Then: five name: value lines without a final newline', () {
          for (final (i, c) in _availabilityCases.indexed) {
            final branch = '${i + 1}'.padLeft(2, '0');
            test('[Normal] T-WDV-FAV-01-$branch: ${c.name} -> 5 lines', () {
              expect(formatAvailability(c.input), c.lines);
            });
          }
        });
      });
    });
  });

  /// `formatReRegisterReport` formats the report of `re-register-all`.
  group('T-WDV-FRR: formatReRegisterReport', () {
    group('Given: an empty report', () {
      group('When: it is formatted', () {
        group('Then: four zero counts without a final newline', () {
          test('[Edge] T-WDV-FRR-01: empty -> 4 lines', () {
            expect(
              formatReRegisterReport(_report()),
              'registered: 0\n'
              'failed: 0\n'
              'skippedPast: 0\n'
              'alreadyPresent: 0',
            );
          });
        });
      });
    });

    group('Given: a failed reason with separators', () {
      group('When: it is formatted', () {
        group('Then: the reason stays one field', () {
          test('[Edge] T-WDV-FRR-02: tab, CR, LF in the reason -> spaces', () {
            final report = _report(
              failed: [(record: _record(), reason: 'a\tb\rc\nd\r\ne')],
            );
            expect(formatReRegisterReport(report).split('\n').skip(4), [
              'b1\ta1\tT1\ta b c d  e',
            ]);
          });
        });
      });
    });

    group('Given: several records in every list', () {
      group('When: it is formatted', () {
        group('Then: counts, then the records in list order', () {
          test('[Normal] T-WDV-FRR-03: two per list -> order kept', () {
            MappingRecord of(String id) =>
                _record(batchId: 'b$id', alarmId: 'a$id', tag: 'T$id');
            final report = _report(
              registered: [of('2'), of('1')],
              failed: [
                (record: of('4'), reason: 'r4'),
                (record: of('3'), reason: 'r3'),
              ],
              skippedPast: [of('6'), of('5')],
              alreadyPresent: [of('8'), of('7')],
            );
            expect(
              formatReRegisterReport(report),
              'registered: 2\n'
              'failed: 2\n'
              'skippedPast: 2\n'
              'alreadyPresent: 2\n'
              'b2\ta2\tT2\n'
              'b1\ta1\tT1\n'
              'b4\ta4\tT4\tr4\n'
              'b3\ta3\tT3\tr3\n'
              'b6\ta6\tT6\n'
              'b5\ta5\tT5\n'
              'b8\ta8\tT8\n'
              'b7\ta7\tT7',
            );
          });
        });
      });
    });
  });

  /// `formatW5Report` formats the report of `w5-check`.
  group('T-WDV-FWR: formatW5Report', () {
    group('Given: a field of each status', () {
      group('When: it is formatted', () {
        group('Then: the status text and - for null values', () {
          for (final (i, c) in _statusCases.indexed) {
            final branch = '${i + 1}'.padLeft(2, '0');
            test(
              '[Normal] T-WDV-FWR-01-$branch: ${c.status.name} -> ${c.text}',
              () {
                expect(
                  _formatOne(status: c.status),
                  'aumid: ${c.text} (recorded=-, observed=-)',
                );
              },
            );
          }
        });
      });
    });

    group('Given: a report without fields', () {
      group('When: it is formatted', () {
        group('Then: the text is empty', () {
          test('[Edge] T-WDV-FWR-02: no field -> empty string', () {
            expect(formatW5Report(const W5Report(fields: [])), '');
          });
        });
      });
    });

    group('Given: a recorded or observed value with separators', () {
      group('When: it is formatted', () {
        group('Then: the field stays one line', () {
          for (final (i, c) in _w5SeparatorCases.indexed) {
            final branch = '${i + 1}'.padLeft(2, '0');
            test(
              '[Edge] T-WDV-FWR-03-$branch: ${c.name} in recorded -> spaces',
              () {
                expect(
                  _formatOne(recorded: c.value, observed: 'o'),
                  'aumid: mismatch (recorded=${c.text}, observed=o)',
                );
              },
            );
          }

          for (final (i, c) in _w5SeparatorCases.indexed) {
            final branch = '${i + 1}'.padLeft(2, '0');
            test(
              '[Edge] T-WDV-FWR-04-$branch: ${c.name} in observed -> spaces',
              () {
                expect(
                  _formatOne(recorded: 'r', observed: c.value),
                  'aumid: mismatch (recorded=r, observed=${c.text})',
                );
              },
            );
          }
        });
      });
    });
  });
}
