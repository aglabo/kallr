// src: lib/environment/__tests__/unit/availability.unit.spec.dart
// @(#) : unit tests for Availability in notification_environment.dart
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/environment/notification_environment.dart';

// internal helpers

// # constants

/// Availability.ok(): the result for an environment that can notify.
const _ok = Availability.ok();

/// Availability built with every field given.
const _custom = Availability(
  registered: true,
  displayNameSet: false,
  setting: NotificationSetting.disabledForUser,
  ok: false,
  reason: 'not registered',
);

/// Availability built with the optional fields omitted.
const _minimal = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
);

/// Expected fields of [_ok] (branch, field, value).
const _okFields = <(String, String, Object?)>[
  ('01', 'registered', true),
  ('02', 'displayNameSet', true),
  ('03', 'setting', NotificationSetting.enabled),
  ('04', 'ok', true),
  ('05', 'reason', null),
];

/// Expected fields of [_custom] (branch, field, value).
const _customFields = <(String, String, Object?)>[
  ('01', 'registered', true),
  ('02', 'displayNameSet', false),
  ('03', 'setting', NotificationSetting.disabledForUser),
  ('04', 'ok', false),
  ('05', 'reason', 'not registered'),
];

// # functions

/// Reads the field [name] of [availability].
Object? _field(Availability availability, String name) => switch (name) {
  'registered' => availability.registered,
  'displayNameSet' => availability.displayNameSet,
  'setting' => availability.setting,
  'ok' => availability.ok,
  'reason' => availability.reason,
  _ => throw ArgumentError.value(name, 'name'),
};

void main() {
  group('Availability', () {
    /// The ok() constructor and the values retained by the general constructor.
    group('T-WDV-AVO: Availability', () {
      group('Given: Availability.ok()', () {
        group('When: 各フィールドを読む', () {
          for (final (branch, name, expected) in _okFields) {
            test('[Normal] T-WDV-AVO-01-$branch: $name は $expected である', () {
              expect(_field(_ok, name), expected);
            });
          }
        });
      });

      group('Given: 全フィールドを指定した Availability', () {
        group('When: 各フィールドを読む', () {
          for (final (branch, name, expected) in _customFields) {
            test(
              '[Normal] T-WDV-AVO-02-$branch: $name は指定した $expected を保持する',
              () {
                expect(_field(_custom, name), expected);
              },
            );
          }
        });
      });

      group('Given: setting と reason を省略した Availability', () {
        group('When: 省略したフィールドを読む', () {
          test('[Edge] T-WDV-AVO-03: setting と reason は null である', () {
            expect(_minimal.setting, isNull);
            expect(_minimal.reason, isNull);
          });
        });
      });
    });
  });
}
