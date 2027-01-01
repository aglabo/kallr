// src: lib/environment/require_aumid.dart
// @(#) : requireAumid
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';
import '../ids.dart';

/// Any character an AUMID must not contain.
final _disallowedCharacter = RegExp(r'[^A-Za-z0-9_.-]');

/// Returns the normalized [aumid].
///
/// Throws [UsageException] when it is empty, or when it contains a character
/// other than `A-Z`, `a-z`, `0-9`, `_`, `.` and `-`.
String requireAumid(String aumid) {
  final id = normalizeId(aumid);
  if (id.isEmpty) {
    throw const UsageException('AUMID must not be empty');
  }
  if (_disallowedCharacter.hasMatch(id)) {
    throw UsageException('AUMID may contain only A-Z a-z 0-9 _ . -: $id');
  }
  return id;
}
