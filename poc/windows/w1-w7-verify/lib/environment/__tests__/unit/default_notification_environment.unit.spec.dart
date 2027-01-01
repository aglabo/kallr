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

// internal helpers

/// DisplayName of the seeded registration; passed to `register` in the cases
/// that do not check the written value.
const _displayName = '名前';

/// DisplayName differing from the seeded one; used to check the written value.
const _newDisplayName = '新しい名前';

/// Matches a call rejected as a usage error.
final _throwsUsageException = throwsA(isA<UsageException>());

/// Asserts that [call] is rejected as a usage error without any registry access.
///
/// The environment is built over a registry holding [registered], so that
/// [call] would succeed if the AUMID were not checked.
void _expectRejectedUntouched(
  String registered,
  void Function(DefaultNotificationEnvironment environment) call,
) {
  final registry = FakeAumidRegistry({registered: _displayName});
  final environment = DefaultNotificationEnvironment(
    registry,
    RecordingNotificationSettingSource(NotificationSetting.enabled),
  );

  expect(() => call(environment), _throwsUsageException);

  expect(registry.existsArgs, isEmpty);
  expect(registry.readDisplayNameArgs, isEmpty);
  expect(registry.writeArgs, isEmpty);
  expect(registry.deleteArgs, isEmpty);
}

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

      group('Given: aumid が空白だけ', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-13-05] - UsageException を投げ下層を呼ばない', () {
            test('[Error] T-WDV-NEV-05: UsageException を投げる', () {
              expect(
                () => environment.register('   ', _displayName),
                _throwsUsageException,
              );
            });

            test('[Error] T-WDV-NEV-06: 下層を呼ばない', () {
              expect(
                () => environment.register('   ', _displayName),
                _throwsUsageException,
              );

              expect(registry.writeArgs, isEmpty);
            });
          });
        });

        group('When: unregister を呼ぶ', () {
          group('Then: [T-13-07] - UsageException を投げ下層を呼ばない', () {
            test('[Error] T-WDV-NEV-08: UsageException を投げる', () {
              expect(
                () => environment.unregister('   '),
                _throwsUsageException,
              );
            });

            test('[Error] T-WDV-NEV-09: 下層を呼ばない', () {
              expect(
                () => environment.unregister('   '),
                _throwsUsageException,
              );

              expect(registry.deleteArgs, isEmpty);
            });
          });
        });

        group('When: isRegistered を呼ぶ', () {
          group('Then: [T-13-08] - UsageException を投げ下層を呼ばない', () {
            test(
              '[Error] T-WDV-NEV-10: UsageException を投げ registry.exists を呼ばない',
              () {
                expect(
                  () => environment.isRegistered('   '),
                  _throwsUsageException,
                );
                expect(registry.existsArgs, isEmpty);
              },
            );
          });
        });

        group('When: check を呼ぶ', () {
          group('Then: [T-13-09] - UsageException を投げ下層を呼ばない', () {
            test('[Error] T-WDV-NEV-11: UsageException を投げる', () {
              expect(() => environment.check('   '), _throwsUsageException);
            });

            test('[Error] T-WDV-NEV-12: 下層を呼ばない', () {
              expect(() => environment.check('   '), _throwsUsageException);

              expect(registry.existsArgs, isEmpty);
              expect(registry.readDisplayNameArgs, isEmpty);
              expect(registry.writeArgs, isEmpty);
              expect(registry.deleteArgs, isEmpty);
              expect(settings.readArgs, isEmpty);
            });
          });
        });
      });

      group('Given: aumid が空文字', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-13-06] - UsageException を投げる', () {
            test('[Error] T-WDV-NEV-07: UsageException を投げる', () {
              expect(
                () => environment.register('', _displayName),
                _throwsUsageException,
              );
            });
          });
        });
      });

      group('Given: displayName が空白だけ', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-22-01] - UsageException を投げ書き込まない', () {
            test('[Error] T-WDV-NEV-14: UsageException を投げる', () {
              expect(
                () => environment.register('app.x', ' '),
                _throwsUsageException,
              );
            });

            test('[Error] T-WDV-NEV-15: 書き込まない', () {
              expect(
                () => environment.register('app.x', ' '),
                _throwsUsageException,
              );

              expect(registry.writeArgs, isEmpty);
            });
          });
        });
      });

      group('Given: displayName が空文字', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-23-01] - UsageException を投げ書き込まない', () {
            test('[Edge] T-WDV-NEV-17: UsageException を投げ書き込まない', () {
              expect(
                () => environment.register('app.x', ''),
                _throwsUsageException,
              );

              expect(registry.writeArgs, isEmpty);
            });
          });
        });
      });

      group('Given: aumid が登録されている', () {
        group('When: 別の displayName で register を呼ぶ', () {
          group('Then: [T-23-01] - DisplayName を上書きする', () {
            test('[Normal] T-WDV-NEV-18: DisplayName を新しい値に上書きする', () {
              environment.register('app.x', _newDisplayName);

              expect(registry.readDisplayName('app.x'), _newDisplayName);
            });
          });
        });
      });

      group('Given: registry.write が失敗する', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-23-01] - RegistryException を伝播する', () {
            test(
              '[Error] T-WDV-NEV-19: win32Code を保った RegistryException を投げる',
              () {
                registry.writeError = const RegistryException(
                  'access denied',
                  win32Code: 5,
                );

                expect(
                  () => environment.register('app.x', _displayName),
                  throwsA(
                    isA<RegistryException>().having(
                      (e) => e.win32Code,
                      'win32Code',
                      5,
                    ),
                  ),
                );
              },
            );
          });
        });
      });

      group('Given: aumid が登録されていない', () {
        group('When: unregister を呼ぶ', () {
          group('Then: [T-22-01] - NotFoundException を投げる', () {
            test('[Error] T-WDV-NEV-16: NotFoundException を投げる', () {
              expect(
                () => environment.unregister('app.none'),
                throwsA(isA<NotFoundException>()),
              );
            });
          });
        });
      });

      group('Given: aumid の内側に空白がある', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-01-02-01] - 拒否して registry に触れない', () {
            test('[Edge] T-WDV-NEV-13: 前後の空白を削除しても残る内側の空白を拒否する', () {
              _expectRejectedUntouched(
                'app x',
                (env) => env.register(' app x ', 'Kallr'),
              );
            });
          });
        });

        group('When: unregister を呼ぶ', () {
          group('Then: [T-02-02-01] - 拒否して registry に触れない', () {
            test('[Edge] T-WDV-NEV-24: 前後の空白を削除しても残る内側の空白を拒否する', () {
              _expectRejectedUntouched(
                'app x',
                (env) => env.unregister(' app x '),
              );
            });
          });
        });

        group('When: isRegistered を呼ぶ', () {
          group('Then: [T-03-02-01] - 拒否して registry に触れない', () {
            test('[Edge] T-WDV-NEV-27: 前後の空白を削除しても残る内側の空白を拒否する', () {
              _expectRejectedUntouched(
                'app x',
                (env) => env.isRegistered(' app x '),
              );
            });
          });
        });
      });

      group('Given: aumid に使えない文字がある', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-01-01-01] - 拒否して registry に触れない', () {
            test('[Error] T-WDV-NEV-20: ASCII 以外の文字を拒否する', () {
              _expectRejectedUntouched(
                'app.あ',
                (env) => env.register('app.あ', 'Kallr'),
              );
            });

            test('[Error] T-WDV-NEV-21: バックスラッシュを拒否する', () {
              _expectRejectedUntouched(
                r'app\x',
                (env) => env.register(r'app\x', 'Kallr'),
              );
            });
          });
        });

        group('When: unregister を呼ぶ', () {
          group('Then: [T-02-01-01] - 拒否して registry に触れない', () {
            test('[Error] T-WDV-NEV-22: ASCII 以外の文字を拒否する', () {
              _expectRejectedUntouched(
                'app.あ',
                (env) => env.unregister('app.あ'),
              );
            });

            test('[Error] T-WDV-NEV-23: バックスラッシュを拒否する', () {
              _expectRejectedUntouched(
                r'app\x',
                (env) => env.unregister(r'app\x'),
              );
            });
          });
        });

        group('When: isRegistered を呼ぶ', () {
          group('Then: [T-03-01-01] - 拒否して registry に触れない', () {
            test('[Error] T-WDV-NEV-25: ASCII 以外の文字を拒否する', () {
              _expectRejectedUntouched(
                'app.あ',
                (env) => env.isRegistered('app.あ'),
              );
            });

            test('[Error] T-WDV-NEV-26: バックスラッシュを拒否する', () {
              _expectRejectedUntouched(
                r'app\x',
                (env) => env.isRegistered(r'app\x'),
              );
            });
          });
        });
      });

      group('Given: 使える文字だけの aumid と非 ASCII の displayName', () {
        group('When: register を呼ぶ', () {
          group('Then: [T-01-01] - displayName を変えずに書き込む', () {
            test('[Edge] T-WDV-NEV-28: 日本語と絵文字の displayName をそのまま書き込む', () {
              const aumid = 'Kallr.PoC_w1-w7';
              const displayName = 'Kallr 通知テスト 🔔';

              environment.register(aumid, displayName);

              expect(registry.writeArgs, [aumid]);
              expect(registry.readDisplayName(aumid), displayName);
            });
          });
        });
      });
    });
  });
}
