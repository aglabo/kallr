// src: lib/environment/__tests__/matchers.dart
// @(#) : matchers shared by the environment tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'package:test/test.dart';

import 'package:w1_w7_verify/errors.dart';

/// Matches a call rejected as a usage error with exactly [message].
Matcher throwsUsage(String message) =>
    throwsA(isA<UsageException>().having((e) => e.message, 'message', message));

/// Matches a call rejected because the AUMID is empty.
final Matcher throwsEmptyAumid = throwsUsage('AUMID must not be empty');

/// Matches a call rejected for the characters of the normalized AUMID [id].
Matcher throwsDisallowedAumid(String id) =>
    throwsUsage('AUMID may contain only A-Z a-z 0-9 _ . -: $id');
