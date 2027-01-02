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

/// Prefix of every AUMID these tests create. Only such keys are modified.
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

/// Creates the subkey `child` under the test key of [aumid]. [removeTestKey]
/// deletes it with the key.
void createTestSubKey(String aumid) => _runOnTestKey(
  aumid,
  r'$hkcu.CreateSubKey("$baseKey\$env:KALLR_TEST_KEY\child").Close()',
);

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
String _runOnTestKey(String aumid, String script) {
  if (!aumid.startsWith(testAumidPrefix) || aumid.contains(r'\')) {
    throw ArgumentError.value(aumid, 'aumid', 'not a test key');
  }
  return _powershell(script, {'KALLR_TEST_KEY': aumid});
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
