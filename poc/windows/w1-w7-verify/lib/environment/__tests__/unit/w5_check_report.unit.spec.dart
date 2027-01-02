// src: lib/environment/__tests__/unit/w5_check_report.unit.spec.dart
// @(#) : unit tests for the report of w5Check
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
import 'package:w1_w7_verify/environment/permission_probe.dart';
import 'package:w1_w7_verify/errors.dart';

import '../fakes.dart';
import '../mock_notification_environment.dart';
import '../w5_check_helpers.dart';

// internal helpers

// # constants

/// Permissions recorded and observed alike, for the all-clear exit code.
const _matchingPermissions = [('01', 'user'), ('02', 'administrator')];

// # types

/// [MockNotificationEnvironment] whose [isRegistered] throws [error].
class _ThrowingNotificationEnvironment extends MockNotificationEnvironment {
  /// Creates the mock throwing [error].
  _ThrowingNotificationEnvironment(this.error) : super.ok();

  /// Failure thrown by [isRegistered].
  final RegistryException error;

  /// Always throws [error] instead of answering for [aumid].
  @override
  bool isRegistered(String aumid) => throw error;
}

/// [PermissionProbe] whose [current] throws [error].
class _ThrowingPermissionProbe implements PermissionProbe {
  /// Creates the fake throwing [error].
  const _ThrowingPermissionProbe(this.error);

  /// Failure thrown by [current].
  final RegistryException error;

  /// Always throws [error] instead of observing a permission.
  @override
  String current() => throw error;
}

// # functions

/// Runs w5Check with no permission recorded, in an environment where the AUMID
/// is not registered, so a mismatch and an unclear field occur together.
W5Report _checkUnregisteredWithoutPermission() => checkRecord(
  recorded: null,
  env: MockNotificationEnvironment.unregistered(),
);

void main() {
  /// w5Check compares the recorded W5 fields with the observed state.
  group('w5Check', () {
    /// Field order, exit code, read-only behaviour and failure propagation.
    group('T-WDV-W5C: w5Check のレポート', () {
      group('Given: 3 欄が明確で記録が実態と一致', () {
        group('When: w5Check を呼ぶ', () {
          test('[Normal] T-WDV-W5C-01: aumid、permission、install-method の 3 欄をこの順で返す', () {
            final report = checkRecord();

            expect(report.fields.map((r) => r.field), [
              'aumid',
              'permission',
              'install-method',
            ]);
          });

          for (final (branch, permission) in _matchingPermissions) {
            test('[Normal] T-WDV-W5C-02-$branch: 実行権限 $permission で'
                '全欄が match / notChecked なら exitCode は 0 とする', () {
              final report = checkRecord(
                recorded: permission,
                probe: FakePermissionProbe(permission),
              );

              expect(report.exitCode, 0);
            });
          }
        });
      });

      group('Given: 不一致と未明確が別の欄に同時にある', () {
        group('When: w5Check を呼ぶ', () {
          test('[Edge] T-WDV-W5C-03: 実行権限欄が未明確でも AUMID 欄は mismatch とする', () {
            final report = _checkUnregisteredWithoutPermission();

            expect(valuesOf(report, 'aumid'), [
              (W5FieldStatus.mismatch, 'com.kallr.app', '登録なし'),
            ]);
          });

          test('[Edge] T-WDV-W5C-04: AUMID の不一致があっても実行権限欄は unclear とし、exitCode は 2 とする', () {
            final report = _checkUnregisteredWithoutPermission();

            expect(valuesOf(report, 'permission'), [
              (W5FieldStatus.unclear, null, null),
            ]);
            expect(report.exitCode, 2);
          });
        });
      });

      group('Given: 3 欄すべてが指定なし', () {
        group('When: w5Check を呼ぶ', () {
          test('[Edge] T-WDV-W5C-05: 3 欄すべてを unclear とし、exitCode は 2 とする', () {
            final report = checkRecord(
              aumid: null,
              recorded: null,
              installMethod: null,
            );

            expect(statusesOf(report), [
              ('aumid', W5FieldStatus.unclear),
              ('permission', W5FieldStatus.unclear),
              ('install-method', W5FieldStatus.unclear),
            ]);
            expect(report.exitCode, 2);
          });

          test('[Edge] T-WDV-W5C-06: 登録も権限も照合しない', () {
            final env = MockNotificationEnvironment.ok();
            final probe = RecordingPermissionProbe('user');

            checkRecord(
              aumid: null,
              recorded: null,
              installMethod: null,
              env: env,
              probe: probe,
            );

            expect(env.isRegisteredCalls, isEmpty);
            expect(probe.calls, 0);
          });
        });
      });

      group('Given: 整合チェックは読み取り専用', () {
        group('When: w5Check を呼ぶ', () {
          test('[Edge] T-WDV-W5C-07: 記録した AUMID で登録を 1 回だけ照合する', () {
            final env = MockNotificationEnvironment.ok();

            checkRecord(env: env);

            expect(env.isRegisteredCalls, ['com.kallr.app']);
          });

          test('[Edge] T-WDV-W5C-08: register も unregister も呼ばない', () {
            final env = MockNotificationEnvironment.ok();

            checkRecord(env: env);

            expect(env.registerCalls, isEmpty);
            expect(env.unregisterCalls, isEmpty);
          });
        });
      });

      group('Given: AUMID の登録の照合がレジストリの失敗になる', () {
        group('When: w5Check を呼ぶ', () {
          test('[Error] T-WDV-W5C-09: RegistryException をそのまま送出する', () {
            final env = _ThrowingNotificationEnvironment(accessDeniedError);

            expect(
              () => checkRecord(env: env),
              throwsA(same(accessDeniedError)),
            );
          });
        });
      });

      group('Given: 実行権限の観測が失敗する', () {
        group('When: w5Check を呼ぶ', () {
          test('[Error] T-WDV-W5C-10: 権限の観測の RegistryException をそのまま送出する', () {
            expect(
              () => checkRecord(
                probe: const _ThrowingPermissionProbe(accessDeniedError),
              ),
              throwsA(same(accessDeniedError)),
            );
          });
        });
      });
    });
  });
}
