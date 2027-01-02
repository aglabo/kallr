// src: lib/environment/__tests__/fakes.dart
// @(#) : Fakes shared by the environment tests and the run tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:w1_w7_verify/environment/aumid_registry.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/environment/notification_setting_source.dart';
import 'package:w1_w7_verify/environment/permission_probe.dart';
import 'package:w1_w7_verify/errors.dart';

/// Registry failure with Win32 code 5 (access denied), thrown by the fakes.
const accessDeniedError = RegistryException('access denied', win32Code: 5);

/// In-memory [AumidRegistry] holding AUMID -> DisplayName.
class FakeAumidRegistry implements AumidRegistry {
  /// Creates a registry holding [entries] (AUMID -> DisplayName).
  ///
  /// A null DisplayName is a registered AUMID for which [readDisplayName]
  /// returns null.
  FakeAumidRegistry([Map<String, String?> entries = const {}])
    : _entries = {...entries};

  final Map<String, String?> _entries;

  /// Failure thrown by [exists]; null to answer from the entries.
  Exception? existsError;

  /// Failure thrown by [readDisplayName]; null to answer from the entries.
  Exception? readDisplayNameError;

  /// Failure thrown by [write]; null to store the entry.
  Exception? writeError;

  /// Failure thrown by [delete]; null to remove the entry.
  Exception? deleteError;

  /// AUMIDs passed to [exists], in call order.
  final List<String> existsArgs = [];

  /// AUMIDs passed to [readDisplayName], in call order.
  final List<String> readDisplayNameArgs = [];

  /// AUMIDs passed to [write], in call order.
  final List<String> writeArgs = [];

  /// AUMIDs passed to [delete], in call order.
  final List<String> deleteArgs = [];

  @override
  String? readDisplayName(String aumid) {
    readDisplayNameArgs.add(aumid);
    if (readDisplayNameError case final error?) throw error;
    return _entries[aumid];
  }

  @override
  bool exists(String aumid) {
    existsArgs.add(aumid);
    if (existsError case final error?) throw error;
    return _entries.containsKey(aumid);
  }

  @override
  void write(String aumid, String displayName) {
    writeArgs.add(aumid);
    if (writeError case final error?) throw error;
    _entries[aumid] = displayName;
  }

  @override
  bool delete(String aumid) {
    deleteArgs.add(aumid);
    if (deleteError case final error?) throw error;
    final existed = _entries.containsKey(aumid);
    _entries.remove(aumid);
    return existed;
  }
}

/// [NotificationSettingSource] that always returns [setting].
class FakeNotificationSettingSource implements NotificationSettingSource {
  /// Creates the fake returning [setting].
  const FakeNotificationSettingSource(this.setting);

  /// Value returned by [read].
  final NotificationSetting setting;

  @override
  NotificationSetting read(String aumid) => setting;
}

/// [NotificationSettingSource] that records the arguments of [read] and always
/// returns [setting].
class RecordingNotificationSettingSource implements NotificationSettingSource {
  /// Creates the fake returning [setting].
  RecordingNotificationSettingSource(this.setting);

  /// Value returned by [read].
  final NotificationSetting setting;

  /// AUMIDs passed to [read], in call order.
  final List<String> readArgs = [];

  @override
  NotificationSetting read(String aumid) {
    readArgs.add(aumid);
    return setting;
  }
}

/// [NotificationSettingSource] whose [read] always throws [error].
class ThrowingNotificationSettingSource implements NotificationSettingSource {
  /// Creates the fake throwing [error].
  const ThrowingNotificationSettingSource(this.error);

  /// Failure thrown by [read].
  final Exception error;

  @override
  NotificationSetting read(String aumid) => throw error;
}

/// [AumidRegistry] that fails on any call and counts the attempts in [calls].
class FailingAumidRegistry implements AumidRegistry {
  /// Number of calls received; must stay 0 for code that never touches it.
  int calls = 0;

  Never _fail() {
    calls++;
    throw StateError('AumidRegistry must not be called');
  }

  @override
  String? readDisplayName(String aumid) => _fail();

  @override
  bool exists(String aumid) => _fail();

  @override
  void write(String aumid, String displayName) => _fail();

  @override
  bool delete(String aumid) => _fail();
}

/// [NotificationSettingSource] that fails on any call and counts the attempts in [calls].
class FailingNotificationSettingSource implements NotificationSettingSource {
  /// Number of calls received; must stay 0 for code that never touches it.
  int calls = 0;

  @override
  NotificationSetting read(String aumid) {
    calls++;
    throw StateError('NotificationSettingSource must not be called');
  }
}

/// [PermissionProbe] that always returns [permission].
class FakePermissionProbe implements PermissionProbe {
  /// Creates the fake observing [permission].
  const FakePermissionProbe(this.permission);

  /// Value returned by [current].
  final String permission;

  @override
  String current() => permission;
}

/// [PermissionProbe] that counts the calls of [current] in [calls] and always
/// returns [permission].
class RecordingPermissionProbe implements PermissionProbe {
  /// Creates the fake observing [permission].
  RecordingPermissionProbe(this.permission);

  /// Value returned by [current].
  final String permission;

  /// Number of [current] calls received.
  int calls = 0;

  @override
  String current() {
    calls++;
    return permission;
  }
}
