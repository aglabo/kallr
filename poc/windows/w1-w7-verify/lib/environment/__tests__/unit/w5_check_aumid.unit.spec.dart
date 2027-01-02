// src: lib/environment/__tests__/unit/w5_check_aumid.unit.spec.dart
// @(#) : unit tests for the AUMID field of w5Check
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
import '../matchers.dart';
import '../mock_notification_environment.dart';
import '../w5_check_helpers.dart';

// internal helpers

// # constants

/// AUMIDs with surrounding whitespace, each with its branch ID and label; all
/// normalize to `com.kallr.app`.
const _paddedAumids = [
  ('01', '半角空白', ' com.kallr.app '),
  ('02', '全角空白とタブと改行', '\u3000com.kallr.app\t\n'),
];

/// Mock states in which the AUMID is registered but cannot notify.
const _registeredStates = [
  ('01', 'DisplayName 空', MockNotificationEnvironment.displayNameEmpty),
  (
    '02',
    'disabledForApplication',
    MockNotificationEnvironment.disabledForApplication,
  ),
  ('03', 'disabledForUser', MockNotificationEnvironment.disabledForUser),
  (
    '04',
    'disabledByGroupPolicy',
    MockNotificationEnvironment.disabledByGroupPolicy,
  ),
  ('05', 'disabledByManifest', MockNotificationEnvironment.disabledByManifest),
];

/// Recorded AUMIDs with a disallowed character, each with its branch ID and
/// label.
const _disallowedAumids = [
  ('01', 'ASCII 以外の文字', 'かるる.通知'),
  ('02', '内側の空白', 'com.kallr app'),
  ('03', 'バックスラッシュ', r'com.kallr\app'),
  ('04', 'そのほかの ASCII 記号', 'com.kallr.app!'),
  ('05', '記載なし に近い値 (内側に空白)', '記載 なし'),
  ('06', '記載なし に近い値 (表記違い)', '記載無し'),
];

void main() {
  /// w5Check compares the recorded W5 fields with the observed state.
  group('w5Check', () {
    /// Looks the recorded AUMID up in the registrations.
    group('T-WDV-W5A: w5Check の AUMID 欄', () {
      group('Given: 記録した AUMID が登録されている', () {
        group('When: w5Check を呼ぶ', () {
          test(
            '[Normal] T-WDV-W5A-01: match とし、記録値を持ち observed は null とする',
            () {
              final report = checkRecord();

              expect(valuesOf(report, 'aumid'), [
                (W5FieldStatus.match, 'com.kallr.app', null),
              ]);
            },
          );

          for (final (branch, state, create) in _registeredStates) {
            test('[Edge] T-WDV-W5A-02-$branch: $state の登録でも match とし、'
                '通知の可否は調べない', () {
              final env = create();

              final report = checkRecord(env: env);

              expect(valuesOf(report, 'aumid'), [
                (W5FieldStatus.match, 'com.kallr.app', null),
              ]);
              expect(env.checkCalls, isEmpty);
            });
          }
        });
      });

      group('Given: 記録した AUMID が HKCU に登録されていない', () {
        group('When: w5Check を呼ぶ', () {
          test('[Error] T-WDV-W5A-03: mismatch とし、記録値と観測値「登録なし」を報告する', () {
            final report = checkRecord(
              env: MockNotificationEnvironment.unregistered(),
            );

            expect(valuesOf(report, 'aumid'), [
              (W5FieldStatus.mismatch, 'com.kallr.app', '登録なし'),
            ]);
          });

          test('[Error] T-WDV-W5A-04: AUMID の不一致があれば exitCode は 2 とする', () {
            final report = checkRecord(
              env: MockNotificationEnvironment.unregistered(),
            );

            expect(report.exitCode, 2);
          });

          test(
            '[Error] T-WDV-W5A-05: 実行権限欄は match、インストール方式欄は notChecked のままとする',
            () {
              final report = checkRecord(
                env: MockNotificationEnvironment.unregistered(),
              );

              expect(statusesOf(report), [
                ('aumid', W5FieldStatus.mismatch),
                ('permission', W5FieldStatus.match),
                ('install-method', W5FieldStatus.notChecked),
              ]);
            },
          );
        });
      });

      group('Given: 記録した AUMID の前後に空白がある', () {
        group('When: w5Check を呼ぶ', () {
          for (final (branch, label, aumid) in _paddedAumids) {
            test('[Edge] T-WDV-W5A-06-$branch: $labelを削除した com.kallr.app で照合し、'
                'match の記録値も削除後の値とする', () {
              final env = MockNotificationEnvironment.ok();

              final report = checkRecord(aumid: aumid, env: env);

              expect(env.isRegisteredCalls, ['com.kallr.app']);
              expect(valuesOf(report, 'aumid'), [
                (W5FieldStatus.match, 'com.kallr.app', null),
              ]);
            });
          }

          test(
            '[Error] T-WDV-W5A-07: 未登録なら削除後の aumid で照合し、mismatch の記録値も削除後の値とする',
            () {
              final env = MockNotificationEnvironment.unregistered();

              final report = checkRecord(aumid: ' com.kallr.app ', env: env);

              expect(env.isRegisteredCalls, ['com.kallr.app']);
              expect(valuesOf(report, 'aumid'), [
                (W5FieldStatus.mismatch, 'com.kallr.app', '登録なし'),
              ]);
            },
          );
        });
      });

      group('Given: 記録した AUMID に使えない文字がある', () {
        group('When: 実際の環境で w5Check を呼ぶ', () {
          group('Then: [T-09-17] - registry に触れずに拒否する', () {
            for (final (branch, label, aumid) in _disallowedAumids) {
              test('[Error] T-WDV-W5A-08-$branch: $label "$aumid" を'
                  'UsageException で拒否する', () {
                expectUntouched(
                  (env) => checkRecord(aumid: aumid, env: env),
                  throwsDisallowedAumid(aumid),
                );
              });
            }
          });
        });
      });
    });
  });
}
