// src: lib/environment/__tests__/unit/notification_setting_value.unit.spec.dart
// @(#) : unit tests for notificationSettingFromValue
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_setting_value.dart';
import 'package:w1_w7_verify/errors.dart';

// internal helpers

// # constants

/// Values the OS defines, with the setting each converts to.
const _defined = [
  ('01', 0, NotificationSetting.enabled),
  ('02', 1, NotificationSetting.disabledForApplication),
  ('03', 2, NotificationSetting.disabledForUser),
  ('04', 3, NotificationSetting.disabledByGroupPolicy),
  ('05', 4, NotificationSetting.disabledByManifest),
];

/// Values the OS does not define (branch, category, label, value).
const _unknown = [
  ('01', '[Error]', '未知の', 99),
  ('02', '[Error]', '範囲のすぐ上の', 5),
  ('03', '[Error]', '範囲のすぐ下の', -1),
];

// # functions

/// Matches a thrown [RegistryException] for the unknown setting [value]: no
/// Win32 code, and a message naming the value.
Matcher _throwsUnknownSetting(int value) => throwsA(
  isA<RegistryException>()
      .having((e) => e.win32Code, 'win32Code', isNull)
      .having(
        (e) => e.message,
        'message',
        'unknown notification setting: $value',
      ),
);

void main() {
  // OS の通知設定の数値を NotificationSetting に変換する関数。
  group('notificationSettingFromValue', () {
    // 定義済みの値 (0〜4) の変換と、それ以外の値の拒否を検証する。
    group('T-WDV-NSV: notificationSettingFromValue', () {
      group('Given: OS が定める数値', () {
        group('When: notificationSettingFromValue を呼ぶ', () {
          for (final (branch, value, setting) in _defined) {
            test(
              '[Normal] T-WDV-NSV-01-$branch: 値 $value は ${setting.name} になる',
              () {
                expect(notificationSettingFromValue(value), setting);
              },
            );
          }
        });
      });

      group('Given: OS が定めない数値', () {
        group('When: notificationSettingFromValue を呼ぶ', () {
          for (final (branch, category, label, value) in _unknown) {
            test('$category T-WDV-NSV-02-$branch: $label値 $value は'
                ' win32Code が null の RegistryException とする', () {
              expect(
                () => notificationSettingFromValue(value),
                _throwsUnknownSetting(value),
              );
            });
          }
        });
      });
    });
  });
}
