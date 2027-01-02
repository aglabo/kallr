// src: lib/environment/__tests__/w5_check_helpers.dart
// @(#) : helpers shared by the w5Check tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:test/test.dart';

import 'package:w1_w7_verify/environment/default_notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/environment/permission_probe.dart';
import 'package:w1_w7_verify/environment/w5_check.dart';

import 'fakes.dart';
import 'mock_notification_environment.dart';

/// `記載なし` with surrounding whitespace.
const paddedUnclear = ' 記載なし ';

/// Recorded values that leave a field unclear.
const unclearValues = [
  null,
  '記載なし',
  paddedUnclear,
  '\u3000記載なし\u3000',
  '',
  '   ',
];

/// Runs w5Check on a W5 record with the AUMID [aumid], the permission
/// [recorded] and the install method [installMethod], against [env] and [probe].
///
/// Each omitted argument takes a value that matches the observed state.
/// A null [aumid], [recorded] or [installMethod] is recorded as unspecified.
/// Returns the report of that run.
W5Report checkRecord({
  String? aumid = 'com.kallr.app',
  String? recorded = 'user',
  String? installMethod = 'unpackaged',
  NotificationEnvironment? env,
  PermissionProbe probe = const FakePermissionProbe('user'),
}) => w5Check(
  W5Input(
    recordedAumid: aumid,
    recordedPermission: recorded,
    recordedInstallMethod: installMethod,
  ),
  env ?? MockNotificationEnvironment.ok(),
  probe,
);

/// Builds a [DefaultNotificationEnvironment] over [registry] and [settings], by
/// default fakes that fail on any call.
DefaultNotificationEnvironment untouchableEnvironment({
  FailingAumidRegistry? registry,
  FailingNotificationSettingSource? settings,
}) => DefaultNotificationEnvironment(
  registry ?? FailingAumidRegistry(),
  settings ?? FailingNotificationSettingSource(),
);

/// Asserts that running [call] against an untouchable environment satisfies
/// [matcher] without any call to the registry or the setting source.
void expectUntouched(
  Object? Function(NotificationEnvironment env) call,
  Object? matcher,
) {
  final registry = FailingAumidRegistry();
  final settings = FailingNotificationSettingSource();
  final env = untouchableEnvironment(registry: registry, settings: settings);

  expect(() => call(env), matcher);
  expect(registry.calls, 0);
  expect(settings.calls, 0);
}

/// Reads the status, recorded value and observed value of the results of
/// [report] whose field name is [field].
///
/// Returns every match, so a missing field shows up as an empty list.
Iterable<(W5FieldStatus, String?, String?)> valuesOf(
  W5Report report,
  String field,
) => report.fields
    .where((result) => result.field == field)
    .map((result) => (result.status, result.recorded, result.observed));

/// Reads the field name and status of every result of [report], in order.
Iterable<(String, W5FieldStatus)> statusesOf(W5Report report) =>
    report.fields.map((result) => (result.field, result.status));
