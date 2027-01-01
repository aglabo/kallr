// src: test/registry_helpers.dart
// @(#) : helpers for the real-machine registry tests
//
// Copyright (c) 2026 atsushifx <http://github.com/atsushifx>
//
// Released under the MIT License.
// https://opensource.org/licenses/MIT

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Prefix of every AUMID these tests create; only such keys are modified.
const testAumidPrefix = 'kallr.test.winreg-';

/// Makes the AUMIDs of this run unique.
final _runSuffix = '$pid-${DateTime.now().microsecondsSinceEpoch}';

/// Variables and functions shared by the PowerShell scripts.
const _preamble = r'''
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$hkcu = [Microsoft.Win32.Registry]::CurrentUser
$baseKey = 'Software\Classes\AppUserModelId'

function Open-ForAcl($name) {
  $rights = [System.Security.AccessControl.RegistryRights]'ReadPermissions, ChangePermissions'
  $check = [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree
  $hkcu.OpenSubKey("$baseKey\$name", $check, $rights)
}

# Restores any deny ACL of a test key, then deletes the key.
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
  $hkcu.DeleteSubKey("$baseKey\$name")
}
''';

/// Returns a test AUMID unique to this run; its key is removed when the test
/// ends.
String newTestAumid(String label) {
  final aumid = '$testAumidPrefix$_runSuffix-$label';
  addTearDown(() => removeTestKey(aumid));
  return aumid;
}

/// Restores the ACL of the test key of [aumid] and deletes it, if it exists.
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

/// Returns every key and value under `AppUserModelId`, the base key included,
/// as sorted lines. Reads only.
List<String> snapshotAumidRegistry() => const LineSplitter().convert(
  _powershell(r'''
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
Show-Key $baseKey
'''),
)..sort();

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

/// Runs [script] with `KALLR_TEST_KEY` set to [aumid], after refusing any
/// [aumid] that does not name a test key.
void _runOnTestKey(String aumid, String script) {
  if (!aumid.startsWith(testAumidPrefix) || aumid.contains(r'\')) {
    throw ArgumentError.value(aumid, 'aumid', 'not a test key');
  }
  _powershell(script, {'KALLR_TEST_KEY': aumid});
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
