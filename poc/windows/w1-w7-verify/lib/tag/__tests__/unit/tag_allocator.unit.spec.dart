// src: lib/tag/__tests__/unit/tag_allocator.unit.spec.dart
// @(#) : unit tests for allocateTag
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

// test framework
import 'package:test/test.dart';

// test target
import 'package:w1_w7_verify/errors.dart';
import 'package:w1_w7_verify/tag/providers.dart';
import 'package:w1_w7_verify/tag/tag_allocator.dart';

// internal helpers

/// Valid machine id (8 lowercase hex digits) returned by [_FakeMachineId].
const String _machineId = 'a1b2c3d4';

/// First random part (16 lowercase hex digits) used by the normal cases.
const String _firstRandom = '0123456789abcdef';

/// Second random part, queued so an extra call would not fail by exhaustion.
const String _secondRandom = 'fedcba9876543210';

/// Registration time shared by all cases.
final DateTime _registeredAt = DateTime(2026, 11, 22, 9, 5, 3);

/// The four random parts that are all already taken in the retry-limit cases.
const List<String> _dupRandoms = [
  '0000000000000001',
  '0000000000000002',
  '0000000000000003',
  '0000000000000004',
];

/// Builds a fixture Tag for [random] (registered at [_registeredAt] on [_machineId]).
///
/// Use only for fixtures; expected values stay literal so the format is not reused.
String _tagFor(String random) => '20261122090503-$_machineId-$random';

/// Fake random source that returns queued values in order and counts calls.
class _FakeRandomSource implements RandomSourceProvider {
  /// Creates a source that returns [_values] one by one.
  _FakeRandomSource(Iterable<String> values) : _values = List.of(values);

  final List<String> _values;

  /// Number of times [randomHex64] has been called.
  int callCount = 0;

  /// Returns the next queued value and counts the call.
  @override
  String randomHex64() {
    if (callCount >= _values.length) {
      throw StateError('random queue exhausted after $callCount calls');
    }
    return _values[callCount++];
  }
}

/// Fake machine id provider that always returns a fixed id ([_machineId] by default).
class _FakeMachineId implements MachineIdProvider {
  /// Creates a provider returning [id].
  _FakeMachineId([this.id = _machineId]);

  /// The id returned by [machineId].
  final String id;

  /// Number of times [machineId] has been called.
  int callCount = 0;

  /// Returns the fixed machine id and counts the call.
  @override
  String machineId() {
    callCount++;
    return id;
  }
}

/// Fake machine id provider whose [machineId] always fails with [StorageException].
class _FailingMachineId implements MachineIdProvider {
  @override
  String machineId() => throw const StorageException('cannot open SQLite');
}

/// Fake random source whose [randomHex64] always throws [StateError] and counts calls.
class _ThrowingRandomSource implements RandomSourceProvider {
  /// Creates a source that fails on every call.
  _ThrowingRandomSource();

  /// Number of times [randomHex64] has been called.
  int callCount = 0;

  /// Counts the call, then throws [StateError].
  @override
  String randomHex64() {
    callCount++;
    throw StateError('random source failed');
  }
}

/// Matches an [ArgumentError] thrown by a closure whose `name` is [name].
///
/// Precondition: the actual value is a zero-argument closure.
/// - [name]: the rejected argument name expected in `ArgumentError.name`.
///
/// Returns the matcher.
Matcher _throwsArgumentErrorNamed(String name) =>
    throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name));

/// Invalid random cases: (ID branch, title, queued randoms, existingTags, expected call count).
final List<(String, String, List<String>, Set<String>, int)>
_invalidRandomCases = [
  ('01', '1 回目の乱数が不正なら再生成しない', ['xyz', _secondRandom], const {}, 1),
  (
    '02',
    '重複後の 2 回目の乱数が不正ならそれ以上再生成しない',
    [_dupRandoms.first, 'xyz', _secondRandom],
    {for (final r in _dupRandoms) _tagFor(r)},
    2,
  ),
];

/// Cases where one existing Tag differs from the first Tag in a single part (TAG-R-006):
/// (ID branch, title, the existing Tag).
const List<(String, String, String)> _onePartDifferentCases = [
  ('01', '乱数だけ違う', '20261122090503-a1b2c3d4-fedcba9876543210'),
  ('02', '日時だけ違う', '20260101000000-a1b2c3d4-0123456789abcdef'),
  ('03', 'マシン ID だけ違う', '20261122090503-ffffffff-0123456789abcdef'),
];

/// Calls allocateTag with the defaults shared by most cases.
///
/// Precondition: none; [existingTags] is read-only for allocateTag, so the const default is safe
/// (cases that mutate or inspect the set pass their own mutable set).
/// - [random]: random source (required).
/// - [machineId]: machine id provider; defaults to a fresh [_FakeMachineId].
/// - [existingTags]: Tags already registered; defaults to empty.
/// - [registeredAt]: registration time; defaults to [_registeredAt].
///
/// Returns the allocated Tag. Errors from allocateTag propagate, so error cases wrap the
/// call in a closure. Cases that inspect the machine id provider call allocateTag directly.
String _allocate({
  required RandomSourceProvider random,
  MachineIdProvider? machineId,
  Set<String> existingTags = const {},
  DateTime? registeredAt,
}) => allocateTag(
  random: random,
  machineId: machineId ?? _FakeMachineId(),
  existingTags: existingTags,
  registeredAt: registeredAt ?? _registeredAt,
);

