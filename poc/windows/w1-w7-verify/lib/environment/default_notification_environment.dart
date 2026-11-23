// src: lib/environment/default_notification_environment.dart
// @(#) : DefaultNotificationEnvironment
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';
import 'aumid_registry.dart';
import 'evaluate_availability.dart';
import 'notification_environment.dart';
import 'notification_setting_source.dart';
import 'require_aumid.dart';

/// [NotificationEnvironment] over an [AumidRegistry] and a
/// [NotificationSettingSource]; never calls the OS directly.
final class DefaultNotificationEnvironment implements NotificationEnvironment {
  /// Creates the environment reading and writing [registry] and reading
  /// [settings].
  const DefaultNotificationEnvironment(this.registry, this.settings);

  /// Store of the AUMID registrations.
  final AumidRegistry registry;

  /// Source of the OS notification settings.
  final NotificationSettingSource settings;

  @override
  Availability check(String aumid) =>
      evaluateAvailability(aumid, registry, settings);

  @override
  void register(String aumid, String displayName) {
    final id = requireAumid(aumid);
    if (displayName.trim().isEmpty) {
      throw const UsageException('DisplayName must not be empty');
    }
    registry.write(id, displayName);
  }

  @override
  void unregister(String aumid) {
    final id = requireAumid(aumid);
    if (!registry.delete(id)) {
      throw NotFoundException('AUMID is not registered: $id');
    }
  }

  @override
  bool isRegistered(String aumid) => registry.exists(requireAumid(aumid));
}
