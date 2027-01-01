#!/usr/bin/env bash
# src: runners/libs/__tests__/unit/get-filelist-gitbash.unit.spec.sh
# @(#) : Git Bash only unit tests of the file list library
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

# shellcheck shell=bash

# --- test target ---
Include "${SHELLSPEC_PROJECT_ROOT}/runners/libs/get-filelist.lib.sh"

# --- helpers ---
Include "${SHELLSPEC_PROJECT_ROOT}/runners/libs/__tests__/helpers/get-filelist.helper.sh"

# --- internal helpers ---
# functions

#
# @description Tell whether the shell is not Git Bash. Used to skip the cases of every group
# @noargs
# @exitcode 0 on a host other than Git Bash (MSYS), 1 on Git Bash
#
_not_git_bash() {
  case "$(uname -s)" in
    MINGW* | MSYS*) return 1 ;;
  esac
}

# Responsibility of get_filelist() in Git Bash: list the paths of the native rg, which separates
# them with \, with / separators
Describe "T-WDV-GFLG: get_filelist() in Git Bash"
  Skip if "the shell is not Git Bash" _not_git_bash
  BeforeEach '_setup'
  AfterEach '_cleanup'
  # A value inherited from the host would hide a missing setting
  BeforeEach 'unset MSYS2_ARG_CONV_EXCL MSYS_NO_PATHCONV'

  # --- test body ---
  Describe "Given: Git Bash, where the native rg separates the paths it lists with \\"
    Describe "When: get_filelist finds a nested file by a glob"
      Describe "Then: [T-01-01] - the path is listed with / separators"
        It "[Normal] T-WDV-GFLG-01: lists the nested file with / separators"
          _make_files a/b/x.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh"
          The status should equal 0
          The output should equal "./a/b/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: Git Bash, which rewrites a / argument of a native command into a Windows path"
    Describe "When: the exclusion starts with /"
      Describe "Then: [T-01-01] - rg receives the exclusion as is"
        It "[Edge] T-WDV-GFLG-02: removes only the files under the excluded directory"
          _make_files a/x.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!/a/'
          The status should equal 0
          The output should equal "./b/y.spec.sh"
          The stderr should equal ""
        End
      End
    End
  End
End

# Responsibility of get_dirlist() in Git Bash: list the directories with / separators,
# although MSYS rewrites a / argument of a native command
Describe "T-WDV-GDLG: get_dirlist() in Git Bash"
  Skip if "the shell is not Git Bash" _not_git_bash
  BeforeEach '_setup'
  AfterEach '_cleanup'
  # A value inherited from the host would hide a missing setting
  BeforeEach 'unset MSYS2_ARG_CONV_EXCL MSYS_NO_PATHCONV'

  # --- test body ---
  Describe "Given: Git Bash, which rewrites a / argument of a native command into a Windows path"
    Describe "When: get_dirlist lists with / as the path separator"
      Describe "Then: [T-01-01] - rg receives the / as is"
        It "[Edge] T-WDV-GDLG-01: lists the directory with / separators"
          _make_files a/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
          The stderr should equal ""
        End
      End
    End
  End
End
