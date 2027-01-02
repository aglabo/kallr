// src: lib/windows/__tests__/system/win_registry-realio.system.spec.dart
// @(#) : real-machine tests for WinRegistry (HKCU)
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

@TestOn('windows')
@Tags(['system'])
library;

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/windows/win_registry.dart';

// helpers
import '../registry_helpers.dart';

// internal helpers

/// Matches [api] refused by the ACL or the OS (ERROR_ACCESS_DENIED).
Matcher _throwsAccessDenied(String api) => throwsA(
  isA<RegistryException>()
      .having((e) => e.message, 'message', '$api failed')
      .having((e) => e.win32Code, 'win32Code', 5),
);

/// One read operation on a registration, with its ID branch and name.
typedef _ReadCase = ({
  String branch,
  String name,
  Object? Function(WinRegistry registry, String aumid) read,
});

/// Operations that open the key to read it.
final List<_ReadCase> _readCases = [
  (branch: '01', name: 'exists', read: (r, aumid) => r.exists(aumid)),
  (
    branch: '02',
    name: 'readDisplayName',
    read: (r, aumid) => r.readDisplayName(aumid),
  ),
];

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
            test('[Edge] T-WDV-WRG-02: 例外を投げず false を返す', () {
              final aumid = newTestAumid('delete-missing');

              expect(registry.delete(aumid), isFalse);
            });
          });
        });

        group('When: 存在と DisplayName を問い合わせる', () {
          group('Then: [N-003-09] - 未登録を報告する', () {
            test('[Normal] T-WDV-WRG-03: exists は false、readDisplayName は null を返す', () {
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
            test('[Normal] T-WDV-WRG-04: 後から書いた DisplayName を返す', () {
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
            test('[Normal] T-WDV-WRG-05: true を返し、キーがなくなる', () {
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
            test('[Error] T-WDV-WRG-06: RegCreateKeyExW の RegistryException (win32Code 5) を投げる', () {
              final aumid = newTestAumid('deny-set');
              registry.write(aumid, 'Before');
              denyOnTestKey(aumid, 'SetValue');

              expect(
                () => registry.write(aumid, 'After'),
                _throwsAccessDenied('RegCreateKeyExW'),
              );
              expect(registry.readDisplayName(aumid), 'Before');
            });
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

        group('When: 登録を読み取る操作を呼ぶ', () {
          group('Then: [N-003-06] - 失敗する', () {
            for (final c in _readCases) {
              test('[Error] T-WDV-WRG-07-${c.branch}: ${c.name} は '
                  'RegOpenKeyExW の RegistryException (win32Code 5) を投げる', () {
                expect(
                  () => c.read(registry, aumid),
                  _throwsAccessDenied('RegOpenKeyExW'),
                );
              });
            }
          });
        });
      });

      group('Given: Delete を拒否した登録済みのテスト用 AUMID', () {
        group('When: delete を呼ぶ', () {
          group('Then: [N-003-07] - 失敗してキーを残す', () {
            test('[Error] T-WDV-WRG-08: RegDeleteKeyW の RegistryException (win32Code 5) を投げる', () {
              final aumid = newTestAumid('deny-delete');
              registry.write(aumid, 'kallr test app');
              denyOnTestKey(aumid, 'Delete');

              expect(
                () => registry.delete(aumid),
                _throwsAccessDenied('RegDeleteKeyW'),
              );
              expect(registry.exists(aumid), isTrue);
            });
          });
        });
      });

      group('Given: サブキーを持つ登録済みのテスト用 AUMID', () {
        group('When: delete を呼ぶ', () {
          group('Then: 失敗してキーを残す', () {
            test('[Error] T-WDV-WRG-09: RegDeleteKeyW の RegistryException (win32Code 5) を投げる', () {
              final aumid = newTestAumid('subkey');
              registry.write(aumid, 'kallr test app');
              createTestSubKey(aumid);

              expect(
                () => registry.delete(aumid),
                _throwsAccessDenied('RegDeleteKeyW'),
              );
              expect(registry.exists(aumid), isTrue);
            });
          });
        });
      });

      group('Given: DisplayName のないテスト用 AUMID のキー', () {
        group('When: 存在と DisplayName を問い合わせる', () {
          group('Then: [N-003-10] - 空の名前で登録済みと報告する', () {
            test(
              '[Edge] T-WDV-WRG-10: exists は true、readDisplayName は空文字を返す',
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

      group('Given: 空の DisplayName', () {
        group('When: write して読み戻す', () {
          group('Then: 空文字の名前で登録する', () {
            test(
              '[Edge] T-WDV-WRG-11: exists は true、readDisplayName は空文字を返す',
              () {
                final aumid = newTestAumid('empty-name');

                registry.write(aumid, '');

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
