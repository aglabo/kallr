#!/usr/bin/env bash
# src: runners/libs/__tests__/unit/get-filelist.unit.spec.sh
# @(#) : unit tests of the file list library
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

# shellcheck shell=bash

# Responsibility of get_filelist(): list the files under a root that match a glob,
# narrowed by keep filters and `!` exclusion filters
Describe "T-WDV-GFL: get_filelist()"
  # --- test target ---
  Include "${SHELLSPEC_PROJECT_ROOT}/runners/libs/get-filelist.lib.sh"

  # --- internal helpers ---
  # functions

  #
  # @description Make the temporary search root. Used by every case
  # @noargs
  #
  _setup() {
    _ROOT=$(mktemp -d "${TMPDIR:-/tmp}/get-filelist.XXXXXX")
  }

  #
  # @description Remove the temporary search root. Used by every case
  # @noargs
  #
  _cleanup() {
    rm -rf "$_ROOT"
  }

  #
  # @description Create empty files under the search root. Used by every case
  # @arg $@ File paths relative to the search root
  #
  _make_files() {
    local file
    for file in "$@"; do
      mkdir -p "$(dirname "${_ROOT}/${file}")"
      : > "${_ROOT}/${file}"
    done
  }

  #
  # @description Run get_filelist and sort its output, because the order of rg is not fixed.
  #              Used by the cases with more than one line of output
  # @arg $@ Arguments of get_filelist
  # @stdout Sorted file list
  # @exitcode Exit code of get_filelist
  #
  _sorted_filelist() {
    local out rc=0
    out=$(get_filelist "$@") || rc=$?
    if [[ -n $out ]]; then
      LC_ALL=C sort <<< "$out"
    fi
    return "$rc"
  }

  BeforeEach '_setup'
  AfterEach '_cleanup'

  # --- test body ---
  Describe "Given: specs in two directories"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/x.spec.sh b/y.spec.sh"

    Describe "When: one directory is excluded"
      Describe "Then: [T-01-01] - the files under it are removed"
        It "[Normal] T-WDV-GFL-01: lists only the files outside the excluded directory"
          When call get_filelist "$_ROOT" "*.spec.sh" '!b/'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End

    Describe "When: the exclusion holds a wildcard"
      Describe "Then: [T-01-01] - the wildcard is read as a glob"
        It "[Normal] T-WDV-GFL-04: removes the files matching the wildcard exclusion"
          When call get_filelist "$_ROOT" "*.spec.sh" '!b*.sh'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End

    Describe "When: the exclusion matches every spec"
      Describe "Then: [T-01-03] - the list is empty"
        It "[Edge] T-WDV-GFL-06: succeeds with no output"
          When call get_filelist "$_ROOT" "*.spec.sh" '!spec'
          The status should equal 0
          The output should equal ""
        End
      End
    End

    Describe "When: the exclusion matches no spec"
      Describe "Then: [T-01-03] - every spec remains"
        It "[Edge] T-WDV-GFL-07: lists all the specs"
          When call _sorted_filelist "$_ROOT" "*.spec.sh" '!nomatch/'
          The status should equal 0
          The line 1 of output should equal "./a/x.spec.sh"
          The line 2 of output should equal "./b/y.spec.sh"
          The lines of output should equal 2
        End
      End
    End

    Describe "When: the exclusion starts with ./"
      Describe "Then: [T-01-03] - the ./ is not part of the pattern"
        It "[Edge] T-WDV-GFL-09: removes the files under the directory"
          When call get_filelist "$_ROOT" "*.spec.sh" '!./b/'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End

    Describe "When: one exclusion matches every spec"
      Describe "Then: [T-01-01] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GFL-24: succeeds with empty stdout and stderr"
          When call get_filelist "$_ROOT" "*.spec.sh" '!spec'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End

    Describe "When: two exclusions together match every spec"
      Describe "Then: [T-01-01] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GFL-25: succeeds with empty stdout and stderr"
          When call get_filelist "$_ROOT" "*.spec.sh" '!a/' '!b/'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End

    Describe "When: a keep filter follows the exclusion that matched every spec"
      Describe "Then: [T-01-01] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GFL-26: succeeds with empty stdout and stderr"
          When call get_filelist "$_ROOT" "*.spec.sh" '!spec' 'a/'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End

    Describe "When: another exclusion follows the exclusion that matched every spec"
      Describe "Then: [T-01-01] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GFL-27: succeeds with empty stdout and stderr"
          When call get_filelist "$_ROOT" "*.spec.sh" '!spec' '!a/'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: specs in two directories with two names in one of them"
    Describe "When: a keep filter and an exclusion are given"
      Describe "Then: [T-01-01] - only the files passing both remain"
        It "[Normal] T-WDV-GFL-02: ANDs the exclusion with the keep filter"
          _make_files a/x.spec.sh a/z.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" 'a/' '!z'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs in three directories"
    Describe "When: two directories are excluded"
      Describe "Then: [T-01-01] - every exclusion applies"
        It "[Normal] T-WDV-GFL-03: removes the files of both excluded directories"
          _make_files a/x.spec.sh b/y.spec.sh c/w.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!b/' '!c/'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End

    Describe "When: the exclusion is a regex without * or ?"
      Describe "Then: [T-01-02] - the regex is used as is"
        It "[Edge] T-WDV-GFL-18: removes the files of both alternatives"
          _make_files a/x.spec.sh b/y.spec.sh c/z.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!/(a|b)/'
          The status should equal 0
          The output should equal "./c/z.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs and an exclusion that is not a valid regex"
    Describe "When: get_filelist is called"
      Describe "Then: [T-01-02] - the rg failure is reported"
        It "[Error] T-WDV-GFL-05: fails with the status of rg and lists nothing"
          _make_files a/x.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!['
          The status should equal 2
          The output should equal ""
          The stderr should include "Error: rg filter"
        End
      End
    End
  End

  Describe "Given: a directory whose name holds a !"
    Describe "When: a filter holds a ! after its first character"
      Describe "Then: [T-01-03] - the ! is literal"
        It "[Edge] T-WDV-GFL-08: keeps the files matching the filter"
          _make_files 'a!b/x.spec.sh' c/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" 'a!b'
          The status should equal 0
          The output should equal "./a!b/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs, one of them under node_modules"
    Describe "When: an exclusion is given"
      Describe "Then: [T-01-03] - node_modules stays excluded"
        It "[Edge] T-WDV-GFL-10: lists no spec under node_modules"
          _make_files a/x.spec.sh b/y.spec.sh node_modules/m/n.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!b/'
          The status should equal 0
          The output should equal "./a/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: a spec inside dir and a spec outside it"
    Describe "When: the exclusion is a glob"
      Describe "Then: [T-01-01] - it matches like a keep filter and removes"
        It "[Normal] T-WDV-GFL-11: removes the files matching the glob exclusion"
          _make_files dir/a.spec.sh e/b.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!dir/*.spec.sh'
          The status should equal 0
          The output should equal "./e/b.spec.sh"
        End
      End
    End

    Describe "When: the exclusion is spelled the Windows way"
      Describe "Then: [T-01-01] - it removes the same files as dir/*"
        It "[Normal] T-WDV-GFL-14: removes the files under dir"
          _make_files dir/a.spec.sh e/b.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!.\dir\*.spec.sh'
          The status should equal 0
          The output should equal "./e/b.spec.sh"
        End
      End
    End

    Describe "When: a keep filter is spelled the Windows way"
      Describe "Then: [T-01-01] - the keep filter rule is unchanged"
        It "[Normal] T-WDV-GFL-15: lists the files under dir"
          _make_files dir/a.spec.sh e/b.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '.\dir\*.spec.sh'
          The status should equal 0
          The output should equal "./dir/a.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs in dir and in a subdirectory of it"
    Describe "When: the exclusion uses backslashes"
      Describe "Then: [T-01-01] - the backslashes are read as /"
        It "[Normal] T-WDV-GFL-12: removes the files under the subdirectory"
          _make_files dir/sub/a.spec.sh dir/c.spec.sh
          # shellcheck disable=SC1003 # the trailing backslash is the input under test
          When call get_filelist "$_ROOT" "*.spec.sh" '!dir\sub\'
          The status should equal 0
          The output should equal "./dir/c.spec.sh"
          The stderr should equal ""
        End
      End
    End
  End

  Describe "Given: a spec whose name ends with the excluded name"
    Describe "When: the exclusion starts with ./"
      Describe "Then: [T-01-01] - the ./ is dropped and the regex is unanchored"
        It "[Normal] T-WDV-GFL-13: removes a name that holds the pattern"
          _make_files ab.spec.sh c.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!./b.spec.sh'
          The status should equal 0
          The output should equal "./c.spec.sh"
        End
      End
    End
  End

  Describe "Given: a spec nested two directories deep"
    Describe "When: the exclusion holds * before the file name"
      Describe "Then: [T-01-02] - * also matches /"
        It "[Edge] T-WDV-GFL-16: removes the nested file"
          _make_files a/b/c.spec.sh d/e.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!a/*.spec.sh'
          The status should equal 0
          The output should equal "./d/e.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs with one and two character names"
    Describe "When: the exclusion holds ?"
      Describe "Then: [T-01-02] - ? matches one character"
        It "[Edge] T-WDV-GFL-17: removes only the one character name"
          _make_files dir/a.spec.sh dir/ab.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!dir/?.spec.sh'
          The status should equal 0
          The output should equal "./dir/ab.spec.sh"
        End
      End
    End
  End

  Describe "Given: unit and e2e specs in two packages"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/unit/x.spec.sh a/unit/slow.spec.sh a/e2e/y.spec.sh b/unit/z.spec.sh b/e2e/w.spec.sh"

    Describe "When: a keep filter and two exclusions are given"
      Describe "Then: [T-01-01] - all of them are ANDed"
        It "[Normal] T-WDV-GFL-19: lists the spec passing the three filters"
          When call get_filelist "$_ROOT" "*.spec.sh" 'a/' '!e2e/' '!slow'
          The status should equal 0
          The output should equal "./a/unit/x.spec.sh"
        End
      End
    End

    Describe "When: two keep filters and an exclusion are given"
      Describe "Then: [T-01-01] - all of them are ANDed"
        It "[Normal] T-WDV-GFL-20: lists the spec passing the three filters"
          When call get_filelist "$_ROOT" "*.spec.sh" 'a/' 'unit/' '!slow'
          The status should equal 0
          The output should equal "./a/unit/x.spec.sh"
        End
      End
    End

    Describe "When: two exclusions are given without a keep filter"
      Describe "Then: [T-01-01] - all of them are ANDed"
        It "[Normal] T-WDV-GFL-21: lists the specs passing both exclusions"
          When call _sorted_filelist "$_ROOT" "*.spec.sh" '!e2e/' '!slow'
          The status should equal 0
          The line 1 of output should equal "./a/unit/x.spec.sh"
          The line 2 of output should equal "./b/unit/z.spec.sh"
          The lines of output should equal 2
        End
      End
    End

    Describe "When: only keep filters are given"
      Describe "Then: [T-01-02] - the result is as before"
        It "[Normal] T-WDV-GFL-22: lists the specs passing both keep filters"
          When call _sorted_filelist "$_ROOT" "*.spec.sh" 'a/' 'unit/'
          The status should equal 0
          The line 1 of output should equal "./a/unit/slow.spec.sh"
          The line 2 of output should equal "./a/unit/x.spec.sh"
          The lines of output should equal 2
        End
      End
    End

    Describe "When: exclusions come before and between the keep filters"
      Describe "Then: [T-01-03] - the order does not change the result"
        It "[Edge] T-WDV-GFL-23: lists the spec passing the four filters"
          When call get_filelist "$_ROOT" "*.spec.sh" '!slow' 'unit/' '!e2e/' 'a/'
          The status should equal 0
          The output should equal "./a/unit/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: a spec and an exclusion that rg cannot parse"
    Describe "When: get_filelist is called"
      Describe "Then: [T-01-01] - the rg failure is reported"
        It "[Error] T-WDV-GFL-28: fails with the status of rg and lists nothing"
          _make_files a/x.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!('
          The status should equal 2
          The output should equal ""
          The stderr should include "Error: rg filter"
        End
      End
    End
  End

  Describe "Given: an rg that records the MSYS conversion setting of its filter calls"
    # Stub of `rg`: record MSYS2_ARG_CONV_EXCL of every call but the file listing, then run rg
    rg() {
      [[ $1 == --files ]] || printf '%s\n' "${MSYS2_ARG_CONV_EXCL-unset}" >> "${_ROOT}/rg-env.log"
      command rg "$@"
    }

    # The value inherited from the host would hide a missing setting
    BeforeEach 'unset MSYS2_ARG_CONV_EXCL'

    Describe "When: the exclusion starts with /"
      Describe "Then: [T-01-03] - the pattern is not converted to a Windows path"
        It "[Edge] T-WDV-GFL-29: runs the filter with the MSYS path conversion off"
          _make_files a/x.spec.sh b/y.spec.sh c/z.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!/(a|b)/'
          The status should equal 0
          The output should equal "./c/z.spec.sh"
          The contents of file "${_ROOT}/rg-env.log" should equal "*"
        End
      End
    End
  End

  Describe "Given: specs whose names hold the text of an rg option"
    Describe "When: the exclusion starts with -"
      Describe "Then: [T-01-03] - the - is part of the pattern"
        It "[Edge] T-WDV-GFL-30: removes only the names holding the pattern"
          _make_files a-e2e/x.spec.sh b/c2e.spec.sh d/y.spec.sh
          When call _sorted_filelist "$_ROOT" "*.spec.sh" '!-e2e'
          The status should equal 0
          The line 1 of output should equal "./b/c2e.spec.sh"
          The line 2 of output should equal "./d/y.spec.sh"
          The lines of output should equal 2
        End
      End
    End
  End

  Describe "Given: an exclusion filter without a pattern"
    Describe "When: the filter is a bare !"
      Describe "Then: [T-01-03] - the filter is rejected"
        It "[Error] T-WDV-GFL-31: fails with status 2 and names the filter"
          _make_files a/x.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !"
        End
      End
    End

    Describe "When: the filter is !./"
      Describe "Then: [T-01-03] - the filter is rejected"
        It "[Error] T-WDV-GFL-32: fails like a bare ! does"
          _make_files a/x.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!./'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !./"
        End
      End
    End

    Describe "When: an earlier exclusion has emptied the list"
      Describe "Then: [T-01-03] - the filter is rejected"
        It "[Error] T-WDV-GFL-33: fails although no file is left to filter"
          _make_files a/x.spec.sh b/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!spec' '!'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !"
        End
      End
    End

    Describe "When: the search matches nothing"
      Describe "Then: [T-01-03] - the filter is rejected"
        It "[Error] T-WDV-GFL-34: fails although the list was never filled"
          _make_files a/x.txt
          When call get_filelist "$_ROOT" "*.spec.sh" '!'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !"
        End
      End
    End
  End
End
