// src: lib/cli/format.dart
// @(#) : output formats of the PoC CLI
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../environment/notification_environment.dart';
import '../environment/w5_check.dart';
import '../models.dart';

/// Field written when there is no value for it.
const _noValue = '-';

/// Field written when the check stopped before reading its value.
const _notEvaluated = '(not evaluated)';

/// A character that would split an output line or one of its fields.
final _separator = RegExp(r'[\t\r\n]');

/// Formats [entry] as one `list` line, without the newline: batchId, alarmId,
/// Tag, notification time, title and state, separated by tabs.
///
/// An entry without a table record (orphan) has `-` for batchId, alarmId and
/// title. The Tag is that of the record, and the notification time that of the
/// scheduled toast; each is taken from the other side when one side is missing.
///
/// Each tab, CR and LF in batchId, alarmId, Tag or title is written as one
/// space, so that the line stays one line of 6 fields. [entry] itself is not
/// changed.
String formatListLine(ScheduleEntry entry) {
  final ScheduleEntry(:record, :toast, :state) = entry;
  return [
    _listField(record?.batchId),
    _listField(record?.alarmId),
    _listField(record?.tag ?? toast!.tag),
    _formatLocalTime(toast?.at ?? record!.at),
    _listField(record?.title),
    state.name,
  ].join('\t');
}

/// Returns [value] as one value of an output line: every [_separator]
/// replaced by a space, or [_noValue] when [value] is null.
String _listField(String? value) =>
    value?.replaceAll(_separator, ' ') ?? _noValue;

/// Formats [availability] as the lines of `show`, without the final newline:
/// registered, displayNameSet, setting, ok and reason, one `name: value` line
/// each.
///
/// A null setting is `(not evaluated)` and a null reason is `-`.
String formatAvailability(Availability availability) {
  final Availability(:registered, :displayNameSet, :setting, :ok, :reason) =
      availability;
  return [
    'registered: $registered',
    'displayNameSet: $displayNameSet',
    'setting: ${setting?.name ?? _notEvaluated}',
    'ok: $ok',
    'reason: ${reason ?? _noValue}',
  ].join('\n');
}

/// Formats [report] as the lines of `re-register-all`, without the final
/// newline: the counts of registered, failed, skippedPast and alreadyPresent,
/// one `name: n` line each, then one line for each record of those lists, in
/// the same order.
///
/// A record line is batchId, alarmId and Tag, separated by tabs; that of a
/// failed record has the reason as a 4th field. Each tab, CR and LF in batchId,
/// alarmId, Tag or the reason is written as one space. [report] itself is not
/// changed.
String formatReRegisterReport(ReRegisterReport report) {
  final ReRegisterReport(:registered, :failed, :skippedPast, :alreadyPresent) =
      report;
  return [
    'registered: ${registered.length}',
    'failed: ${failed.length}',
    'skippedPast: ${skippedPast.length}',
    'alreadyPresent: ${alreadyPresent.length}',
    ...registered.map(_formatRecord),
    ...failed.map((f) => '${_formatRecord(f.record)}\t${_listField(f.reason)}'),
    ...skippedPast.map(_formatRecord),
    ...alreadyPresent.map(_formatRecord),
  ].join('\n');
}

/// Formats [record] as one record line of [formatReRegisterReport].
String _formatRecord(MappingRecord record) => [
  _listField(record.batchId),
  _listField(record.alarmId),
  _listField(record.tag),
].join('\t');

/// Formats [report] as the lines of `w5-check`, without the final newline: one
/// `field: status (recorded=..., observed=...)` line for each of
/// [W5Report.fields], in that order.
///
/// The status is written as [_w5StatusText] does, and a null recorded or
/// observed value is `-`. Each tab, CR and LF in a recorded or observed value
/// is written as one space. [report] itself is not changed.
String formatW5Report(W5Report report) =>
    report.fields.map(_formatW5Field).join('\n');

/// Formats [result] as one line of [formatW5Report].
String _formatW5Field(W5FieldResult result) {
  final W5FieldResult(:field, :status, :recorded, :observed) = result;
  return '$field: ${_w5StatusText(status)} '
      '(recorded=${_listField(recorded)}, observed=${_listField(observed)})';
}

/// Returns [status] as `w5-check` writes it: `not checked` for `notChecked`,
/// otherwise the name of the value.
String _w5StatusText(W5FieldStatus status) => switch (status) {
  W5FieldStatus.notChecked => 'not checked',
  _ => status.name,
};

/// Formats [at] as an ISO 8601 local date-time followed by the local offset of
/// that time (`+hh:mm` or `-hh:mm`, `+00:00` rather than `Z` for zero).
String _formatLocalTime(DateTime at) {
  final local = at.toLocal();
  final offset = local.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  final minutes = offset.inMinutes.abs();
  final hhmm = '${_pad2(minutes ~/ 60)}:${_pad2(minutes % 60)}';
  return '${local.toIso8601String()}$sign$hhmm';
}

/// [value] as at least two digits.
String _pad2(int value) => value.toString().padLeft(2, '0');
