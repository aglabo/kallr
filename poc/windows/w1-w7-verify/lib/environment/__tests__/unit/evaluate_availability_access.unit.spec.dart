// src: lib/environment/__tests__/unit/evaluate_availability_access.unit.spec.dart
// @(#) : unit tests for the input check and lower-layer access of
//        evaluateAvailability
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
import '../matchers.dart';

// internal helpers

// # constants

/// AUMID `com.kallr.app` with surrounding spaces.
const _paddedAumid = ' com.kallr.app ';

/// AUMIDs that are empty once normalized.
const _emptyAumids = [
  ('01', '空文字', ''),
  ('02', '空白だけ', '   '),
  ('03', '全角空白だけ', '\u3000'),
];

/// AUMIDs with a disallowed character.
const _disallowedAumids = [
  ('01', '非 ASCII', 'かるる.通知'),
  ('02', '内側に空白がある', 'com.kallr app'),
  ('03', 'バックスラッシュがある', r'com.kallr\app'),
];

/// Registration states for which the setting must not be read.
const _unreadSettingStates = <(String, String, Map<String, String?>)>[
  ('01', '未登録', {}),
  ('02', 'DisplayName が null', {'com.kallr.app': null}),
  ('03', 'DisplayName が空文字', {'com.kallr.app': ''}),
  ('04', 'DisplayName が空白だけ', {'com.kallr.app': '   '}),
];

/// States of the registration and setting that a check must leave unchanged.
const _readOnlyStates =
    <(String, String, Map<String, String?>, NotificationSetting)>[
      ('01', '通知できる', {'com.kallr.app': 'Kallr'}, NotificationSetting.enabled),
      ('02', '未登録', {}, NotificationSetting.enabled),
      (
        '03',
        'DisplayName が空',
        {'com.kallr.app': ''},
        NotificationSetting.enabled,
      ),
      (
        '04',
        '通知が無効',
        {'com.kallr.app': 'Kallr'},
        NotificationSetting.disabledForUser,
      ),
    ];

// # functions

/// Registry holding `com.kallr.app` with a DisplayName.
FakeAumidRegistry _registered() =>
    FakeAumidRegistry({'com.kallr.app': 'Kallr'});

/// Asserts that [aumid] is rejected with [matcher] without any read of the
/// registry or the notification setting.
void _expectRejectedUnread(String aumid, Matcher matcher) {
  final registry = FailingAumidRegistry();
  final settings = FailingNotificationSettingSource();

  expect(() => evaluateAvailability(aumid, registry, settings), matcher);
  expect(registry.calls, 0);
  expect(settings.calls, 0);
}

