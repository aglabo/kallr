// src: lib/schedule/__tests__/unit/scheduling_service_cancel.unit.spec.dart
// @(#) : unit tests for SchedulingService.cancel
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';

// helpers
import '../fakes.dart';
import '../fixtures.dart';

// internal helpers

// constants

/// Notification time of the stored records.
final DateTime _at = DateTime(2026, 11, 22, 11).toUtc();

/// Failure of `scheduler.remove`.
const ScheduleException _toastError = ScheduleException(-1);

/// Failure of `table.remove`.
const StorageException _tableError = StorageException('remove failed');

/// Availability of an environment that cannot show notifications.
const Availability _disabled = Availability(
  registered: true,
  displayNameSet: true,
  setting: NotificationSetting.disabledForUser,
  ok: false,
  reason: 'disabledForUser',
);

/// Keys that must stay when b1/a1 is cancelled (T-WDV-SVX-16).
const _otherKeys = [
  (branch: '01', batchId: 'b2', alarmId: 'a2'),
  // Only one half of the key is the same.
  (branch: '02', batchId: 'b1', alarmId: 'a2'),
  (branch: '03', batchId: 'b2', alarmId: 'a1'),
];

// functions

/// Fixture that holds `OLD` for b1/a1 in the table and, unless [scheduled] is
/// false, in the OS schedule. [availability] is what `env.check` returns.
ServiceFixture _stored({
  bool scheduled = true,
  Availability availability = const Availability.ok(),
}) =>
    ServiceFixture(availability: availability)
      ..store(recordOf(at: _at), scheduled: scheduled);

/// Fixture whose replacement of `OLD` by `PND` for b1/a1 stopped before stage 3.
ServiceFixture _pending() =>
    _stored()
      ..queueReplacement(recordOf(tag: pndTag, at: _at), scheduled: true);

/// Matches a call that throws the NotFoundException of the key [key].
Matcher _throwsNotFound(String key) => throwsA(
  isA<NotFoundException>().having(
    (e) => e.message,
    'message',
    'no notification for $key',
  ),
);

