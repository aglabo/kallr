// src: lib/environment/__tests__/unit/w5_check_unclear.unit.spec.dart
// @(#) : unit tests for unclear and unchecked fields of w5Check
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/w5_check.dart';

// helpers
import '../fakes.dart';
import '../matchers.dart';
import '../w5_check_helpers.dart';

// internal helpers

// # constants

/// Each W5 field with the helper that runs w5Check with a given value recorded
/// in that field.
const _fieldRunners = [
  ('aumid', _withAumid),
  ('permission', _withPermission),
  ('install-method', _withInstallMethod),
];

/// Every pair of a field of [_fieldRunners] and a value of [unclearValues].
final _unclearRows = [
  for (final (field, run) in _fieldRunners)
    for (final value in unclearValues) (field, run, value),
];

/// Fields left unclear with their branch ID and the value that leaves them so.
const _exitCodeRows = [
  ('01', 'aumid', _withAumid, '記載なし'),
  ('02', 'permission', _withPermission, null),
  ('03', 'install-method', _withInstallMethod, null),
];

/// Clear install methods, which are reported but never compared.
const _installMethods = [('01', 'unpackaged'), ('02', 'msix')];

/// Values close to `記載なし`, which are clear values.
const _nearUnclearValues = [('01', '記載 なし'), ('02', '記載無し')];

// # functions

/// Runs w5Check with [value] recorded as the AUMID.
W5Report _withAumid(String? value) => checkRecord(aumid: value);

/// Runs w5Check with [value] recorded as the permission.
W5Report _withPermission(String? value) => checkRecord(recorded: value);

/// Runs w5Check with [value] recorded as the install method.
W5Report _withInstallMethod(String? value) => checkRecord(installMethod: value);

/// Two-digit branch number of the row at [index].
String _branch(int index) => '${index + 1}'.padLeft(2, '0');

void main() {
  /// w5Check compares the recorded W5 fields with the observed state.
  group('w5Check', () {
    /// Blank, unspecified and `記載なし` records, and the unchecked field.
    group('T-WDV-W5U: w5Check の未明確な欄と照合しない欄', () {
      group('Given: 記録の欄の値が指定なし、記載なし または空白', () {
        group('When: w5Check を呼ぶ', () {
          for (final (index, (field, run, value)) in _unclearRows.indexed) {
            test(
              '[Error] T-WDV-W5U-01-${_branch(index)}: $field 欄の値が "$value" なら'
              ' unclear とし、recorded と observed は null とする',
              () {
                final report = run(value);

                expect(valuesOf(report, field), [
                  (W5FieldStatus.unclear, null, null),
                ]);
              },
            );
          }

          for (final (branch, field, run, value) in _exitCodeRows) {
            test('[Error] T-WDV-W5U-02-$branch: $field 欄が "$value" で未明確なら'
                ' exitCode は 2 とする', () {
              expect(run(value).exitCode, 2);
            });
          }
        });
      });

      group('Given: AUMID 欄が未明確', () {
        group('When: 実際の環境で w5Check を呼ぶ', () {
          group('Then: [T-09-18] - unclear とし、登録を照合しない', () {
            for (final (index, value) in unclearValues.indexed) {
              test('[Edge] T-WDV-W5U-03-${_branch(index)}: "$value" は'
                  ' registry にも設定にも触れず unclear とする', () {
                late final W5Report report;

                expectUntouched(
                  (env) => report = checkRecord(aumid: value, env: env),
                  returnsNormally,
                );
                expect(valuesOf(report, 'aumid'), [
                  (W5FieldStatus.unclear, null, null),
                ]);
              });
            }
          });
        });
      });

      group('Given: 実行権限欄が未明確', () {
        group('When: w5Check を呼ぶ', () {
          for (final (index, value) in unclearValues.indexed) {
            test(
              '[Edge] T-WDV-W5U-04-${_branch(index)}: "$value" なら権限を観測しない',
              () {
                final probe = RecordingPermissionProbe('user');

                final report = checkRecord(recorded: value, probe: probe);

                expect(probe.calls, 0);
                expect(valuesOf(report, 'permission'), [
                  (W5FieldStatus.unclear, null, null),
                ]);
              },
            );
          }
        });
      });

      group('Given: インストール方式欄に値を記録した', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, method) in _installMethods) {
            test('[Normal] T-WDV-W5U-05-$branch: "$method" は notChecked で'
                '記録値を表示し、exitCode は 0 とする', () {
              final report = _withInstallMethod(method);

              expect(valuesOf(report, 'install-method'), [
                (W5FieldStatus.notChecked, method, null),
              ]);
              expect(report.exitCode, 0);
            });
          }
        });
      });

      group('Given: 記録の欄が 記載なし に近いが異なる値', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, value) in _nearUnclearValues) {
            test('[Error] T-WDV-W5U-06-$branch: 実行権限欄の "$value" は unclear にせず'
                ' UsageException を送出する', () {
              expect(
                () => _withPermission(value),
                throwsUsage(
                  'permission must be "user" or "administrator": "$value"',
                ),
              );
            });
          }

          for (final (branch, value) in _nearUnclearValues) {
            test('[Edge] T-WDV-W5U-07-$branch: インストール方式欄の "$value" は'
                ' notChecked とする', () {
              final report = _withInstallMethod(value);

              expect(valuesOf(report, 'install-method'), [
                (W5FieldStatus.notChecked, value, null),
              ]);
            });
          }
        });
      });
    });
  });
}
