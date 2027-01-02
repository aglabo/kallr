// src: lib/environment/__tests__/unit/default_notification_environment.unit.spec.dart
// @(#) : unit tests for DefaultNotificationEnvironment
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/default_notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';

// helpers
import '../fakes.dart';
import '../matchers.dart';

// internal helpers

// # constants

/// DisplayName of the seeded registration; passed to `register` in the cases
/// that do not check the written value.
const _displayName = '名前';

/// DisplayName differing from the seeded one; used to check the written value.
const _newDisplayName = '新しい名前';

/// The four operations, each passing an AUMID to the environment.
const _register = ('register', _callRegister);
const _unregister = ('unregister', _callUnregister);
const _isRegistered = ('isRegistered', _callIsRegistered);
const _check = ('check', _callCheck);

/// Blank AUMIDs for each operation (branch, task, operation, AUMID).
const _blankRows = [
  ('01', '[T-13-06] ', _register, ''),
  ('02', '[T-13-05] ', _register, '   '),
  ('03', '', _unregister, ''),
  ('04', '[T-13-07] ', _unregister, '   '),
  ('05', '', _isRegistered, ''),
  ('06', '[T-13-08] ', _isRegistered, '   '),
  ('07', '', _check, ''),
  ('08', '[T-13-09] ', _check, '   '),
];

/// AUMIDs with a disallowed character for each operation (branch, task,
/// operation, AUMID, AUMID after trimming).
const _disallowedRows = [
  ('01', '[T-13-14] ', _register, ' app x ', 'app x'),
  ('02', '[T-13-11] ', _register, 'app.あ', 'app.あ'),
  ('03', '[T-13-11] ', _register, r'app\x', r'app\x'),
  ('04', '[T-13-14] ', _unregister, ' app x ', 'app x'),
  ('05', '[T-13-12] ', _unregister, 'app.あ', 'app.あ'),
  ('06', '[T-13-12] ', _unregister, r'app\x', r'app\x'),
  ('07', '[T-13-14] ', _isRegistered, ' app x ', 'app x'),
  ('08', '[T-13-13] ', _isRegistered, 'app.あ', 'app.あ'),
  ('09', '[T-13-13] ', _isRegistered, r'app\x', r'app\x'),
  ('10', '', _check, ' app x ', 'app x'),
  ('11', '', _check, 'app.あ', 'app.あ'),
  ('12', '', _check, r'app\x', r'app\x'),
];

/// DisplayNames that count as empty (branch, task, label, value).
const _blankDisplayNames = [
  ('01', '[T-23-01] ', '空文字', ''),
  ('02', '[T-22-01] ', '半角空白', ' '),
  ('03', '', '全角空白', '\u3000'),
  ('04', '', 'タブ', '\t'),
];

// # functions

/// Calls `register` with [aumid].
void _callRegister(DefaultNotificationEnvironment env, String aumid) =>
    env.register(aumid, _displayName);

/// Calls `unregister` with [aumid].
void _callUnregister(DefaultNotificationEnvironment env, String aumid) =>
    env.unregister(aumid);

/// Calls `isRegistered` with [aumid].
void _callIsRegistered(DefaultNotificationEnvironment env, String aumid) =>
    env.isRegistered(aumid);

/// Calls `check` with [aumid].
void _callCheck(DefaultNotificationEnvironment env, String aumid) =>
    env.check(aumid);

/// Asserts that [call] satisfies [matcher] without any registry or setting
/// access.
///
/// The environment is built over a registry holding [registered], so that
/// [call] would succeed if the AUMID were not checked.
void _expectRejectedUntouched(
  String registered,
  void Function(DefaultNotificationEnvironment environment) call,
  Matcher matcher,
) {
  final registry = FakeAumidRegistry({registered: _displayName});
  final settings = RecordingNotificationSettingSource(
    NotificationSetting.enabled,
  );
  final environment = DefaultNotificationEnvironment(registry, settings);

  expect(() => call(environment), matcher);

  expect(registry.existsArgs, isEmpty);
  expect(registry.readDisplayNameArgs, isEmpty);
  expect(registry.writeArgs, isEmpty);
  expect(registry.deleteArgs, isEmpty);
  expect(settings.readArgs, isEmpty);
}

