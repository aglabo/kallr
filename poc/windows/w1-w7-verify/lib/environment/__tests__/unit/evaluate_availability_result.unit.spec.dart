// src: lib/environment/__tests__/unit/evaluate_availability_result.unit.spec.dart
// @(#) : unit tests for the result of evaluateAvailability
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/evaluate_availability.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';

// helpers
import '../fakes.dart';

// internal helpers

// # constants

/// Setting values that disable notifications.
const _disabledSettings = [
  ('01', NotificationSetting.disabledForApplication),
  ('02', NotificationSetting.disabledForUser),
  ('03', NotificationSetting.disabledByGroupPolicy),
  ('04', NotificationSetting.disabledByManifest),
];

/// Registered DisplayName values that count as empty (ID branch, label, value).
const _emptyDisplayNames = <(String, String, String?)>[
  ('01', 'null', null),
  ('02', '空文字', ''),
  ('03', '空白だけ', '   '),
  ('04', 'タブと改行だけ', '\t\n'),
  ('05', '全角空白だけ', '\u3000'),
];

/// DisplayName values that must not count as empty.
const _nonEmptyDisplayNames = [
  ('01', '非 ASCII だけ', 'かるる通知'),
  ('02', '1 文字', 'a'),
];

// # functions

/// Evaluates `com.kallr.app` over [registry] with the setting [setting].
Availability _evaluate(
  FakeAumidRegistry registry, [
  NotificationSetting setting = NotificationSetting.enabled,
]) => evaluateAvailability(
  'com.kallr.app',
  registry,
  FakeNotificationSettingSource(setting),
);

/// Registry holding `com.kallr.app` with [displayName].
FakeAumidRegistry _registered([String? displayName = 'Kallr']) =>
    FakeAumidRegistry({'com.kallr.app': displayName});

/// Every field of [result], for comparing the whole result at once.
(bool, bool, NotificationSetting?, bool, String?) _fieldsOf(
  Availability result,
) => (
  result.registered,
  result.displayNameSet,
  result.setting,
  result.ok,
  result.reason,
);

void main() {
  group('evaluateAvailability', () {
    /// The result reported for each state of the registration and the setting.
    group('T-WDV-AVL: evaluateAvailability の結果', () {
      group('Given: AUMID と DisplayName が登録済みで通知設定が enabled', () {
        group('When: evaluateAvailability を呼ぶ', () {
          test('[Normal] T-WDV-AVL-01: 通知できる状態では ok=true の結果を返す', () {
            final result = _evaluate(_registered());

            expect(_fieldsOf(result), (
              true,
              true,
              NotificationSetting.enabled,
              true,
              null,
            ));
          });
        });
      });

      group('Given: AUMID と DisplayName が登録済みで通知設定が無効', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, setting) in _disabledSettings) {
            test('[Normal] T-WDV-AVL-02-$branch: ${setting.name} では'
                ' ok=false で理由を種別名にする', () {
              final result = _evaluate(_registered(), setting);

              expect(_fieldsOf(result), (
                true,
                true,
                setting,
                false,
                setting.name,
              ));
            });
          }
        });
      });

      group('Given: AUMID の登録が無い', () {
        group('When: evaluateAvailability を呼ぶ', () {
          test('[Error] T-WDV-AVL-03: 未登録は例外ではなく通知設定が未評価の結果で返す', () {
            final result = _evaluate(FakeAumidRegistry());

            expect(_fieldsOf(result), (false, false, null, false, '未登録'));
          });
        });
      });

      group('Given: AUMID の登録はあるが DisplayName が空', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, label, displayName) in _emptyDisplayNames) {
            test('[Error] T-WDV-AVL-04-$branch: DisplayName が $label なら'
                '例外ではなく通知設定が未評価の結果で返す', () {
              final result = _evaluate(_registered(displayName));

              expect(_fieldsOf(result), (
                true,
                false,
                null,
                false,
                'DisplayName が空',
              ));
            });
          }
        });
      });

      group('Given: 登録を削除した後も通知設定は enabled のまま', () {
        group('When: evaluateAvailability を呼ぶ', () {
          test(
            '[Edge] T-WDV-AVL-05: 通知設定が enabled でも削除済みの AUMID は未登録の結果で返す',
            () {
              final registry = _registered()..delete('com.kallr.app');

              final result = _evaluate(registry);

              expect(_fieldsOf(result), (false, false, null, false, '未登録'));
            },
          );
        });
      });

      group('Given: 空とみなさない DisplayName の登録があり通知設定が enabled', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, label, displayName) in _nonEmptyDisplayNames) {
            test(
              '[Edge] T-WDV-AVL-06-$branch: $labelの DisplayName "$displayName" は'
              ' ok=true を返す',
              () {
                final result = _evaluate(_registered(displayName));

                expect(result.displayNameSet, isTrue);
                expect(result.ok, isTrue);
              },
            );
          }
        });
      });
    });
  });
}
