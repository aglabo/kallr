// src: lib/schedule/__tests__/fixtures.dart
// @(#) : Fixture, constants, builders and matchers shared by SchedulingService tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:test/test.dart';
import 'package:w1_w7_verify/environment/notification_environment.dart';
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/models.dart';
import 'package:w1_w7_verify/schedule/scheduling_service.dart';
import 'package:w1_w7_verify/schedule/toast_scheduler.dart';
import 'package:w1_w7_verify/tag/providers.dart';

import 'fakes.dart';

// constants

/// AUMID used unless a case passes another one.
const String kAumid = 'Kallr.Test';

/// Random value the fixture returns by default; [add1Tag] and the other Tags end in it.
const String kRandom = '0123456789abcdef';

/// Second random value, for the cases where the first Tag is a duplicate.
const String kRandom2 = 'fedcba9876543210';

/// Tag of `OLD`, the toast currently registered for b1/a1.
const String oldTag = '20261122090000-a1b2c3d4-0123456789abcdef';

/// Tag of `PND`, the pending row of a stopped replacement, or the toast of another key.
const String pndTag = '20261122093000-a1b2c3d4-0123456789abcdef';

/// Tag of `ADD1`, allocated by the first add of the fixture.
const String add1Tag = '20261122100000-a1b2c3d4-0123456789abcdef';

/// Tag of `ADD2`, allocated when the first random value collides.
const String add2Tag = '20261122100000-a1b2c3d4-fedcba9876543210';

/// Time of the fixture clock (local).
final DateTime fixedNow = DateTime(2026, 11, 22, 10);

/// Notification time `A1` (2026-11-22T12:00:00+09:00).
final DateTime notifyAt = DateTime.parse('2026-11-22T12:00:00+09:00');

/// Result of a check that finds the AUMID unregistered.
const Availability unavailable = Availability(
  registered: false,
  displayNameSet: false,
  ok: false,
  reason: 'AUMID が未登録',
);

/// Log entries of the calls that change the OS schedule.
const Set<String> schedulerWrites = {'scheduler.add', 'scheduler.remove'};

/// Log entries of the calls that change the mapping table.
const Set<String> tableWrites = {
  'table.put',
  'table.replace',
  'table.remove',
  'table.completeRemoval',
  'table.abortReplacement',
};

/// Log entries of every call that changes the OS schedule or the mapping table.
const Set<String> writeCalls = {...schedulerWrites, ...tableWrites};

// builders

/// Builds a mapping record.
///
/// [at] is the notification time; the record holds it in UTC. [registeredAt]
/// defaults to 2026-11-22 09:00 local. The other arguments default to b1/a1, `OLD`.
MappingRecord recordOf({
  String batchId = 'b1',
  String alarmId = 'a1',
  String tag = oldTag,
  required DateTime at,
  String title = 't0',
  DateTime? registeredAt,
}) => MappingRecord(
  batchId: batchId,
  alarmId: alarmId,
  tag: tag,
  at: at.toUtc(),
  title: title,
  registeredAt: registeredAt ?? DateTime(2026, 11, 22, 9),
);

/// Builds the scheduled toast of [tag] at [at] in the kallr group.
ScheduledToast toastOf(String tag, DateTime at) =>
    ScheduledToast(tag: tag, group: 'kallr', at: at);

// matchers

/// Matches a call that throws a [ScheduleException] carrying [hresult].
Matcher throwsHresult(int hresult) => throwsA(
  isA<ScheduleException>().having((e) => e.hresult, 'hresult', hresult),
);

/// Matches a call that throws a [StorageException] carrying [message].
Matcher throwsStorage(String message) => throwsA(
  isA<StorageException>().having((e) => e.message, 'message', message),
);

/// Matches a call that throws a [UsageException] carrying [message].
Matcher throwsUsage(String message) =>
    throwsA(isA<UsageException>().having((e) => e.message, 'message', message));

// fixture

/// [SchedulingService] under test with its fakes. The table and the schedule start empty.
///
/// The scheduler and the table also log the arguments of their calls
/// (see [ArgLoggingScheduler] and [ArgLoggingTable]).
class ServiceFixture {
  /// Creates the service and its fakes.
  ///
  /// [availability] is what `env.check` returns. [random] replaces the random
  /// source (default: always [kRandom]). [createTable] builds a special table
  /// that shares the log (default: [ArgLoggingTable]).
  ServiceFixture({
    Availability availability = const Availability.ok(),
    RandomSourceProvider? random,
    FakeMappingTable Function(CallLog log)? createTable,
  }) {
    env = FakeEnvironment(log, availability: availability);
    scheduler = ArgLoggingScheduler(log);
    table = createTable?.call(log) ?? ArgLoggingTable(log);
    service = SchedulingService(
      env: env,
      scheduler: scheduler,
      table: table,
      clock: FixedClock(fixedNow),
      random: random ?? FixedRandom(kRandom),
      machineId: FixedMachineId('a1b2c3d4'),
    );
  }

  /// Calls made to the fakes since the last setup step.
  final CallLog log = [];

  /// Environment fake.
  late final FakeEnvironment env;

  /// Scheduler fake.
  late final MockToastScheduler scheduler;

  /// Mapping table fake.
  late final FakeMappingTable table;

  /// Service under test.
  late final SchedulingService service;

  /// Setup: puts [record] into the table and, when [scheduled], its toast into
  /// the schedule. Clears the log.
  void store(MappingRecord record, {bool scheduled = true}) {
    table.put(record);
    if (scheduled) scheduler.seed(toastOf(record.tag, record.at));
    log.clear();
  }

  /// Setup: queues the replacement of the stored key by [record] and, when
  /// [scheduled], puts the toast of [record] into the schedule. Clears the log.
  void queueReplacement(MappingRecord record, {bool scheduled = false}) {
    table.replace(record);
    if (scheduled) scheduler.seed(toastOf(record.tag, record.at));
    log.clear();
  }

  /// Runs `add`; every argument that is not passed is valid.
  ///
  /// Defaults: b1/a1, [notifyAt], title `t1`, [kAumid]. Returns the record.
  MappingRecord add({
    String batchId = 'b1',
    String alarmId = 'a1',
    DateTime? at,
    String title = 't1',
    String aumid = kAumid,
  }) => service.add(
    batchId: batchId,
    alarmId: alarmId,
    at: at ?? notifyAt,
    title: title,
    aumid: aumid,
  );

  /// Runs `cancel` of b1/a1 unless another key is passed.
  void cancel({String batchId = 'b1', String alarmId = 'a1'}) =>
      service.cancel(batchId: batchId, alarmId: alarmId);

  /// Runs `reRegisterAll` with [aumid] and returns its report.
  ReRegisterReport reRegisterAll({String aumid = kAumid}) =>
      service.reRegisterAll(aumid: aumid);

  /// Returns the Tags of the toasts in the OS schedule.
  List<String> scheduledTags() => [
    for (final t in scheduler.list('kallr')) t.tag,
  ];
}
