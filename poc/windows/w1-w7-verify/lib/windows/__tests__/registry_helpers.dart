// src: lib/windows/__tests__/registry_helpers.dart
// @(#) : helpers for the real-machine registry tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Prefix of every AUMID these tests create. Only such keys are modified,
/// except by the cleanup of [captureAumidCleanup] without a test key.
const testAumidPrefix = 'kallr.test.winreg-';

/// `AppUserModelId` under HKCU, the `$baseKey` of the scripts.
const _baseKeyPath = r'Software\Classes\AppUserModelId';

/// Makes the AUMIDs of this run unique.
final _runSuffix = '$pid-${DateTime.now().microsecondsSinceEpoch}';

/// Variables and functions shared by the PowerShell scripts.
const _preamble =
    r'''
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$hkcu = [Microsoft.Win32.Registry]::CurrentUser
$baseKey = '''
    "'$_baseKeyPath'"
    r'''


function Open-ForAcl($name) {
  $rights = [System.Security.AccessControl.RegistryRights]'ReadPermissions, ChangePermissions'
  $check = [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree
  $hkcu.OpenSubKey("$baseKey\$name", $check, $rights)
}

# Restores any deny ACL of a test key, then deletes the key and its subkeys.
function Remove-TestKey($name) {
  $key = Open-ForAcl $name
  if ($key -eq $null) { return }
  $acl = $key.GetAccessControl('Access')
  $sidType = [System.Security.Principal.SecurityIdentifier]
  $denied = @($acl.GetAccessRules($true, $false, $sidType) |
    Where-Object { $_.AccessControlType -eq 'Deny' })
  foreach ($rule in $denied) { $acl.RemoveAccessRuleSpecific($rule) }
  if ($denied.Count -gt 0) { $key.SetAccessControl($acl) }
  $key.Close()
  $key = $hkcu.OpenSubKey("$baseKey\$name")
  $children = $key.GetSubKeyNames()
  $key.Close()
  foreach ($child in $children) { Remove-TestKey "$name\$child" }
  $hkcu.DeleteSubKey("$baseKey\$name")
}

# The key the test names by KALLR_TEST_KEY, or AppUserModelId without one.
$rootKey = $baseKey
if ($env:KALLR_TEST_KEY) { $rootKey = "$baseKey\$env:KALLR_TEST_KEY" }
''';

/// Returns a test AUMID unique to this run; its key is removed when the test
/// ends.
String newTestAumid(String label) {
  final aumid = '$testAumidPrefix$_runSuffix-$label';
  addTearDown(() => removeTestKey(aumid));
  return aumid;
}

/// Restores the ACL of the test key of [aumid] and deletes it with its
/// subkeys, if it exists.
void removeTestKey(String aumid) =>
    _runOnTestKey(aumid, r'Remove-TestKey $env:KALLR_TEST_KEY');

/// Denies [right] (a `RegistryRights` name) on the test key of [aumid] to the
/// current user. [removeTestKey] restores the ACL.
void denyOnTestKey(String aumid, String right) => _runOnTestKey(aumid, '''
\$key = Open-ForAcl \$env:KALLR_TEST_KEY
\$acl = \$key.GetAccessControl('Access')
\$user = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
\$rule = New-Object System.Security.AccessControl.RegistryAccessRule(\$user, '$right', 'Deny')
\$acl.AddAccessRule(\$rule)
\$key.SetAccessControl(\$acl)
\$key.Close()
''');

/// Creates the test key of [aumid] without any value.
void createEmptyTestKey(String aumid) => _runOnTestKey(
  aumid,
  r'$hkcu.CreateSubKey("$baseKey\$env:KALLR_TEST_KEY").Close()',
);

/// Creates the subkey [path] of the test key of [aumid], without any value.
/// Unlike the `child` of [setTestValue], [path] may name a deeper key with `\`.
void createTestSubKey(String aumid, String path) => _runOnTestKey(
  aumid,
  r'$hkcu.CreateSubKey("$rootKey\$env:KALLR_TEST_CHILD").Close()',
  {'KALLR_TEST_CHILD': path},
);

