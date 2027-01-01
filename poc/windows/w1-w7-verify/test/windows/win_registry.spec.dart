// src: test/windows/win_registry.spec.dart
// @(#) : real-machine tests for WinRegistry (HKCU)
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

@TestOn('windows')
library;

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/default_notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/windows/win_registry.dart';

// helpers
import 'package:w1_w7_verify/environment/__tests__/fakes.dart';

import '../registry_helpers.dart';

// internal helpers

/// Matches a registry call refused by the ACL (ERROR_ACCESS_DENIED).
final _throwsAccessDenied = throwsA(
  isA<RegistryException>().having((e) => e.win32Code, 'win32Code', 5),
);

/// Path of the test key [testKey], as [snapshotAumidRegistry] prints it.
String _path(String testKey) => 'Software\\Classes\\AppUserModelId\\$testKey';

void main() {
  setUpAll(sweepStaleTestKeys);

  group('WinRegistry (real registry)', () {
    /// Reads and writes the registrations under HKCU.
    group('T-WDV-WRG: WinRegistry', () {
      const registry = WinRegistry();

      group('Given: 未登録のテスト用 AUMID', () {
        group('When: write を呼ぶ', () {
          group('Then: [N-003-01] - 登録される', () {
            test(
              '[Normal] T-WDV-WRG-01: exists は true になり、書き込んだ DisplayName を返す',
              () {
                final aumid = newTestAumid('register');

                registry.write(aumid, 'kallr test app');

                expect(registry.exists(aumid), isTrue);
                expect(registry.readDisplayName(aumid), 'kallr test app');
              },
            );
          });
        });

        group('When: delete を呼ぶ', () {
          group('Then: [N-003-04] - 何もしない', () {
            test('[Edge] T-WDV-WRG-04: 例外を投げず false を返す', () {
              final aumid = newTestAumid('delete-missing');

              expect(registry.delete(aumid), isFalse);
            });
          });
        });

        group('When: 存在と DisplayName を問い合わせる', () {
          group('Then: [N-003-09] - 未登録を報告する', () {
            test('[Normal] T-WDV-WRG-10: exists は false、readDisplayName は null を返す', () {
              final aumid = newTestAumid('missing');

              expect(registry.exists(aumid), isFalse);
              expect(registry.readDisplayName(aumid), isNull);
            });
          });
        });
      });

      group('Given: 登録済みのテスト用 AUMID', () {
        group('When: write を呼ぶ', () {
          group('Then: [N-003-02] - DisplayName を上書きする', () {
            test('[Normal] T-WDV-WRG-02: 後から書いた DisplayName を返す', () {
              final aumid = newTestAumid('overwrite');
              registry.write(aumid, 'kallr before');

              registry.write(aumid, 'kallr after');

              expect(registry.readDisplayName(aumid), 'kallr after');
              expect(registry.exists(aumid), isTrue);
            });
          });
        });

        group('When: delete を呼ぶ', () {
          group('Then: [N-003-03] - 登録を削除する', () {
            test('[Normal] T-WDV-WRG-03: true を返し、キーがなくなる', () {
              final aumid = newTestAumid('delete');
              registry.write(aumid, 'Kallr Test');

              final deleted = registry.delete(aumid);

              expect(deleted, isTrue);
              expect(registry.exists(aumid), isFalse);
              expect(registry.readDisplayName(aumid), isNull);
            });
          });
        });
      });

      group('Given: SetValue を拒否した登録済みのテスト用 AUMID', () {
        group('When: write を呼ぶ', () {
          group('Then: [N-003-05] - 失敗して値を変えない', () {
            test(
              '[Error] T-WDV-WRG-05: win32Code 5 の RegistryException を投げる',
              () {
                final aumid = newTestAumid('deny-set');
                registry.write(aumid, 'Before');
                denyOnTestKey(aumid, 'SetValue');

                expect(
                  () => registry.write(aumid, 'After'),
                  _throwsAccessDenied,
                );
                expect(registry.readDisplayName(aumid), 'Before');
              },
            );
          });
        });
      });

      group('Given: QueryValues を拒否した登録済みのテスト用 AUMID', () {
        late String aumid;

        setUp(() {
          aumid = newTestAumid('deny-query');
          registry.write(aumid, 'kallr test app');
          denyOnTestKey(aumid, 'QueryValues');
        });

        group('When: exists を呼ぶ', () {
          group('Then: [N-003-06] - 失敗する', () {
            test(
              '[Error] T-WDV-WRG-06: win32Code 5 の RegistryException を投げる',
              () {
                expect(() => registry.exists(aumid), _throwsAccessDenied);
              },
            );
          });
        });

        group('When: readDisplayName を呼ぶ', () {
          group('Then: [N-003-06] - 失敗する', () {
            test(
              '[Error] T-WDV-WRG-07: win32Code 5 の RegistryException を投げる',
              () {
                expect(
                  () => registry.readDisplayName(aumid),
                  _throwsAccessDenied,
                );
              },
            );
          });
        });
      });

      group('Given: Delete を拒否した登録済みのテスト用 AUMID', () {
        group('When: delete を呼ぶ', () {
          group('Then: [N-003-07] - 失敗してキーを残す', () {
            test(
              '[Error] T-WDV-WRG-08: win32Code 5 の RegistryException を投げる',
              () {
                final aumid = newTestAumid('deny-delete');
                registry.write(aumid, 'kallr test app');
                denyOnTestKey(aumid, 'Delete');

                expect(() => registry.delete(aumid), _throwsAccessDenied);
                expect(registry.exists(aumid), isTrue);
              },
            );
          });
        });
      });

      group('Given: WinRegistry を使う DefaultNotificationEnvironment', () {
        const environment = DefaultNotificationEnvironment(
          registry,
          FakeNotificationSettingSource(NotificationSetting.enabled),
        );

        group('When: 空白だけの aumid で register を呼ぶ', () {
          group('Then: [N-003-08] - 書き込まずに拒否する', () {
            test('[Error] T-WDV-WRG-09: UsageException を投げ、レジストリを変えない', () {
              final before = snapshotAumidRegistry();
              final removeAdded = captureAumidCleanup();
              // Tear-downs run last-first: remove, then check the result.
              addTearDown(() => expect(snapshotAumidRegistry(), before));
              addTearDown(removeAdded);

              Object? error;
              try {
                environment.register('   ', 'Kallr Test');
              } catch (e) {
                error = e;
              }

              expect(snapshotAumidRegistry(), before);
              expect(error, isA<UsageException>());
            });
          });
        });
      });

      /// The cleanup of [captureAumidCleanup], run on a surrogate base key
      /// that already holds values and keys.
      group('Given: DisplayName を持つ代理のベースキー', () {
        late String base;

        setUp(() {
          base = newTestAumid('pre-value');
          setTestValue(base, 'DisplayName', 'Before');
        });

        group('When: 何も書き込まずに後始末する', () {
          group('Then: [N-004-03] - 値を残す', () {
            test('[Edge] T-WDV-WRG-13: 呼び出し前の DisplayName が残る', () {
              final removeAdded = captureAumidCleanup(base);

              removeAdded();

              expect(snapshotAumidRegistry(base), [
                'key ${_path(base)}',
                'value ${_path(base)} [DisplayName] String = Before',
              ]);
            });
          });
        });

        group('When: 値を書き換えてから後始末する', () {
          group('Then: [N-004-03] - 削除も復元もしない', () {
            test('[Edge] T-WDV-WRG-14: 書き換え後の DisplayName が残る', () {
              final removeAdded = captureAumidCleanup(base);
              setTestValue(base, 'DisplayName', 'Kallr Test');

              removeAdded();

              expect(snapshotAumidRegistry(base), [
                'key ${_path(base)}',
                'value ${_path(base)} [DisplayName] String = Kallr Test',
              ]);
            });
          });
        });
      });

      group('Given: 空白 3 文字のキーを持つ代理のベースキー', () {
        const blank = '   ';

        group('When: 何も書き込まずに後始末する', () {
          group('Then: [N-004-03] - キーと値を残す', () {
            test('[Edge] T-WDV-WRG-15: 呼び出し前の空白キーと DisplayName が残る', () {
              final base = newTestAumid('pre-key');
              setTestValue(base, 'DisplayName', 'Before', child: blank);
              final removeAdded = captureAumidCleanup(base);

              removeAdded();

              expect(snapshotAumidRegistry(base), [
                'key ${_path(base)}',
                'key ${_path(base)}\\$blank',
                'value ${_path(base)}\\$blank [DisplayName] String = Before',
              ]);
            });
          });
        });

        group('When: そのキーに値を追加してから後始末する', () {
          group('Then: [N-004-03] - 追加した値だけを削除する', () {
            test('[Edge] T-WDV-WRG-16: DisplayName を削除し、キーと他の値を残す', () {
              final base = newTestAumid('added-value');
              setTestValue(base, 'Other', 'keep', child: blank);
              final removeAdded = captureAumidCleanup(base);
              setTestValue(base, 'DisplayName', 'Kallr Test', child: blank);

              removeAdded();

              expect(snapshotAumidRegistry(base), [
                'key ${_path(base)}',
                'key ${_path(base)}\\$blank',
                'value ${_path(base)}\\$blank [Other] String = keep',
              ]);
            });
          });
        });
      });

      group('Given: DisplayName のないテスト用 AUMID のキー', () {
        group('When: 存在と DisplayName を問い合わせる', () {
          group('Then: [N-003-10] - 空の名前で登録済みと報告する', () {
            test(
              '[Edge] T-WDV-WRG-11: exists は true、readDisplayName は空文字を返す',
              () {
                final aumid = newTestAumid('no-name');
                createEmptyTestKey(aumid);

                expect(registry.exists(aumid), isTrue);
                expect(registry.readDisplayName(aumid), '');
              },
            );
          });
        });
      });

      group('Given: 非 ASCII の DisplayName', () {
        group('When: write して読み戻す', () {
          group('Then: [N-003-11] - 同じ文字列を返す', () {
            test('[Edge] T-WDV-WRG-12: 末尾に NUL を付けずに返す', () {
              final aumid = newTestAumid('non-ascii');

              registry.write(aumid, '通知テスト é 🔔');

              expect(registry.readDisplayName(aumid), '通知テスト é 🔔');
            });
          });
        });
      });
    });
  });
}