/// Tests for allocateTag.
void main() {
  /// allocateTag contract: the first Tag is adopted when it is free, only the random part
  /// is regenerated on a duplicate, retries are bounded (DuplicateTagException at the limit),
  /// errors from the providers and from generateTag propagate, and existingTags is untouched.
  group('T-WDV-TAL: allocateTag', () {
    group('Given: existingTags が空', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 1 回目の乱数の Tag を返す', () {
          test('[Normal] T-WDV-TAL-01: existingTags が空なら 1 回目の乱数の Tag を返す', () {
            final tag = _allocate(random: _FakeRandomSource([_firstRandom]));
            expect(tag, '20261122090503-a1b2c3d4-0123456789abcdef');
          });

          test('[Normal] T-WDV-TAL-02: 重複がなければ randomHex64 を 1 回だけ呼ぶ', () {
            final random = _FakeRandomSource([_firstRandom, _secondRandom]);
            _allocate(random: random);
            expect(random.callCount, 1);
          });
        });
      });
    });

    /// Duplicate cases: only the random part is regenerated.
    group('Given: 1 回目の Tag が existingTags にある', () {
      final firstTag = _tagFor(_firstRandom);

      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 乱数だけを再生成した Tag を返す', () {
          test(
            '[Normal] T-WDV-TAL-03: 2 回目の乱数の Tag を返し randomHex64 は 2 回だけ呼ぶ',
            () {
              // The third value is spare, so an extra call is counted instead of exhausting the queue.
              final random = _FakeRandomSource([
                _firstRandom,
                _secondRandom,
                '0000000000000001',
              ]);
              final tag = _allocate(random: random, existingTags: {firstTag});
              expect(tag, '20261122090503-a1b2c3d4-$_secondRandom');
              expect(random.callCount, 2);
            },
          );

          test('[Normal] T-WDV-TAL-04: 再生成しても machineId() を呼ぶのは 1 回だけである', () {
            final machineId = _FakeMachineId();
            allocateTag(
              random: _FakeRandomSource([_firstRandom, _secondRandom]),
              machineId: machineId,
              existingTags: {firstTag},
              registeredAt: _registeredAt,
            );
            expect(machineId.callCount, 1);
          });
        });
      });
    });

    /// Side-effect cases: existingTags is read-only for allocateTag.
    group('Given: 別の Tag を持つ existingTags', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - existingTags を変更しない', () {
          test('[Normal] T-WDV-TAL-05: 呼び出し後も existingTags の内容が変わらない', () {
            final existing = _tagFor(_secondRandom);
            final existingTags = <String>{existing};
            final tag = _allocate(
              random: _FakeRandomSource([_firstRandom]),
              existingTags: existingTags,
            );
            expect(existingTags, {existing});
            expect(existingTags.contains(tag), isFalse);
          });
        });
      });
    });

    /// Boundary cases: success on the last allowed attempt (the 4th).
    group('Given: 最初の 3 回分の Tag が existingTags にある', () {
      final randoms = [..._dupRandoms, '0000000000000005'];
      final existingTags = {for (final r in randoms.take(3)) _tagFor(r)};

      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 4 回目の Tag を返す', () {
          test('[Edge] T-WDV-TAL-06: 最初の 3 回が重複し 4 回目で空きなら 4 回目の Tag を返す', () {
            final tag = _allocate(
              random: _FakeRandomSource(randoms),
              existingTags: existingTags,
            );
            expect(tag, '20261122090503-a1b2c3d4-0000000000000004');
          });

          test(
            '[Edge] T-WDV-TAL-07: 3 回目の再生成で成功したときの randomHex64 の呼び出しは 4 回である',
            () {
              final random = _FakeRandomSource(randoms);
              _allocate(random: random, existingTags: existingTags);
              expect(random.callCount, 4);
            },
          );
        });
      });
    });

    /// Edge cases: a Tag differing from the first one in only one part is not a duplicate.
    /// Kills comparisons that leave out the random part, the registration time or the machine id.
    group('Given: 1 要素だけ違う Tag が existingTags にある', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 重複とみなさず 1 回目の Tag を返す', () {
          for (final (branch, title, existing) in _onePartDifferentCases) {
            test('[Edge] T-WDV-TAL-08-$branch: $title 既存の Tag は重複とみなさない '
                '($existing -> 20261122090503-a1b2c3d4-$_firstRandom)', () {
              final random = _FakeRandomSource([_firstRandom, _secondRandom]);
              final tag = _allocate(random: random, existingTags: {existing});
              expect(tag, '20261122090503-a1b2c3d4-$_firstRandom');
              expect(random.callCount, 1);
            });
          }
        });
      });
    });

    /// Edge case: allocateTag does not limit the size of existingTags.
    group('Given: 4096 件の existingTags', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 件数を制限せず 1 回目の Tag を返す', () {
          test(
            '[Edge] T-WDV-TAL-09: existingTags が 4096 件でも重複しなければ 1 回目の Tag を返す',
            () {
              final existingTags = <String>{
                for (var i = 0; i < 4096; i++)
                  _tagFor(i.toRadixString(16).padLeft(16, '0')),
              };
              final random = _FakeRandomSource([_firstRandom]);

              final tag = _allocate(random: random, existingTags: existingTags);

              expect(tag, '20261122090503-a1b2c3d4-$_firstRandom');
              expect(random.callCount, 1);
            },
          );
        });
      });
    });

    /// Retry limit: every attempt is a duplicate.
    group('Given: 4 回分の Tag がすべて existingTags にある', () {
      final existingTags = {for (final r in _dupRandoms) _tagFor(r)};

      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - DuplicateTagException を投げる', () {
          test('[Error] T-WDV-TAL-10: 4 回とも重複したら DuplicateTagException を attempts: 4 で投げる', () {
            expect(
              () => allocateTag(
                random: _FakeRandomSource(_dupRandoms),
                machineId: _FakeMachineId(),
                existingTags: existingTags,
                registeredAt: _registeredAt,
              ),
              throwsA(
                isA<DuplicateTagException>().having(
                  (e) => e.attempts,
                  'attempts',
                  4,
                ),
              ),
            );
          });

          test('[Error] T-WDV-TAL-11: 上限に達したら 5 回目の乱数を取得しない', () {
            final random = _FakeRandomSource([
              ..._dupRandoms,
              '0000000000000005',
              '0000000000000006',
            ]);
            expect(
              () => allocateTag(
                random: random,
                machineId: _FakeMachineId(),
                existingTags: existingTags,
                registeredAt: _registeredAt,
              ),
              throwsA(
                isA<DuplicateTagException>().having(
                  (e) => e.attempts,
                  'attempts',
                  4,
                ),
              ),
            );
            expect(random.callCount, 4);
          });
        });
      });
    });

    group('Given: 不正な乱数を返す乱数源', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - random の ArgumentError を投げる', () {
          for (final (branch, title, randoms, existingTags, calls)
              in _invalidRandomCases) {
            test('[Error] T-WDV-TAL-12-$branch: $title '
                '($randoms -> ArgumentError random, calls: $calls)', () {
              final random = _FakeRandomSource(randoms);
              expect(
                () => _allocate(random: random, existingTags: existingTags),
                _throwsArgumentErrorNamed('random'),
              );
              expect(random.callCount, calls);
            });
          }
        });
      });
    });

    group('Given: 失敗する、または不正な値を返すマシン ID の提供元', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 例外をそのまま伝える', () {
          test('[Error] T-WDV-TAL-13: machineId() が StorageException を投げたらそのまま伝え、乱数を取得しない', () {
            final random = _FakeRandomSource([_firstRandom]);
            expect(
              () => _allocate(random: random, machineId: _FailingMachineId()),
              throwsA(
                isA<StorageException>().having(
                  (e) => e.message,
                  'message',
                  'cannot open SQLite',
                ),
              ),
            );
            expect(random.callCount, 0);
          });

          test('[Error] T-WDV-TAL-14: machineId() が ZZZZZZZZ を返したら補正せず ArgumentError を投げ、再生成しない', () {
            final random = _FakeRandomSource([_firstRandom, _secondRandom]);
            expect(
              () => _allocate(
                random: random,
                machineId: _FakeMachineId('ZZZZZZZZ'),
              ),
              _throwsArgumentErrorNamed('machineId'),
            );
            expect(random.callCount, 1);
          });
        });
      });
    });

    group('Given: 年が 10000 の登録時刻', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - registeredAt の ArgumentError を伝える', () {
          test(
            '[Error] T-WDV-TAL-15: 年が 10000 なら ArgumentError を投げ、再生成しない',
            () {
              final random = _FakeRandomSource([_firstRandom, _secondRandom]);
              expect(
                () => _allocate(
                  random: random,
                  registeredAt: DateTime(10000, 1, 1),
                ),
                _throwsArgumentErrorNamed('registeredAt'),
              );
              expect(random.callCount, 1);
            },
          );
        });
      });
    });

    group('Given: 例外を投げる乱数源', () {
      group('When: allocateTag を呼ぶ', () {
        group('Then: [N-024-01] - 例外を伝え再試行しない', () {
          test(
            '[Error] T-WDV-TAL-16: randomHex64 が StateError を投げたらそのまま伝え、再試行しない',
            () {
              final random = _ThrowingRandomSource();
              expect(
                () => _allocate(random: random),
                throwsA(
                  isA<StateError>().having(
                    (e) => e.message,
                    'message',
                    'random source failed',
                  ),
                ),
              );
              expect(random.callCount, 1);
            },
          );
        });
      });
    });
  });
}
