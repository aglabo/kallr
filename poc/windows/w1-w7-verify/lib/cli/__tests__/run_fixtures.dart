// src: lib/cli/__tests__/run_fixtures.dart
// @(#) : Records, failures and fakes shared by the run tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';
import 'package:w1_w7_verify/tag/providers.dart';

import '../../environment/__tests__/mock_notification_environment.dart';
import '../../schedule/__tests__/fakes.dart';

// constants

/// Tag built from the clock, machine id and random of `runCli`: that of
/// [storedRecord] and the one `add` is expected to print.
const kTag = '20261130120000-0a1b2c3d-0123456789abcdef';

/// Check result that is not ok, with a reason of its own: for the unavailable
/// `add` reason case and the `show` cases.
const unregisteredAvailability = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID is not registered',
);

/// Failure of `register`, for the registry error case.
const registryError = RegistryException('write failed', win32Code: 5);

/// Failure of `check`: a registry read error.
const checkError = RegistryException('read failed', win32Code: 5);

/// Failure of `unregister`, for the not found case.
const notFound = NotFoundException('not registered: app.x');

/// Failure of the store, for the storage error cases.
const storageError = StorageException('db is corrupted');

// records

/// One mapping record, due after the clock of `runCli`, already stored when
/// `list`, `cancel` or `re-register-all` runs.
final storedRecord = MappingRecord(
  batchId: 'b1',
  alarmId: 'a1',
  tag: kTag,
  at: DateTime.utc(2026, 12, 1, 9),
  title: 't',
  registeredAt: DateTime(2026, 11, 30, 12),
);

/// A record due before the clock of `runCli`, for the `re-register-all` cases.
final pastRecord = MappingRecord(
  batchId: 'b2',
  alarmId: 'a2',
  tag: 'T2',
  at: DateTime.utc(2026, 11, 1, 9),
  title: 't',
  registeredAt: DateTime(2026, 10, 30, 12),
);

/// Returns a record of the key (b[id], a[id]) with the Tag [tag] (`T[id]` when
/// omitted), due at [at] (after the clock of `runCli` when omitted).
MappingRecord numberedRecord(String id, {String? tag, DateTime? at}) =>
    MappingRecord(
      batchId: 'b$id',
      alarmId: 'a$id',
      tag: tag ?? 'T$id',
      at: at ?? storedRecord.at,
      title: 't',
      registeredAt: storedRecord.registeredAt,
    );

/// Builds a mapping table that holds [records], put in their order.
///
/// Returns a new table on every call.
FakeMappingTable tableOf(List<MappingRecord> records) {
  final table = FakeMappingTable([]);
  records.forEach(table.put);
  return table;
}

/// Builds a mapping table that holds [storedRecord] only.
///
/// Returns a new table on every call.
FakeMappingTable storedTable() => tableOf([storedRecord]);

// list cases

/// Notification time of the `list` cases: 09:00 local time.
final localNine = DateTime(2026, 12, 1, 9);

/// Mapping record due at [localNine], stored for the `list` cases.
final listRecord = numberedRecord('1', at: localNine.toUtc());

/// Scheduled toast of [listRecord].
final listToast = ScheduledToast(
  tag: listRecord.tag,
  group: kGroup,
  at: listRecord.at,
);

/// [localNine] as `list` writes it: ISO 8601 followed by the local offset of
/// that time, whatever the time zone of the host is.
String localNineText() {
  final offset = localNine.timeZoneOffset;
  final hhmm = offset.abs().toString().padLeft(15, '0').substring(0, 5);
  return '2026-12-01T09:00:00.000${offset.isNegative ? '-' : '+'}$hhmm';
}

// fakes

/// Random source whose [randomHex64] always throws, for the cases of an error
/// raised while `add` runs.
class ThrowingRandom implements RandomSourceProvider {
  /// Creates the source throwing [error].
  const ThrowingRandom(this.error);

  /// Failure thrown by [randomHex64].
  final Object error;

  /// Throws [error].
  @override
  String randomHex64() => throw error;
}

/// Environment whose [check], [isRegistered], [register] and [unregister] always
/// throw, for the cases of a failing environment command.
class ThrowingEnvironment extends MockNotificationEnvironment {
  /// Creates the environment throwing [error].
  ThrowingEnvironment(this.error) : super(const Availability.ok());

  /// Failure thrown by [check], [isRegistered], [register] and [unregister].
  final Object error;

  /// Throws [error].
  @override
  Availability check(String aumid) => throw error;

  /// Throws [error].
  @override
  bool isRegistered(String aumid) => throw error;

  /// Throws [error].
  @override
  void register(String aumid, String displayName) => throw error;

  /// Throws [error].
  @override
  void unregister(String aumid) => throw error;
}

/// Environment that has registered the AUMID `app.x` only, for the case of a
/// recorded AUMID that is not registered.
class SingleAumidEnvironment extends MockNotificationEnvironment {
  /// Creates the environment; [check] reports ok.
  SingleAumidEnvironment() : super(const Availability.ok());

  /// Records the call and returns true for `app.x` only.
  @override
  bool isRegistered(String aumid) {
    super.isRegistered(aumid);
    return aumid == 'app.x';
  }
}
