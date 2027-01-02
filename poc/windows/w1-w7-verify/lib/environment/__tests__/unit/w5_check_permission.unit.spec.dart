// src: lib/environment/__tests__/unit/w5_check_permission.unit.spec.dart
// @(#) : unit tests for the permission field of w5Check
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
import '../mock_notification_environment.dart';
import '../w5_check_helpers.dart';

// internal helpers

// # constants

/// Permissions recorded and observed alike.
const _matching = [('01', 'user'), ('02', 'administrator')];

/// Differing pairs of recorded and observed permission.
const _mismatching = [
  ('01', 'administrator', 'user'),
  ('02', 'user', 'administrator'),
  ('03', 'user', 'system'),
];

/// Recorded values outside `user` / `administrator`, each with the permission
/// observed.
const _disallowed = [
  ('01', 'root', 'user'),
  ('02', 'Administrator', 'administrator'),
  ('03', 'USER', 'user'),
  ('04', 'admin', 'administrator'),
  ('05', 'users', 'user'),
  ('06', ' user ', 'user'),
  ('07', 'administrator ', 'administrator'),
];

/// AUMID records that do not stop the permission from being checked.
const _otherAumidStates = [
  ('01', 'AUMID が未登録', 'com.kallr.app'),
  ('02', 'AUMID 欄が未明確', null),
];

/// Matches the rejection of the recorded permission [value].
Matcher _throwsPermissionRejected(String value) =>
    throwsUsage('permission must be "user" or "administrator": "$value"');

void main() {
  /// w5Check compares the recorded W5 fields with the observed state.
  group('w5Check', () {
    /// Compares the recorded permission with the one the probe observes.
    group('T-WDV-W5P: w5Check の実行権限欄', () {
      group('Given: 記録した実行権限が観測した権限と一致', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, permission) in _matching) {
            test('[Normal] T-WDV-W5P-01-$branch: $permission は match とし、'
                '記録値を持ち observed は null とする', () {
              final report = checkRecord(
                recorded: permission,
                probe: FakePermissionProbe(permission),
              );

              expect(valuesOf(report, 'permission'), [
                (W5FieldStatus.match, permission, null),
              ]);
            });
          }
        });
      });

      group('Given: 記録した実行権限が観測した権限と異なる', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, recorded, observed) in _mismatching) {
            test('[Error] T-WDV-W5P-02-$branch: 記録 $recorded・観測 $observed は'
                ' mismatch とし、両方の値を報告して exitCode は 2 とする', () {
              final report = checkRecord(
                recorded: recorded,
                probe: FakePermissionProbe(observed),
              );

              expect(valuesOf(report, 'permission'), [
                (W5FieldStatus.mismatch, recorded, observed),
              ]);
              expect(report.exitCode, 2);
            });
          }
        });
      });

      group('Given: 実行権限の値が user / administrator 以外', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, recorded, observed) in _disallowed) {
            test('[Error] T-WDV-W5P-03-$branch: "$recorded" は観測が $observed でも'
                '権限を観測せずに UsageException を送出する', () {
              final probe = RecordingPermissionProbe(observed);

              expect(
                () => checkRecord(recorded: recorded, probe: probe),
                _throwsPermissionRejected(recorded),
              );
              expect(probe.calls, 0);
            });
          }

          for (final (branch, state, aumid) in _otherAumidStates) {
            test('[Error] T-WDV-W5P-04-$branch: $stateでも "root" は'
                ' UsageException を送出し、レポートを返さない', () {
              expect(
                () => checkRecord(
                  aumid: aumid,
                  recorded: 'root',
                  env: MockNotificationEnvironment.unregistered(),
                ),
                _throwsPermissionRejected('root'),
              );
            });
          }
        });
      });
    });
  });
}