/// Matches a thrown [NotFoundException] for the unregistered AUMID [id].
Matcher _throwsNotRegistered(String id) => throwsA(
  isA<NotFoundException>().having(
    (e) => e.message,
    'message',
    'AUMID is not registered: $id',
  ),
);

void main() {
  group('DefaultNotificationEnvironment', () {
    /// Normalizes and checks the AUMID before reaching the lower layer.
    group('T-WDV-NEV: DefaultNotificationEnvironment', () {
      late FakeAumidRegistry registry;
      late RecordingNotificationSettingSource settings;
      late DefaultNotificationEnvironment environment;

      setUp(() {
        registry = FakeAumidRegistry({'app.x': _displayName});
        settings = RecordingNotificationSettingSource(
          NotificationSetting.enabled,
        );
        environment = DefaultNotificationEnvironment(registry, settings);
      });

      group('Given: aumid の前後に空白がある', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-13-01] - 削除後の aumid で書き込む', () {
            test('[Normal] T-WDV-NEV-01: 前後の空白を削除した aumid で書き込む', () {
              environment.register(' app.x ', _newDisplayName);

              expect(registry.writeArgs, ['app.x']);
              expect(registry.readDisplayName('app.x'), _newDisplayName);
            });
          });
        });

        group('When: unregister を呼ぶ', () {
          group('Then: [T-13-02] - 削除後の aumid で削除する', () {
            test('[Normal] T-WDV-NEV-02: 前後の空白を削除した aumid で削除する', () {
              environment.unregister(' app.x ');

              expect(registry.deleteArgs, ['app.x']);
              expect(registry.exists('app.x'), isFalse);
            });
          });
        });

        group('When: isRegistered を呼ぶ', () {
          group('Then: [T-13-03] - 削除後の aumid で調べて真を返す', () {
            test('[Normal] T-WDV-NEV-03: 前後の空白を削除した aumid で調べて真を返す', () {
              final result = environment.isRegistered(' app.x ');

              expect(registry.existsArgs, ['app.x']);
              expect(result, isTrue);
            });
          });
        });

        group('When: check を呼ぶ', () {
          group('Then: [T-13-04] - 削除後の aumid で確認する', () {
            test('[Normal] T-WDV-NEV-04: 前後の空白を削除した aumid で確認する', () {
              final result = environment.check(' app.x ');

              expect(registry.existsArgs, ['app.x']);
              expect(result.ok, isTrue);
            });
          });
        });
      });

      group('Given: aumid が空文字または空白だけ', () {
        group('When: 各操作を呼ぶ', () {
          for (final (branch, task, (operation, call), aumid) in _blankRows) {
            test('[Error] T-WDV-NEV-05-$branch: $task$operation("$aumid") は'
                ' UsageException を投げ下層を呼ばない', () {
              _expectRejectedUntouched(
                'app.x',
                (env) => call(env, aumid),
                throwsEmptyAumid,
              );
            });
          }
        });
      });

      group('Given: aumid に使えない文字がある', () {
        group('When: 各操作を呼ぶ', () {
          for (final (branch, task, (operation, call), aumid, id)
              in _disallowedRows) {
            test('[Error] T-WDV-NEV-06-$branch: $task$operation("$aumid") は'
                '拒否して下層に触れない', () {
              _expectRejectedUntouched(
                id,
                (env) => call(env, aumid),
                throwsDisallowedAumid(id),
              );
            });
          }
        });
      });

      group('Given: displayName が空とみなされる値', () {
        group('When: register を呼ぶ', () {
          for (final (branch, task, label, displayName) in _blankDisplayNames) {
            test('[Error] T-WDV-NEV-07-$branch: $task$labelの displayName は'
                ' UsageException を投げ書き込まない', () {
              expect(
                () => environment.register('app.x', displayName),
                throwsUsage('DisplayName must not be empty'),
              );

              expect(registry.writeArgs, isEmpty);
            });
          }
        });
      });

      group('Given: aumid が登録されている', () {
        group('When: 別の displayName で register を呼ぶ', () {
          group('Then: [T-23-01] - DisplayName を上書きする', () {
            test('[Normal] T-WDV-NEV-08: DisplayName を新しい値に上書きする', () {
              environment.register('app.x', _newDisplayName);

              expect(registry.readDisplayName('app.x'), _newDisplayName);
            });
          });
        });

        group('When: unregister の後にもう一度呼ぶ', () {
          test('[Edge] T-WDV-NEV-09: isRegistered は偽になり、2 回目は NotFoundException を投げる', () {
            environment.unregister('app.x');

            expect(environment.isRegistered('app.x'), isFalse);
            expect(
              () => environment.unregister('app.x'),
              _throwsNotRegistered('app.x'),
            );
          });
        });
      });

      group('Given: DisplayName が空の登録がある', () {
        group('When: isRegistered を呼ぶ', () {
          test('[Edge] T-WDV-NEV-10: 真を返す', () {
            registry.write('app.empty', '');

            expect(environment.isRegistered('app.empty'), isTrue);
          });
        });
      });

      group('Given: aumid が登録されていない', () {
        group('When: isRegistered を呼ぶ', () {
          test('[Normal] T-WDV-NEV-11: 偽を返す', () {
            expect(environment.isRegistered('app.none'), isFalse);
          });
        });

        group('When: unregister を呼ぶ', () {
          group('Then: [T-22-01] - NotFoundException を投げる', () {
            test('[Error] T-WDV-NEV-12: NotFoundException を投げる', () {
              expect(
                () => environment.unregister('app.none'),
                _throwsNotRegistered('app.none'),
              );
            });

            test('[Error] T-WDV-NEV-13: メッセージには前後の空白を削除した aumid を含める', () {
              expect(
                () => environment.unregister(' app.none '),
                _throwsNotRegistered('app.none'),
              );
            });
          });
        });
      });

      group('Given: registry の操作が失敗する', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-23-01] - RegistryException を伝播する', () {
            test('[Error] T-WDV-NEV-14: write の win32Code を保った RegistryException を投げる', () {
              registry.writeError = accessDeniedError;

              expect(
                () => environment.register('app.x', _displayName),
                throwsA(same(accessDeniedError)),
              );
            });
          });
        });

        group('When: isRegistered を呼ぶ', () {
          test('[Error] T-WDV-NEV-15: exists の RegistryException をそのまま投げる', () {
            registry.existsError = accessDeniedError;

            expect(
              () => environment.isRegistered('app.x'),
              throwsA(same(accessDeniedError)),
            );
          });
        });

        group('When: unregister を呼ぶ', () {
          test(
            '[Error] T-WDV-NEV-16: delete の失敗は NotFoundException にせずそのまま投げる',
            () {
              registry.deleteError = accessDeniedError;

              expect(
                () => environment.unregister('app.x'),
                throwsA(same(accessDeniedError)),
              );
            },
          );
        });
      });

      group('Given: 使える文字だけの aumid と任意の displayName', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-13-15] - displayName を変えずに書き込む', () {
            test('[Edge] T-WDV-NEV-17: 日本語と絵文字の displayName をそのまま書き込む', () {
              const aumid = 'Kallr.PoC_w1-w7';
              const displayName = 'Kallr 通知テスト 🔔';

              environment.register(aumid, displayName);

              expect(registry.writeArgs, [aumid]);
              expect(registry.readDisplayName(aumid), displayName);
            });

            test('[Edge] T-WDV-NEV-18: 前後に空白がある displayName は削除せず書き込む', () {
              environment.register('app.x', ' a ');

              expect(registry.readDisplayName('app.x'), ' a ');
            });
          });
        });
      });
    });
  });
}
