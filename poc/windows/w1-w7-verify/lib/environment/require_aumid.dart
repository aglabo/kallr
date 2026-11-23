// src: lib/environment/require_aumid.dart
// @(#) : requireAumid
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import '../errors.dart';
import '../ids.dart';

/// Returns the normalized [aumid].
///
/// Throws [UsageException] when it is empty.
String requireAumid(String aumid) {
  final id = normalizeId(aumid);
  if (id.isEmpty) {
    throw const UsageException('AUMID must not be empty');
  }
  return id;
}
