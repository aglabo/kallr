// src: lib/schedule/scheduling_service.dart
// @(#) : SchedulingService: registers toast notifications and keeps the mapping table in step
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../environment/notification_environment.dart';
import '../errors.dart';
import '../models.dart';
import '../store/mapping_table.dart';
import '../tag/providers.dart';
import '../tag/tag_allocator.dart';
import 'clock_provider.dart';
import 'toast_scheduler.dart';

/// Registers toast notifications with the OS and records them in the mapping table.
final class SchedulingService {
  /// Creates the service from its collaborators.
  SchedulingService({
    required NotificationEnvironment env,
    required ToastScheduler scheduler,
    required MappingTable table,
    required ClockProvider clock,
    required RandomSourceProvider random,
    required MachineIdProvider machineId,
  }) : _env = env,
       _scheduler = scheduler,
       _table = table,
       _clock = clock,
       _random = random,
       _machineId = machineId;

  final NotificationEnvironment _env;
  final ToastScheduler _scheduler;
  final MappingTable _table;
  final ClockProvider _clock;
  final RandomSourceProvider _random;
  final MachineIdProvider _machineId;

  /// Registers a notification for ([batchId], [alarmId]) at [at] and returns its record.
  ///
  /// Throws [UnavailableException] before any side effect when notifications cannot be shown.
  ///
  /// When the key already has a toast in the scheduler, the toast is replaced in four stages
  /// (table.replace, scheduler.add, scheduler.remove, table.completeRemoval).
  /// When the OS rejects stage 2 (ScheduleException), stage 1 is aborted and the error is rethrown;
  /// any other error, and a failure in a later stage, keep the pending row.
  MappingRecord add({
    required String batchId,
    required String alarmId,
    required DateTime at,
    required String title,
    required String aumid,
  }) {
    final availability = _env.check(aumid);
    if (!availability.ok) throw UnavailableException(availability);
    final current = _table.get(batchId, alarmId);
    final toasts = _scheduler.list(kGroup);
    final registeredAt = _clock.now();
    final tag = allocateTag(
      random: _random,
      machineId: _machineId,
      existingTags: {...toasts.map((t) => t.tag), ..._table.tags()},
      registeredAt: registeredAt,
    );
    final record = MappingRecord(
      batchId: batchId,
      alarmId: alarmId,
      tag: tag,
      at: at.toUtc(),
      title: title,
      registeredAt: registeredAt,
    );
    final replaced = current != null && toasts.any((t) => t.tag == current.tag);
    if (replaced) {
      final queueId = _table.replace(record);
      try {
        _scheduler.add(tag: tag, group: kGroup, at: at, title: title);
      } on ScheduleException {
        // The OS refused the new toast (SCH-R-010): nothing was registered, so undo stage 1.
        // Other errors are programming errors and must keep the pending row.
        _table.abortReplacement(queueId);
        rethrow;
      }
      _scheduler.remove(current.tag, kGroup);
      _table.completeRemoval(queueId);
    } else {
      _scheduler.add(tag: tag, group: kGroup, at: at, title: title);
      _table.put(record);
    }
    return record;
  }

  /// Cancels the notification of ([batchId], [alarmId]).
  ///
  /// Provisional stub: does nothing. The real implementation is task T-14 / T-15.
  void cancel({required String batchId, required String alarmId}) {}

  /// Cancels the notification of ([batchId], [alarmId]).
  ///
  /// Provisional stub: does nothing. The real implementation is task T-14 / T-15.
  void cancel({required String batchId, required String alarmId}) {}

  /// Cancels the notification of ([batchId], [alarmId]).
  ///
  /// Provisional stub: does nothing. The real implementation is task T-14 / T-15.
  void cancel({required String batchId, required String alarmId}) {}

  /// Registers the records of the mapping table again for [aumid] and reports the result.
  ///
  /// Provisional stub: registers nothing and returns a report whose lists are all empty.
  /// The real implementation is task T-14 / T-17.
  ReRegisterReport reRegisterAll({required String aumid}) =>
      const ReRegisterReport(
        registered: [],
        failed: [],
        skippedPast: [],
        alreadyPresent: [],
      );

  /// Returns the merged view of the mapping table and the OS schedule.
  ///
  /// A toast the table does not know at all is an orphan (an earlier add stopped after the
  /// OS registration). A table record without a toast is stale. Superseded toasts that
  /// still await removal are not listed.
  List<ScheduleEntry> list() {
    final toasts = _scheduler.list(kGroup);
    final records = _table.all();
    final toastByTag = {for (final t in toasts) t.tag: t};
    final knownTags = _table.tags();
    final recordTags = {for (final r in records) r.tag};
    return [
      for (final r in records)
        ScheduleEntry(
          state: toastByTag.containsKey(r.tag)
              ? EntryState.ok
              : EntryState.stale,
          record: r,
          toast: toastByTag[r.tag],
        ),
      for (final t in toasts)
        if (!recordTags.contains(t.tag) && !knownTags.contains(t.tag))
          ScheduleEntry(state: EntryState.orphan, toast: t),
    ];
  }

  /// Adds the table records whose Tag is not in the OS schedule and whose time is later
  /// than now again, with their stored Tag, time and title, and reports them as registered.
  ///
  /// A record whose Tag is already scheduled is reported as already present, whatever its
  /// time, and is not added, so no duplicate is created. A record that is not scheduled and
  /// whose time is now or earlier is reported as skipped past and is not added; this is not
  /// a failure.
  ///
  /// When the OS rejects an addition (ScheduleException), that record is reported as failed
  /// with the reason instead, and the run continues with the remaining records. Any other
  /// error of an addition is not caught. The mapping table is not changed in any case.
  ///
  /// Throws [UnavailableException] before any side effect when notifications cannot be shown.
  ReRegisterReport reRegisterAll({required String aumid}) {
    final availability = _env.check(aumid);
    if (!availability.ok) throw UnavailableException(availability);
    final scheduledTags = {for (final t in _scheduler.list(kGroup)) t.tag};
    final now = _clock.now();
    final records = _table.all();
    bool isScheduled(MappingRecord r) => scheduledTags.contains(r.tag);
    bool isPast(MappingRecord r) => !r.at.isAfter(now);
    final alreadyPresent = records.where(isScheduled).toList();
    final unscheduled = records.where((r) => !isScheduled(r)).toList();
    final skippedPast = unscheduled.where(isPast).toList();
    final registered = <MappingRecord>[];
    final failed = <({MappingRecord record, String reason})>[];
    for (final r in unscheduled.where((r) => !isPast(r))) {
      try {
        _scheduler.add(tag: r.tag, group: kGroup, at: r.at, title: r.title);
        registered.add(r);
      } on ScheduleException catch (e) {
        failed.add((record: r, reason: e.toString()));
      }
    }
    return ReRegisterReport(
      registered: registered,
      failed: failed,
      skippedPast: skippedPast,
      alreadyPresent: alreadyPresent,
    );
  }
}
