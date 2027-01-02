// src: lib/schedule/scheduling_service.dart
// @(#) : SchedulingService: registers toast notifications and keeps the mapping table in step
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../environment/notification_environment.dart';
import '../environment/require_aumid.dart';
import '../errors.dart';
import '../ids.dart';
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
  /// [batchId], [alarmId] and [aumid] are trimmed, and the trimmed values are used.
  ///
  /// Throws [UsageException] when one of them is empty after that, or when [aumid] has a
  /// disallowed character or is too long (see [requireAumid]), and then
  /// [UnavailableException] when notifications cannot be shown; both before any side effect.
  ///
  /// After these checks, [add] first resumes the pending replacements of the table, and only
  /// then looks up the key and registers the requested notification.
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
    batchId = _requireId(batchId, 'batchId');
    alarmId = _requireId(alarmId, 'alarmId');
    final availability = _env.check(requireAumid(aumid));
    if (!availability.ok) throw UnavailableException(availability);
    _resumePending();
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

  /// Returns the normalized [raw].
  ///
  /// Throws [UsageException] naming the argument [name] when it is empty.
  String _requireId(String raw, String name) {
    final id = normalizeId(raw);
    if (id.isEmpty) throw UsageException('$name must not be empty');
    return id;
  }

  /// Tells whether the time of [record] is [now] or earlier, so it must not be added.
  bool _isDue(MappingRecord record, DateTime now) => !record.at.isAfter(now);

  /// Resumes the pending replacements of the table, oldest first, from stage 2: adds the
  /// replacing toast unless it is already scheduled or its time is now or earlier, removes
  /// the superseded one, then completes the removal.
  ///
  /// When the OS rejects the replacing toast (ScheduleException), the replacement is aborted
  /// and the next one is resumed; nothing is thrown. Any other failure is not caught and
  /// keeps the pending row.
  void _resumePending() {
    final now = _clock.now();
    for (final PendingRemoval(:queueId, :oldTag, :record)
        in _table.pendingRemovals()) {
      final scheduled = _scheduler.list(kGroup).any((t) => t.tag == record.tag);
      if (!scheduled && !_isDue(record, now)) {
        try {
          _scheduler.add(
            tag: record.tag,
            group: kGroup,
            at: record.at,
            title: record.title,
          );
        } on ScheduleException {
          // Refused while resuming (SCH-R-036): restore the superseded row, keep going.
          _table.abortReplacement(queueId);
          continue;
        }
      }
      _scheduler.remove(oldTag, kGroup);
      _table.completeRemoval(queueId);
    }
  }

  /// Cancels the notification of ([batchId], [alarmId]).
  ///
  /// [batchId] and [alarmId] are trimmed, and the trimmed values are used.
  ///
  /// Resumes the pending replacements of the table first, then reads the record again,
  /// because an aborted replacement restores the superseded Tag. It then removes the toast
  /// and the table record. A toast that is already gone is not an error. When the removal
  /// of the toast throws, the record is kept and the error is passed on.
  ///
  /// Throws [UsageException] before any side effect when [batchId] or [alarmId] is empty
  /// after trimming.
  ///
  /// Throws [NotFoundException] when the table has no record for the key, before the
  /// resume (nothing is changed) or after it.
  void cancel({required String batchId, required String alarmId}) {
    batchId = _requireId(batchId, 'batchId');
    alarmId = _requireId(alarmId, 'alarmId');
    MappingRecord find() =>
        _table.get(batchId, alarmId) ??
        (throw NotFoundException('no notification for $batchId/$alarmId'));
    find();
    _resumePending();
    _scheduler.remove(find().tag, kGroup);
    _table.remove(batchId, alarmId);
  }

  /// Returns the merged view of the mapping table and the OS schedule.
  ///
  /// A toast the table does not know at all is an orphan (an earlier add stopped after the
  /// OS registration). A table record without a toast is stale. Superseded toasts that
  /// still await removal are not listed.
  ///
  /// The table records come first, ordered by (batchId, alarmId), then the orphans,
  /// ordered by Tag.
  List<ScheduleEntry> list() {
    final toasts = [..._scheduler.list(kGroup)]
      ..sort((a, b) => a.tag.compareTo(b.tag));
    final records = [..._table.all()]
      ..sort((a, b) {
        final byBatch = a.batchId.compareTo(b.batchId);
        return byBatch != 0 ? byBatch : a.alarmId.compareTo(b.alarmId);
      });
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
  /// After the availability check, the pending replacements of the table are resumed, before
  /// the schedule is listed. That step completes or aborts them, so it changes the table.
  /// A failure of it, other than a rejected replacing toast, is passed on.
  ///
  /// A record whose Tag is already scheduled is reported as already present, whatever its
  /// time, and is not added, so no duplicate is created. A record that is not scheduled and
  /// whose time is now or earlier is reported as skipped past and is not added; this is not
  /// a failure.
  ///
  /// When the OS rejects an addition (ScheduleException), that record is reported as failed
  /// with the reason instead, and the run continues with the remaining records. Any other
  /// error of an addition is not caught. These additions do not change the mapping table.
  ///
  /// [aumid] is trimmed.
  ///
  /// Throws [UsageException] when [aumid] is empty after trimming, has a
  /// disallowed character or is too long (see [requireAumid]), and
  /// [UnavailableException] when notifications cannot be shown; both before any side effect.
  ReRegisterReport reRegisterAll({required String aumid}) {
    final availability = _env.check(requireAumid(aumid));
    if (!availability.ok) throw UnavailableException(availability);
    _resumePending();
    final scheduledTags = {for (final t in _scheduler.list(kGroup)) t.tag};
    final now = _clock.now();
    final records = _table.all();
    bool isScheduled(MappingRecord r) => scheduledTags.contains(r.tag);
    final alreadyPresent = records.where(isScheduled).toList();
    final unscheduled = records.where((r) => !isScheduled(r)).toList();
    final skippedPast = unscheduled.where((r) => _isDue(r, now)).toList();
    final registered = <MappingRecord>[];
    final failed = <({MappingRecord record, String reason})>[];
    for (final r in unscheduled.where((r) => !_isDue(r, now))) {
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
