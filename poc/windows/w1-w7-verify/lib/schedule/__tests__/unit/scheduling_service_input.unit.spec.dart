// src: lib/schedule/__tests__/unit/scheduling_service_input.unit.spec.dart
// @(#) : unit tests for SchedulingService input normalization and validation
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'dart:convert';

import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';

// helpers
import '../fixtures.dart';

// internal helpers

// types

/// An operation called with one argument set to a value that must be rejected.
typedef _Rejection = ({
  String branch,
  String op,
  String value,
  void Function(ServiceFixture f, String value) call,
});

// constants

/// Notification time of `OLD`, later than the clock of the fixture.
final DateTime _oldAt = DateTime(2026, 11, 22, 11);

/// Blank values: nothing is left after trimming.
const _blanks = ['', '   ', '\t', '\n', '\u3000'];

/// Blank batchId or alarmId for add and cancel (T-WDV-SVN-08).
final _blankIds = [
  for (final (i, (op, name, value)) in [
    for (final op in ['add', 'cancel'])
      for (final name in ['batchId', 'alarmId'])
        for (final value in _blanks) (op, name, value),
  ].indexed)
    (branch: '${i + 1}'.padLeft(2, '0'), op: op, name: name, value: value),
];

/// Blank aumid values (T-WDV-SVN-09).
final List<_Rejection> _blankAumids = [
  (branch: '01', op: 'add', value: '   ', call: _addAumid),
  (branch: '02', op: 'reRegisterAll', value: '   ', call: _reRegisterAumid),
];

/// Aumid values with a disallowed character (T-WDV-SVN-10).
///
/// The set of characters is the subject of the requireAumid tests. Here a
/// non-ASCII character, an inner space and a backslash are rejected through
/// both operations, as the service requirements name them.
final List<_Rejection> _badAumids = [
  (branch: '01', op: 'add', value: 'Kallr.テスト', call: _addAumid),
  (
    branch: '02',
    op: 'reRegisterAll',
    value: 'Kallr.テスト',
    call: _reRegisterAumid,
  ),
  (branch: '03', op: 'add', value: 'Kallr Test', call: _addAumid),
  (branch: '04', op: 'add', value: r'Kallr\Test', call: _addAumid),
  (
    branch: '05',
    op: 'reRegisterAll',
    value: 'Kallr Test',
    call: _reRegisterAumid,
  ),
  (
    branch: '06',
    op: 'reRegisterAll',
    value: r'Kallr\Test',
    call: _reRegisterAumid,
  ),
];

/// Ids with surrounding spaces and the key add uses (T-WDV-SVN-01, 02).
const _paddedIds = [
  (branch: '01', name: 'batchId', batchId: ' b1 ', alarmId: 'a1'),
  (branch: '02', name: 'alarmId', batchId: 'b1', alarmId: ' a1 '),
];

// functions

/// Runs add with [value] as the aumid.
void _addAumid(ServiceFixture f, String value) => f.add(aumid: value);

/// Runs reRegisterAll with [value] as the aumid.
void _reRegisterAumid(ServiceFixture f, String value) =>
    f.reRegisterAll(aumid: value);

/// Fixture that holds `OLD` for b1/a1 in the table and the schedule.
ServiceFixture _storedOld() => ServiceFixture()..store(recordOf(at: _oldAt));

/// Asserts that [call] is rejected with [message] before any side effect:
/// no environment check, and no table or scheduler call.
void _expectRejectedUntouched(
  void Function(ServiceFixture f) call,
  Matcher message,
) {
  final f = ServiceFixture();

  expect(
    () => call(f),
    throwsA(isA<UsageException>().having((e) => e.message, 'message', message)),
  );

  expect(f.log, isEmpty);
}

