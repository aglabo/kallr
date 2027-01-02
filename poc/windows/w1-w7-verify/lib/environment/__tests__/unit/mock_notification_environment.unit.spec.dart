// src: lib/environment/__tests__/unit/mock_notification_environment.unit.spec.dart
// @(#) : unit tests for MockNotificationEnvironment
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import '../mock_notification_environment.dart';

// helpers
import 'package:w1_w7_verify/environment/default_notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';

import '../fakes.dart';

// internal helpers

// # types

/// One state of the Mock, the Availability it reports, and the registry entries
/// and setting that put a [DefaultNotificationEnvironment] in the same state.
typedef _State = ({
  String branch,
  String name,
  MockNotificationEnvironment Function() mock,
  bool registered,
  bool displayNameSet,
  NotificationSetting? setting,
  bool ok,
  String? reason,
  Map<String, String?> entries,
  NotificationSetting osSetting,
});

// # constants

/// Registry entries of a registration with a DisplayName.
const _named = {'com.kallr.app': 'Kallr'};

/// Every state the Mock offers.
const List<_State> _states = [
  (
    branch: '01',
    name: 'OK',
    mock: MockNotificationEnvironment.ok,
    registered: true,
    displayNameSet: true,
    setting: NotificationSetting.enabled,
    ok: true,
    reason: null,
    entries: _named,
    osSetting: NotificationSetting.enabled,
  ),
  (
    branch: '02',
    name: '未登録',
    mock: MockNotificationEnvironment.unregistered,
    registered: false,
    displayNameSet: false,
    setting: null,
    ok: false,
    reason: '未登録',
    entries: {},
    osSetting: NotificationSetting.enabled,
  ),
  (
    branch: '03',
    name: 'DisplayName 空',
    mock: MockNotificationEnvironment.displayNameEmpty,
    registered: true,
    displayNameSet: false,
    setting: null,
    ok: false,
    reason: 'DisplayName が空',
    entries: {'com.kallr.app': ''},
    osSetting: NotificationSetting.enabled,
  ),
  (
    branch: '04',
    name: 'disabledForApplication',
    mock: MockNotificationEnvironment.disabledForApplication,
    registered: true,
    displayNameSet: true,
    setting: NotificationSetting.disabledForApplication,
    ok: false,
    reason: 'disabledForApplication',
    entries: _named,
    osSetting: NotificationSetting.disabledForApplication,
  ),
  (
    branch: '05',
    name: 'disabledForUser',
    mock: MockNotificationEnvironment.disabledForUser,
    registered: true,
    displayNameSet: true,
    setting: NotificationSetting.disabledForUser,
    ok: false,
    reason: 'disabledForUser',
    entries: _named,
    osSetting: NotificationSetting.disabledForUser,
  ),
  (
    branch: '06',
    name: 'disabledByGroupPolicy',
    mock: MockNotificationEnvironment.disabledByGroupPolicy,
    registered: true,
    displayNameSet: true,
    setting: NotificationSetting.disabledByGroupPolicy,
    ok: false,
    reason: 'disabledByGroupPolicy',
    entries: _named,
    osSetting: NotificationSetting.disabledByGroupPolicy,
  ),
  (
    branch: '07',
    name: 'disabledByManifest',
    mock: MockNotificationEnvironment.disabledByManifest,
    registered: true,
    displayNameSet: true,
    setting: NotificationSetting.disabledByManifest,
    ok: false,
    reason: 'disabledByManifest',
    entries: _named,
    osSetting: NotificationSetting.disabledByManifest,
  ),
];

/// Operations of the Mock, each with the calls it must record.
const _operations = [
  ('01', 'register', _callRegister, ['register com.kallr.app Kallr']),
  ('02', 'unregister', _callUnregister, ['unregister com.kallr.app']),
  ('03', 'isRegistered', _callIsRegistered, ['isRegistered com.kallr.app']),
  ('04', 'check', _callCheck, ['check com.kallr.app']),
];

// # functions

/// Calls `register` on [env].
void _callRegister(NotificationEnvironment env) =>
    env.register('com.kallr.app', 'Kallr');

/// Calls `unregister` on [env].
void _callUnregister(NotificationEnvironment env) =>
    env.unregister('com.kallr.app');

/// Calls `isRegistered` on [env].
void _callIsRegistered(NotificationEnvironment env) =>
    env.isRegistered('com.kallr.app');

