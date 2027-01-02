// src: lib/environment/require_aumid.dart
// @(#) : requireAumid
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';
import '../ids.dart';

/// The longest AUMID Windows allows ("Application User Model IDs", Microsoft).
const _maxLength = 128;

/// Any character an AUMID must not contain.
final _disallowedCharacter = RegExp(r'[^A-Za-z0-9_.-]');

/// Returns the normalized [aumid].
///
/// Throws [UsageException] for the first of these that applies to the
/// normalized value:
///
/// 1. it is empty
/// 2. it contains a character other than `A-Z`, `a-z`, `0-9`, `_`, `.` and `-`
/// 3. it is longer than 128 characters
String requireAumid(String aumid) {
  final id = normalizeId(aumid);
  if (id.isEmpty) {
    throw const UsageException('AUMID must not be empty');
  }
  if (_disallowedCharacter.hasMatch(id)) {
    throw UsageException('AUMID may contain only A-Z a-z 0-9 _ . -: $id');
  }
  if (id.length > _maxLength) {
    throw UsageException(
      'AUMID must be at most $_maxLength characters: ${id.length}',
    );
  }
  return id;
}