/// Tests for the input handling of SchedulingService.
void main() {
  /// Trims batchId, alarmId and aumid, and rejects empty values before any side effect.
  group('T-WDV-SVN: SchedulingService input normalization and validation', () {
    group('Given: an id has surrounding spaces', () {
      group('When: add is called', () {
        group('Then: [T-18-01] [T-18-02] - the trimmed id is used', () {
          for (final (:branch, :name, :batchId, :alarmId) in _paddedIds) {
            test(
              '[Normal] T-WDV-SVN-01-$branch: a padded $name is returned trimmed',
              () {
                final record = ServiceFixture().add(
                  batchId: batchId,
                  alarmId: alarmId,
                );

                expect((record.batchId, record.alarmId), ('b1', 'a1'));
              },
            );
          }

          for (final (:branch, :name, :batchId, :alarmId) in _paddedIds) {
            test(
              '[Normal] T-WDV-SVN-02-$branch: a padded $name is stored under the trimmed key',
              () {
                final f = ServiceFixture();

                final record = f.add(batchId: batchId, alarmId: alarmId);

                expect(f.table.get('b1', 'a1'), record);
              },
            );
          }
        });
      });
    });

    group('Given: an id has an inner space', () {
      group('When: add is called', () {
        group('Then: the inner space is kept', () {
          test(
            '[Edge] T-WDV-SVN-03: the id is stored with its inner space',
            () {
              final f = ServiceFixture();

              final record = f.add(batchId: ' b 1 ', alarmId: 'a 1');

              expect((record.batchId, record.alarmId), ('b 1', 'a 1'));
              expect(f.table.get('b 1', 'a 1'), record);
            },
          );
        });
      });
    });

    group('Given: b1/a1 is stored and an id has surrounding spaces', () {
      group('When: cancel is called', () {
        group('Then: [T-18-03] [T-18-04] - the trimmed key is cancelled', () {
          for (final (:branch, :name, :batchId, :alarmId) in _paddedIds) {
            test(
              '[Normal] T-WDV-SVN-04-$branch: with a padded $name the record and the toast are gone',
              () {
                final f = _storedOld();

                f.cancel(batchId: batchId, alarmId: alarmId);

                expect(f.table.get('b1', 'a1'), isNull);
                expect(f.scheduledTags(), isEmpty);
              },
            );
          }
        });
      });

      group('When: add is called', () {
        group('Then: [T-18-17] - the same key is replaced', () {
          test('[Edge] T-WDV-SVN-05: OLD is removed after the new add', () {
            final f = _storedOld();

            f.add(batchId: ' b1 ');

            expect(f.log.where(schedulerWrites.contains), [
              'scheduler.add',
              'scheduler.remove',
            ]);
            expect(f.scheduledTags(), [add1Tag]);
          });
        });
      });
    });

    group('Given: aumid has every allowed symbol and surrounding spaces', () {
      group('When: add is called', () {
        group('Then: [T-18-05] [T-18-20] - the trimmed aumid is accepted', () {
          test(
            '[Normal] T-WDV-SVN-06: env.check receives the trimmed aumid',
            () {
              final f = ServiceFixture();

              final record = f.add(aumid: ' Kallr_Test-1.0 ');

              expect((record.batchId, record.alarmId), ('b1', 'a1'));
              expect(f.env.checked, ['Kallr_Test-1.0']);
            },
          );
        });
      });

      group('When: reRegisterAll is called', () {
        group('Then: [T-18-06] [T-18-21] - the trimmed aumid is accepted', () {
          test('[Normal] T-WDV-SVN-07: env.check receives the trimmed aumid and the record is registered', () {
            final f = ServiceFixture()
              ..store(recordOf(at: _oldAt), scheduled: false);

            final report = f.reRegisterAll(aumid: ' Kallr_Test-1.0 ');

            expect(report.registered.map((r) => r.tag), [oldTag]);
            expect(report.exitCode, 0);
            expect(f.env.checked, ['Kallr_Test-1.0']);
          });
        });
      });
    });

    group('Given: batchId or alarmId is blank', () {
      group('When: add or cancel is called', () {
        group('Then: [T-18-07] [T-18-08] [T-18-09] [T-18-10] [T-18-11] [T-18-12] [T-18-13] [T-18-14] - it is rejected before any side effect', () {
          for (final (:branch, :op, :name, :value) in _blankIds) {
            test(
              '[Error] T-WDV-SVN-08-$branch: $op($name: ${jsonEncode(value)}) -> UsageException',
              () {
                _expectRejectedUntouched((f) {
                  final batchId = name == 'batchId' ? value : 'b1';
                  final alarmId = name == 'alarmId' ? value : 'a1';
                  op == 'add'
                      ? f.add(batchId: batchId, alarmId: alarmId)
                      : f.cancel(batchId: batchId, alarmId: alarmId);
                }, equals('$name must not be empty'));
              },
            );
          }
        });
      });
    });

    group('Given: aumid is blank', () {
      group('When: add or reRegisterAll is called', () {
        group('Then: [T-18-15] [T-18-16] - it is rejected before any side effect', () {
          for (final (:branch, :op, :value, :call) in _blankAumids) {
            test(
              '[Error] T-WDV-SVN-09-$branch: $op(aumid: ${jsonEncode(value)}) -> UsageException',
              () {
                _expectRejectedUntouched(
                  (f) => call(f, value),
                  equals('AUMID must not be empty'),
                );
              },
            );
          }
        });
      });
    });

    group('Given: aumid has a disallowed character', () {
      group('When: add or reRegisterAll is called', () {
        group('Then: [T-18-18] [T-18-19] - it is rejected before any side effect', () {
          for (final (:branch, :op, :value, :call) in _badAumids) {
            test(
              '[Error] T-WDV-SVN-10-$branch: $op(aumid: $value) -> UsageException',
              () {
                _expectRejectedUntouched(
                  (f) => call(f, value),
                  equals('AUMID may contain only A-Z a-z 0-9 _ . -: $value'),
                );
              },
            );
          }
        });
      });
    });
  });
}