/// Writes the string value [name] = [data] to the test key of [aumid], or to
/// its subkey [child], creating the key as needed.
void setTestValue(String aumid, String name, String data, {String? child}) {
  if (child != null && child.contains(r'\')) {
    throw ArgumentError.value(child, 'child', 'not a subkey name');
  }
  _runOnTestKey(
    aumid,
    r'''
$path = $rootKey
if ($env:KALLR_TEST_CHILD) { $path = "$rootKey\$env:KALLR_TEST_CHILD" }
$key = $hkcu.CreateSubKey($path)
$key.SetValue($env:KALLR_TEST_NAME, $env:KALLR_TEST_DATA)
$key.Close()
''',
    {
      'KALLR_TEST_CHILD': child ?? '',
      'KALLR_TEST_NAME': name,
      'KALLR_TEST_DATA': data,
    },
  );
}

/// Returns every key and value under `AppUserModelId`, or under the test key
/// [testKey], that key included, as sorted lines. Reads only.
List<String> snapshotAumidRegistry([String? testKey]) =>
    _sortedLines(_runOnRoot(testKey, '$_showKey\nShow-Key \$rootKey'));

/// Returns the lines of [snapshotAumidRegistry] for the key [name] under
/// `AppUserModelId`, or none when it does not exist. Unlike there, [name] need
/// not name a test key. Reads only.
List<String> snapshotAumidKey(String name) => _sortedLines(
  _powershell(
    '$_showKey\nif (\$hkcu.OpenSubKey(\$rootKey) -ne \$null) '
    '{ Show-Key \$rootKey }',
    {'KALLR_TEST_KEY': name},
  ),
);

/// Defines `Show-Key`, which prints a key, its values and its subkeys.
const _showKey = r'''
function Show-Key($path) {
  $key = $hkcu.OpenSubKey($path)
  "key $path"
  foreach ($name in $key.GetValueNames()) {
    $value = $key.GetValue($name, $null, 'DoNotExpandEnvironmentNames')
    "value $path [$name] $($key.GetValueKind($name)) = $($value -join ',')"
  }
  foreach ($child in $key.GetSubKeyNames()) { Show-Key "$path\$child" }
  $key.Close()
}
''';

/// Splits the output of a script into sorted lines.
List<String> _sortedLines(String output) =>
    const LineSplitter().convert(output)..sort();

/// Records the keys and values under `AppUserModelId`, or under the test key
/// [testKey], now and returns a cleanup that removes what `register('   ', ...)`
/// may have written since. With that key as the base, it removes only:
///
/// - the `DisplayName` value of the base key itself
/// - the `DisplayName` value of the key `'   '` directly under the base key
/// - that `'   '` key, if it then has no value (the default value included) and
///   no subkey
///
/// Each only when absent at the time of this call, ignoring letter case. Other
/// additions are kept, as is a `'   '` key that holds any. What existed before
/// is neither changed nor restored, and the base key is never deleted.
void Function() captureAumidCleanup([String? testKey]) {
  final before = _listEntries(testKey).map(_ignoringCase).toSet();
  final root = testKey == null ? _baseKeyPath : '$_baseKeyPath\\$testKey';
  return () {
    final added = [
      for (final entry in _listEntries(testKey))
        if (!before.contains(_ignoringCase(entry)) &&
            _canRegisterWrite(entry, root))
          entry,
    ];
    if (added.isEmpty) return;
    _powershell(
      r'''
$added = ConvertFrom-Json $env:KALLR_TEST_ADDED
foreach ($entry in $added) {
  if ($entry.Count -ne 2) { continue }
  $key = $hkcu.OpenSubKey($entry[0], $true)
  if ($key -eq $null) { continue }
  $key.DeleteValue($entry[1], $false)
  $key.Close()
}
$added | Where-Object { $_.Count -eq 1 -and $_[0] -ne $baseKey } |
  ForEach-Object {
    $key = $hkcu.OpenSubKey($_[0])
    if ($key -eq $null) { return }
    $isEmpty = $key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0
    $key.Close()
    if ($isEmpty) { $hkcu.DeleteSubKey($_[0], $false) }
  }
''',
      {
        'KALLR_TEST_ADDED': jsonEncode([
          for (final (path, name) in added) [path, ?name],
        ]),
      },
    );
  };
}

/// Whether `register('   ', ...)` can write [entry] under the base key [root]:
/// the key `'   '`, or the `DisplayName` value of [root] or of that key. The
/// value name matches ignoring letter case, as in the registry.
bool _canRegisterWrite((String path, String? name) entry, String root) {
  final blank = '$root\\   ';
  return switch (entry) {
    (final path, null) => path == blank,
    (final path, final String name) when name.toLowerCase() == 'displayname' =>
      path == root || path == blank,
    _ => false,
  };
}

/// Returns [entry] in lower case, as the registry ignores the case of names.
(String, String?) _ignoringCase((String path, String? name) entry) =>
    (entry.$1.toLowerCase(), entry.$2?.toLowerCase());

/// Lists every key (`name` is null) and value under `AppUserModelId`, or under
/// the test key [testKey], that key included. Reads only.
List<(String path, String? name)> _listEntries(String? testKey) {
  final lines = const LineSplitter().convert(
    _runOnRoot(testKey, r'''
function Show-Entry($path) {
  $key = $hkcu.OpenSubKey($path)
  if ($key -eq $null) { return }
  ConvertTo-Json -Compress @($path)
  foreach ($name in $key.GetValueNames()) {
    ConvertTo-Json -Compress @($path, $name)
  }
  foreach ($child in $key.GetSubKeyNames()) { Show-Entry "$path\$child" }
  $key.Close()
}
Show-Entry $rootKey
'''),
  );
  return [
    for (final line in lines)
      if (jsonDecode(line) case [final String path, ...final rest])
        (path, rest.isEmpty ? null : rest.single as String),
  ];
}

/// Removes the test keys left by earlier runs.
void sweepStaleTestKeys() => _powershell(
  r'''
$base = $hkcu.OpenSubKey($baseKey)
if ($base -ne $null) {
  $base.GetSubKeyNames() |
    Where-Object { $_.StartsWith($env:KALLR_TEST_PREFIX, [StringComparison]::Ordinal) } |
    ForEach-Object { Remove-TestKey $_ }
}
''',
  {'KALLR_TEST_PREFIX': testAumidPrefix},
);

/// Runs [script] on the test key [testKey], or on `AppUserModelId` when null.
String _runOnRoot(String? testKey, String script) =>
    testKey == null ? _powershell(script) : _runOnTestKey(testKey, script);

/// Runs [script] with `KALLR_TEST_KEY` set to [aumid], after refusing any
/// [aumid] that does not name a test key.
String _runOnTestKey(
  String aumid,
  String script, [
  Map<String, String> environment = const {},
]) {
  if (!aumid.startsWith(testAumidPrefix) || aumid.contains(r'\')) {
    throw ArgumentError.value(aumid, 'aumid', 'not a test key');
  }
  return _powershell(script, {...environment, 'KALLR_TEST_KEY': aumid});
}

/// Runs [script] in Windows PowerShell and returns its standard output.
String _powershell(
  String script, [
  Map<String, String> environment = const {},
]) {
  final utf16 = [
    for (final unit in '$_preamble\n$script'.codeUnits) ...[
      unit & 0xff,
      unit >> 8,
    ],
  ];
  final result = Process.runSync(
    'powershell',
    ['-NoProfile', '-NonInteractive', '-EncodedCommand', base64.encode(utf16)],
    environment: environment,
    stdoutEncoding: utf8,
    stderrEncoding: systemEncoding,
  );
  if (result.exitCode != 0) {
    throw StateError('PowerShell failed: ${result.stderr}');
  }
  return result.stdout as String;
}