/// Calls `check` on [env].
void _callCheck(NotificationEnvironment env) => env.check('com.kallr.app');

/// Every call [env] recorded, labelled by operation.
List<String> _recordedCalls(MockNotificationEnvironment env) => [
  for (final call in env.registerCalls)
    'register ${call.aumid} ${call.displayName}',
  for (final aumid in env.unregisterCalls) 'unregister $aumid',
  for (final aumid in env.isRegisteredCalls) 'isRegistered $aumid',
  for (final aumid in env.checkCalls) 'check $aumid',
];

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
  group('MockNotificationEnvironment', () {
    /// Answers from a fixed Availability and records every call.
    group('T-WDV-MNE: MockNotificationEnvironment', () {
      group('Given: 各状態の Mock', () {
        group('When: check を呼ぶ', () {
          for (final state in _states) {
            test('[Normal] T-WDV-MNE-01-${state.branch}: ${state.name} は'
                'その状態の Availability を返す', () {
              final result = state.mock().check('com.kallr.app');

              expect(_fieldsOf(result), (
                state.registered,
                state.displayNameSet,
                state.setting,
                state.ok,
                state.reason,
              ));
            });
          }
        });

        group('When: isRegistered を呼ぶ', () {
          for (final state in _states) {
            test('[Normal] T-WDV-MNE-02-${state.branch}: ${state.name} は'
                ' ${state.registered} を返す', () {
              expect(
                state.mock().isRegistered('com.kallr.app'),
                state.registered,
              );
            });
          }
        });
      });

      group('Given: 同じ状態の DefaultNotificationEnvironment', () {
        group('When: check を呼ぶ', () {
          for (final state in _states) {
            test('[Normal] T-WDV-MNE-03-${state.branch}: ${state.name} の Mock と'
                '同じ Availability を返す', () {
              final actual = DefaultNotificationEnvironment(
                FakeAumidRegistry(state.entries),
                FakeNotificationSettingSource(state.osSetting),
              );

              expect(
                _fieldsOf(state.mock().check('com.kallr.app')),
                _fieldsOf(actual.check('com.kallr.app')),
              );
            });
          }
        });
      });

      group('Given: Mock と、呼ばれると失敗する Fake AumidRegistry / NotificationSettingSource', () {
        late FailingAumidRegistry registry;
        late FailingNotificationSettingSource settings;
        late MockNotificationEnvironment env;

        setUp(() {
          registry = FailingAumidRegistry();
          settings = FailingNotificationSettingSource();
          env = MockNotificationEnvironment(
            const Availability.ok(),
            registry: registry,
            settings: settings,
          );
        });

        group('When: 各操作を呼ぶ', () {
          for (final (branch, operation, call, recorded) in _operations) {
            test('[Normal] T-WDV-MNE-04-$branch: $operation は呼び出しを記録するだけで、'
                'レジストリと OS を呼ばない', () {
              call(env);

              expect(_recordedCalls(env), recorded);
              expect(registry.calls, 0);
              expect(settings.calls, 0);
            });
          }
        });

        group('When: 同じ操作を繰り返し呼ぶ', () {
          test('[Edge] T-WDV-MNE-05: 引数を呼んだ順に記録する', () {
            env
              ..register('app.b', 'B')
              ..register('app.a', 'A')
              ..unregister('app.b')
              ..unregister('app.a')
              ..isRegistered('app.b')
              ..isRegistered('app.a')
              ..check('app.b')
              ..check('app.a');

            expect(env.registerCalls, [
              (aumid: 'app.b', displayName: 'B'),
              (aumid: 'app.a', displayName: 'A'),
            ]);
            expect(env.unregisterCalls, ['app.b', 'app.a']);
            expect(env.isRegisteredCalls, ['app.b', 'app.a']);
            expect(env.checkCalls, ['app.b', 'app.a']);
          });
        });
      });

      group('Given: 状態「未登録」の Mock', () {
        group('When: register の後に isRegistered を呼ぶ', () {
          test('[Edge] T-WDV-MNE-06: 状態は変わらず false を返す', () {
            final env = MockNotificationEnvironment.unregistered()
              ..register('com.kallr.app', 'Kallr');

            expect(env.isRegistered('com.kallr.app'), isFalse);
          });
        });
      });
    });
  });
}
