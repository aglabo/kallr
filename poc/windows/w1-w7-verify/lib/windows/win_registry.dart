// src: lib/windows/win_registry.dart
// @(#) : AumidRegistry over the Windows registry (advapi32)
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'dart:ffi';

import 'package:ffi/ffi.dart';

import '../environment/aumid_registry.dart';
import '../errors.dart';

const _hkeyCurrentUser = -0x7fffffff; // (LONG)0x80000001, sign-extended
const _keyQueryValue = 0x0001;
const _keySetValue = 0x0002;
const _regSz = 1;
const _errorSuccess = 0;
const _errorFileNotFound = 2;

const _baseKey = r'Software\Classes\AppUserModelId';
const _valueName = 'DisplayName';

final _advapi32 = DynamicLibrary.open('advapi32.dll');

final _regOpenKeyEx = _advapi32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Utf16>, Uint32, Uint32, Pointer<IntPtr>),
      int Function(int, Pointer<Utf16>, int, int, Pointer<IntPtr>)
    >('RegOpenKeyExW');

final _regCreateKeyEx = _advapi32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Utf16>,
        Uint32,
        Pointer<Utf16>,
        Uint32,
        Uint32,
        Pointer<Void>,
        Pointer<IntPtr>,
        Pointer<Uint32>,
      ),
      int Function(
        int,
        Pointer<Utf16>,
        int,
        Pointer<Utf16>,
        int,
        int,
        Pointer<Void>,
        Pointer<IntPtr>,
        Pointer<Uint32>,
      )
    >('RegCreateKeyExW');

final _regQueryValueEx = _advapi32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Utf16>,
        Pointer<Uint32>,
        Pointer<Uint32>,
        Pointer<Uint8>,
        Pointer<Uint32>,
      ),
      int Function(
        int,
        Pointer<Utf16>,
        Pointer<Uint32>,
        Pointer<Uint32>,
        Pointer<Uint8>,
        Pointer<Uint32>,
      )
    >('RegQueryValueExW');

final _regSetValueEx = _advapi32
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Utf16>,
        Uint32,
        Uint32,
        Pointer<Uint8>,
        Uint32,
      ),
      int Function(int, Pointer<Utf16>, int, int, Pointer<Uint8>, int)
    >('RegSetValueExW');

final _regDeleteKey = _advapi32
    .lookupFunction<
      Int32 Function(IntPtr, Pointer<Utf16>),
      int Function(int, Pointer<Utf16>)
    >('RegDeleteKeyW');

final _regCloseKey = _advapi32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('RegCloseKey');

/// [AumidRegistry] stored under `HKCU\Software\Classes\AppUserModelId`.
final class WinRegistry implements AumidRegistry {
  /// Creates the registry accessor.
  const WinRegistry();

  @override
  bool exists(String aumid) =>
      using((arena) => _withKey(arena, aumid, (_) => true) ?? false);

  @override
  String? readDisplayName(String aumid) =>
      using((arena) => _withKey(arena, aumid, (key) => _readValue(arena, key)));

  @override
  void write(String aumid, String displayName) => using((arena) {
    final out = arena<IntPtr>();
    _check(
      'RegCreateKeyExW',
      _regCreateKeyEx(
        _hkeyCurrentUser,
        _subKey(arena, aumid),
        0,
        nullptr,
        0,
        _keySetValue,
        nullptr,
        out,
        nullptr,
      ),
    );
    try {
      _check(
        'RegSetValueExW',
        _regSetValueEx(
          out.value,
          _valueName.toNativeUtf16(allocator: arena),
          0,
          _regSz,
          displayName.toNativeUtf16(allocator: arena).cast(),
          (displayName.length + 1) * 2, // bytes, with the terminating NUL
        ),
      );
    } finally {
      _regCloseKey(out.value);
    }
  });

  @override
  bool delete(String aumid) => using((arena) {
    final status = _regDeleteKey(_hkeyCurrentUser, _subKey(arena, aumid));
    if (status == _errorFileNotFound) return false;
    _check('RegDeleteKeyW', status);
    return true;
  });

  Pointer<Utf16> _subKey(Arena arena, String aumid) =>
      '$_baseKey\\$aumid'.toNativeUtf16(allocator: arena);

  /// Runs [body] on the opened key of [aumid]; null when there is no key.
  T? _withKey<T>(Arena arena, String aumid, T Function(int key) body) {
    final out = arena<IntPtr>();
    final status = _regOpenKeyEx(
      _hkeyCurrentUser,
      _subKey(arena, aumid),
      0,
      _keyQueryValue,
      out,
    );
    if (status == _errorFileNotFound) return null;
    _check('RegOpenKeyExW', status);
    try {
      return body(out.value);
    } finally {
      _regCloseKey(out.value);
    }
  }

  /// Returns the DisplayName of [key]; '' when the value is missing.
  String _readValue(Arena arena, int key) {
    final name = _valueName.toNativeUtf16(allocator: arena);
    final size = arena<Uint32>();
    final status = _regQueryValueEx(key, name, nullptr, nullptr, nullptr, size);
    if (status == _errorFileNotFound) return '';
    _check('RegQueryValueExW', status);

    final data = arena<Uint8>(size.value);
    _check(
      'RegQueryValueExW',
      _regQueryValueEx(key, name, nullptr, nullptr, data, size),
    );
    // The stored value may or may not end with a NUL.
    final text = data.cast<Utf16>().toDartString(length: size.value ~/ 2);
    return text.endsWith('\x00') ? text.substring(0, text.length - 1) : text;
  }

  void _check(String function, int status) {
    if (status != _errorSuccess) {
      throw RegistryException('$function failed', win32Code: status);
    }
  }
}