void main() {
  group('evaluateAvailability', () {
    /// Input check, normalization, side effects and failure propagation.
    group('T-WDV-AVI: evaluateAvailability の入力と下層アクセス', () {
      group('Given: 正規化すると空になる AUMID', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, label, aumid) in _emptyAumids) {
            test('[Error] T-WDV-AVI-01-$branch: $labelの AUMID は'
                ' registry と設定を読まずに拒否する', () {
              _expectRejectedUnread(aumid, throwsEmptyAumid);
            });
          }
        });
      });

      group('Given: AUMID に使えない文字がある', () {
        group('When: evaluateAvailability を呼ぶ', () {
          group('Then: [T-08-16] - registry と設定を読まずに拒否する', () {
            for (final (branch, label, aumid) in _disallowedAumids) {
              test(
                '[Error] T-WDV-AVI-02-$branch: $label AUMID "$aumid" を拒否する',
                () {
                  _expectRejectedUnread(aumid, throwsDisallowedAumid(aumid));
                },
              );
            }
          });
        });
      });

      group('Given: com.kallr.app が登録済みで渡す AUMID の前後に空白がある', () {
        group('When: evaluateAvailability を呼ぶ', () {
          const settings = FakeNotificationSettingSource(
            NotificationSetting.enabled,
          );

          test('[Normal] T-WDV-AVI-03: 前後の空白を削除した AUMID で登録を調べる', () {
            final registry = _registered();

            final result = evaluateAvailability(
              _paddedAumid,
              registry,
              settings,
            );

            expect(registry.existsArgs, ['com.kallr.app']);
            expect(result.registered, isTrue);
          });

          test('[Normal] T-WDV-AVI-04: 前後の空白を削除した AUMID で DisplayName を読む', () {
            final registry = _registered();

            evaluateAvailability(_paddedAumid, registry, settings);

            expect(registry.readDisplayNameArgs, ['com.kallr.app']);
          });

          test('[Normal] T-WDV-AVI-05: 前後の空白を削除した AUMID で通知設定を読む', () {
            final recording = RecordingNotificationSettingSource(
              NotificationSetting.enabled,
            );

            evaluateAvailability(_paddedAumid, _registered(), recording);

            expect(recording.readArgs, ['com.kallr.app']);
          });

          test('[Edge] T-WDV-AVI-06: 前後の全角空白も削除して ok=true を返す', () {
            final registry = _registered();

            final result = evaluateAvailability(
              '\u3000com.kallr.app\u3000',
              registry,
              settings,
            );

            expect(registry.existsArgs, ['com.kallr.app']);
            expect(result.ok, isTrue);
          });
        });
      });

      group('Given: 未登録、または DisplayName が空の登録', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, state, entries) in _unreadSettingStates) {
            test('[Error] T-WDV-AVI-07-$branch: $stateなら通知設定を一度も読まない', () {
              final settings = FailingNotificationSettingSource();

              evaluateAvailability(
                'com.kallr.app',
                FakeAumidRegistry(entries),
                settings,
              );

              expect(settings.calls, 0);
            });
          }

          test('[Edge] T-WDV-AVI-08: 未登録の AUMID では DisplayName を一度も読まない', () {
            final registry = FakeAumidRegistry();

            evaluateAvailability(
              'com.kallr.app',
              registry,
              const FakeNotificationSettingSource(NotificationSetting.enabled),
            );

            expect(registry.readDisplayNameArgs, isEmpty);
          });
        });
      });

      group('Given: 確認の対象になる各状態', () {
        group('When: evaluateAvailability を呼ぶ', () {
          for (final (branch, state, entries, setting) in _readOnlyStates) {
            test('[Edge] T-WDV-AVI-09-$branch: $stateの確認ではレジストリへの'
                '書き込みも削除もしない', () {
              final registry = FakeAumidRegistry(entries);

              evaluateAvailability(
                'com.kallr.app',
                registry,
                FakeNotificationSettingSource(setting),
              );

              expect(registry.writeArgs, isEmpty);
              expect(registry.deleteArgs, isEmpty);
            });
          }
        });
      });

      group('Given: レジストリまたは OS の読み取りが失敗する', () {
        group('When: evaluateAvailability を呼ぶ', () {
          test('[Error] T-WDV-AVI-10: exists の失敗は Win32 コードを保って再スローする', () {
            expect(
              () => evaluateAvailability(
                'com.kallr.app',
                _registered()..existsError = accessDeniedError,
                const FakeNotificationSettingSource(
                  NotificationSetting.enabled,
                ),
              ),
              throwsA(same(accessDeniedError)),
            );
          });

          test('[Error] T-WDV-AVI-11: DisplayName の読み取り失敗は再スローする', () {
            expect(
              () => evaluateAvailability(
                'com.kallr.app',
                _registered()..readDisplayNameError = accessDeniedError,
                const FakeNotificationSettingSource(
                  NotificationSetting.enabled,
                ),
              ),
              throwsA(same(accessDeniedError)),
            );
          });

          test('[Error] T-WDV-AVI-12: 通知設定の読み取り失敗は再スローする', () {
            expect(
              () => evaluateAvailability(
                'com.kallr.app',
                _registered(),
                const ThrowingNotificationSettingSource(accessDeniedError),
              ),
              throwsA(same(accessDeniedError)),
            );
          });
        });
      });

      group('Given: 登録の直後で通知設定が enabled', () {
        group('When: evaluateAvailability を 1 回呼ぶ', () {
          test(
            '[Edge] T-WDV-AVI-13: 表示の遅延は観測せず、通知設定を 1 回だけ読んで ok=true を返す',
            () {
              final settings = RecordingNotificationSettingSource(
                NotificationSetting.enabled,
              );

              final result = evaluateAvailability(
                'com.kallr.app',
                _registered(),
                settings,
              );

              expect(result.ok, isTrue);
              expect(settings.readArgs, ['com.kallr.app']);
            },
          );
        });
      });
    });
  });
}