/// Tests for SchedulingService.cancel.
void main() {
  /// Removes the toast and then the table record of one key.
  group('T-WDV-SVX: SchedulingService.cancel', () {
    group('Given: b1/a1 = OLD is in the table and the schedule', () {
      group('When: cancel(b1, a1) is called', () {
        group('Then: [T-15-01] - the toast and the record are removed', () {
          test('[Normal] T-WDV-SVX-01: OLD leaves the schedule', () {
            final f = _stored()..cancel();

            expect(f.scheduledTags(), isEmpty);
          });

          test('[Normal] T-WDV-SVX-02: the record leaves the table', () {
            final f = _stored()..cancel();

            expect(f.table.get('b1', 'a1'), isNull);
          });

          test(
            '[Normal] T-WDV-SVX-03: the toast is removed before the record',
            () {
              final f = _stored()..cancel();

              expect(f.log.where((c) => c.contains('.remove(')), [
                'scheduler.remove($oldTag,kallr)',
                'table.remove(b1,a1)',
              ]);
            },
          );
        });
      });
    });

    group('Given: the table is empty', () {
      group('When: cancel(b1, a1) is called', () {
        group(
          'Then: [T-15-02] - NotFoundException is thrown and nothing changes',
          () {
            test('[Error] T-WDV-SVX-04: NotFoundException names the key', () {
              expect(ServiceFixture().cancel, _throwsNotFound('b1/a1'));
            });

            test('[Error] T-WDV-SVX-05: no toast is removed', () {
              final f = ServiceFixture();

              expect(f.cancel, throwsA(isA<NotFoundException>()));

              expect(f.log.where(schedulerWrites.contains), isEmpty);
            });

            test('[Error] T-WDV-SVX-06: the table is not changed', () {
              final f = ServiceFixture();

              expect(f.cancel, throwsA(isA<NotFoundException>()));

              expect(f.log.where(tableWrites.contains), isEmpty);
            });
          },
        );
      });
    });

    group('Given: another key has a pending replacement', () {
      group('When: cancel is called for a key the table does not have', () {
        group(
          'Then: [T-15-02] - NotFoundException is thrown before the resume',
          () {
            test(
              '[Error] T-WDV-SVX-07: the pending replacement is not resumed',
              () {
                final f = _pending();

                expect(
                  () => f.cancel(batchId: 'b9', alarmId: 'a9'),
                  _throwsNotFound('b9/a9'),
                );

                expect(f.log, ['table.get']);
                expect(f.table.pendingRemovals(), hasLength(1));
                expect(f.scheduledTags(), [oldTag, pndTag]);
              },
            );
          },
        );
      });
    });

    group('Given: the resume of a pending replacement fails', () {
      group('When: cancel(b1, a1) is called', () {
        group('Then: the error is passed on and the record is kept', () {
          test(
            '[Error] T-WDV-SVX-08: the cancel fails and removes no record',
            () {
              final f = _pending()
                ..table.failNextCompleteRemoval(
                  const StorageException('completion failed'),
                );

              expect(f.cancel, throwsStorage('completion failed'));

              expect(f.log, isNot(contains('table.remove')));
              expect(f.table.get('b1', 'a1')?.tag, pndTag);
              expect(f.scheduledTags(), [pndTag]);
            },
          );
        });
      });
    });

    group('Given: OLD is stored and scheduled, and scheduler.remove fails', () {
      ServiceFixture failing() =>
          _stored()..scheduler.failNextWith(ToastOp.remove, _toastError);

      group('When: cancel(b1, a1) is called', () {
        group(
          'Then: [T-15-03] - the error is passed on and the record is kept',
          () {
            test(
              '[Error] T-WDV-SVX-09: ScheduleException is passed on as is',
              () {
                expect(failing().cancel, throwsA(same(_toastError)));
              },
            );

            test('[Error] T-WDV-SVX-10: the record is kept', () {
              final f = failing();

              expect(f.cancel, throwsA(isA<ScheduleException>()));

              expect(f.log, isNot(contains('table.remove')));
              expect(f.table.get('b1', 'a1')?.tag, oldTag);
            });
          },
        );
      });
    });

    group('Given: OLD is stored and scheduled, and table.remove fails', () {
      ServiceFixture failing() => _stored()..table.failNextRemove(_tableError);

      group('When: cancel(b1, a1) is called', () {
        group('Then: [T-15-04] - the error is passed on and only the record remains', () {
          test('[Error] T-WDV-SVX-11: StorageException is passed on as is', () {
            expect(failing().cancel, throwsA(same(_tableError)));
          });

          test('[Error] T-WDV-SVX-12: the toast is already removed', () {
            final f = failing();

            expect(f.cancel, throwsA(isA<StorageException>()));

            expect(f.scheduledTags(), isEmpty);
            expect(f.table.get('b1', 'a1')?.tag, oldTag);
          });
        });
      });

      group('When: list() is called after the failed cancel', () {
        group(
          'Then: [T-15-04] - the remaining record is reported as stale',
          () {
            test('[Error] T-WDV-SVX-13: list reports OLD as stale', () {
              final f = failing();
              expect(f.cancel, throwsA(isA<StorageException>()));

              final entries = f.service.list();

              expect(entries.map((e) => (e.record?.tag, e.state)), [
                (oldTag, EntryState.stale),
              ]);
            });
          },
        );
      });
    });

    group('Given: OLD is in the table only, its toast already gone', () {
      group('When: cancel(b1, a1) is called', () {
        group('Then: [T-15-05] - the record is removed without an error', () {
          test('[Edge] T-WDV-SVX-14: the cancel completes', () {
            expect(_stored(scheduled: false).cancel, returnsNormally);
          });

          test('[Edge] T-WDV-SVX-15: the record leaves the table', () {
            final f = _stored(scheduled: false)..cancel();

            expect(f.table.get('b1', 'a1'), isNull);
          });
        });
      });
    });

    group('Given: b1/a1 = OLD and another key = PND are stored and scheduled', () {
      group('When: cancel(b1, a1) is called', () {
        group('Then: [T-15-06] - the other key is unchanged', () {
          for (final (:branch, :batchId, :alarmId) in _otherKeys) {
            test(
              '[Edge] T-WDV-SVX-16-$branch: the record and toast of $batchId/$alarmId remain',
              () {
                final f = _stored()
                  ..store(
                    recordOf(
                      batchId: batchId,
                      alarmId: alarmId,
                      tag: pndTag,
                      at: _at,
                    ),
                  )
                  ..cancel();

                expect(f.table.get(batchId, alarmId)?.tag, pndTag);
                expect(f.scheduledTags(), [pndTag]);
              },
            );
          }
        });
      });
    });

    group('Given: notifications cannot be shown', () {
      group('When: cancel(b1, a1) is called', () {
        group(
          'Then: [T-15-07] - the cancel does not depend on availability',
          () {
            test('[Edge] T-WDV-SVX-17: env.check is not called', () {
              final f = _stored(availability: _disabled)..cancel();

              expect(f.env.checked, isEmpty);
            });

            test('[Edge] T-WDV-SVX-18: the record is removed without UnavailableException', () {
              final f = _stored(availability: _disabled);

              expect(f.cancel, returnsNormally);

              expect(f.table.get('b1', 'a1'), isNull);
            });
          },
        );
      });
    });
  });
}
