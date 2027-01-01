#!/usr/bin/env bash
# src: runners/libs/__tests__/unit/get-filelist.unit.spec.sh
# @(#) : unit tests of the file list library
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

# shellcheck shell=bash

# --- test target ---
Include "${SHELLSPEC_PROJECT_ROOT}/runners/libs/get-filelist.lib.sh"

# --- internal helpers ---
# constants
# Line break, for the expected multi-line output of get_dirlist
_NL=$'\n'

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
# @description Make the search root a git repository with a .gitignore, which rg applies
#              only inside one. Used by the get_dirlist cases with ignored files
# @arg $1 string The .gitignore pattern
#
_make_gitignore() {
  git init -q "$_ROOT"
  printf '%s\n' "$1" > "${_ROOT}/.gitignore"
}

#
# @description Run get_dirlist in a new shell under `set -euo pipefail`, as a strict caller does
# @arg $@ Arguments of get_dirlist
# @stdout Output of get_dirlist
# @exitcode Exit code of get_dirlist, or of the command that stopped the shell
#
_strict_dirlist() {
  bash -c 'set -euo pipefail; source "$1"; shift; get_dirlist "$@"' _ \
    "${SHELLSPEC_PROJECT_ROOT}/runners/libs/get-filelist.lib.sh" "$@"
}

#
# @description Run a command in the search root with CDPATH exported, naming a decoy
#              directory that holds another "pkg". A cd that used CDPATH would enter the
#              decoy and print its path. Used by the CDPATH cases
# @arg $@ Command and its arguments
# @exitcode Exit code of the command
#
_with_cdpath() {
  (
    cd "$_ROOT" && export CDPATH="${_ROOT}/decoy" && "$@"
  )
}

#
# @description Tell whether the shell is not Git Bash. Used to skip the Git Bash only cases
# @noargs
# @exitcode 0 on a host other than Git Bash (MSYS), 1 on Git Bash
#
_not_git_bash() {
  case "$(uname -s)" in
    MINGW* | MSYS*) return 1 ;;
  esac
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

# Responsibility of get_filelist(): list the files under a root that match a glob,
# narrowed by keep filters and `!` exclusion filters
Describe "T-WDV-GFL: get_filelist()"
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

  Describe "Given: an exported CDPATH naming another directory of the same name as the root"
    Describe "When: get_filelist is called with a relative root"
      Describe "Then: [T-01-03] - the root under the working directory is listed"
        It "[Edge] T-WDV-GFL-35: lists the files of that root only"
          _make_files pkg/x.spec.sh decoy/pkg/y.spec.sh
          When call _with_cdpath get_filelist pkg "*.spec.sh"
          The status should equal 0
          The output should equal "./x.spec.sh"
        End
      End
    End
  End

  Describe "Given: a spec under a directory written in [ ] and specs outside it"
    # Fixture shared by the cases below
    BeforeEach "_make_files '[id]/x.spec.sh' i/y.spec.sh d/z.spec.sh"

    Describe "When: the exclusion holds \\[ and \\]"
      Describe "Then: [T-01-03] - the brackets are literal"
        It "[Edge] T-WDV-GFL-36: removes only the directory written in [ ]"
          When call _sorted_filelist "$_ROOT" "*.spec.sh" '!\[id\]'
          The status should equal 0
          The line 1 of output should equal "./d/z.spec.sh"
          The line 2 of output should equal "./i/y.spec.sh"
          The lines of output should equal 2
        End
      End
    End
  End

  Describe "Given: a spec under a directory written in [ ] and specs a class would match"
    # Fixture shared by the cases below
    BeforeEach "_make_files '[id]/x.spec.sh' i/y.spec.sh d/z.spec.sh"

    Describe "When: the keep filter holds \\[ and \\]"
      Describe "Then: [T-01-03] - the brackets are literal"
        It "[Edge] T-WDV-GFL-37: lists only the directory written in [ ]"
          When call get_filelist "$_ROOT" "*.spec.sh" '\[id\]'
          The status should equal 0
          The output should equal "./[id]/x.spec.sh"
        End
      End
    End
  End

  Describe "Given: specs in three one-character directories"
    Describe "When: the keep filter holds an unescaped [ab]"
      Describe "Then: [T-01-03] - [ab] is a character class"
        It "[Edge] T-WDV-GFL-38: lists the specs under a and b"
          _make_files a/x.spec.sh b/y.spec.sh c/z.spec.sh
          When call _sorted_filelist "$_ROOT" "*.spec.sh" '/[ab]/'
          The status should equal 0
          The line 1 of output should equal "./a/x.spec.sh"
          The line 2 of output should equal "./b/y.spec.sh"
          The lines of output should equal 2
        End
      End
    End
  End

  Describe "Given: a spec under a directory written in [ ] and one outside it"
    Describe "When: the exclusion is only \\["
      Describe "Then: [T-01-03] - it is a pattern, not an empty exclusion"
        It "[Edge] T-WDV-GFL-39: removes the names holding ["
          _make_files '[id]/x.spec.sh' i/y.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!\['
          The status should equal 0
          The output should equal "./i/y.spec.sh"
          The stderr should equal ""
        End
      End
    End
  End

  Describe "Given: an exclusion holding \\[ that rg cannot parse"
    Describe "When: get_filelist is called"
      Describe "Then: [T-01-02] - the error names the pattern with the escape"
        It "[Error] T-WDV-GFL-40: reports the pattern as written"
          _make_files a/x.spec.sh
          When call get_filelist "$_ROOT" "*.spec.sh" '!\[('
          The status should equal 2
          The output should equal ""
          The stderr should include 'Error: rg filter \[( failed'
        End
      End
    End
  End
End

# Responsibility of get_dirlist(): list the directories under a root whose own name
# matches a glob, among those holding a file rg lists
Describe "T-WDV-GDL: get_dirlist()"
  BeforeEach '_setup'
  AfterEach '_cleanup'

  # --- test body ---
  Describe "Given: a matching directory name in two packages"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-01] - each matching directory is listed once"
        It "[Normal] T-WDV-GDL-01: lists a directory whose files are direct or only in subdirectories"
          _make_files pkg/__tests__/unit/a.txt pkg/__tests__/unit/b.txt lib/__tests__/c.txt
          When call get_dirlist "$_ROOT" '__tests__'
          The status should equal 0
          The output should equal "./lib/__tests__${_NL}./pkg/__tests__"
        End
      End
    End
  End

  Describe "Given: directory names sharing a prefix"
    Describe "When: the name glob ends with *"
      Describe "Then: [T-01-01] - * is zero or more characters"
        It "[Normal] T-WDV-GDL-02: lists the name equal to the prefix and the longer one"
          _make_files a/tests/x.txt b/tests-e2e/y.txt c/docs/z.txt
          When call get_dirlist "$_ROOT" 'tests*'
          The status should equal 0
          The output should equal "./a/tests${_NL}./b/tests-e2e"
        End
      End
    End
  End

  Describe "Given: directory names of one to three characters"
    Describe "When: the name glob holds ?"
      Describe "Then: [T-01-01] - ? is exactly one character"
        It "[Normal] T-WDV-GDL-03: lists only the two character name"
          _make_files v/a.txt v1/b.txt v10/c.txt
          When call get_dirlist "$_ROOT" 'v?'
          The status should equal 0
          The output should equal "./v1"
        End
      End
    End
  End

  Describe "Given: directory names holding the searched name as a part"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - the whole name has to match"
        It "[Edge] T-WDV-GDL-04: lists only the directory of exactly that name"
          _make_files tests/a.txt mytests/b.txt tests2/c.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./tests"
        End
      End
    End
  End

  Describe "Given: a directory nested in one whose name matches"
    Describe "When: the glob would match the path only by crossing /"
      Describe "Then: [T-01-02] - only the last segment is matched"
        It "[Edge] T-WDV-GDL-05: does not list a directory below the matching one"
          _make_files ab/cd/x.txt
          When call get_dirlist "$_ROOT" 'a*'
          The status should equal 0
          The output should equal "./ab"
        End
      End
    End
  End

  Describe "Given: a matching directory inside another matching directory"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - both are listed"
        It "[Edge] T-WDV-GDL-06: lists the outer and the nested directory"
          _make_files tests/sub/tests/a.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./tests${_NL}./tests/sub/tests"
        End
      End
    End
  End

  Describe "Given: a file and a directory with the same name"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - only the directory is listed"
        It "[Edge] T-WDV-GDL-07: does not list the file of that name"
          _make_files a/tests b/tests/x.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./b/tests"
        End
      End
    End
  End

  Describe "Given: a file directly under the root and one in a subdirectory"
    Describe "When: get_dirlist is called with *"
      Describe "Then: [T-01-02] - the root is not listed"
        It "[Edge] T-WDV-GDL-08: lists the subdirectory only"
          _make_files top.txt sub/a.txt
          When call get_dirlist "$_ROOT" '*'
          The status should equal 0
          The output should equal "./sub"
        End
      End
    End
  End

  Describe "Given: matching directories under an uppercase and a lowercase parent"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - the output is in LC_ALL=C order"
        It "[Edge] T-WDV-GDL-09: sorts the uppercase path first"
          _make_files a/tests/x.txt Z/tests/y.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./Z/tests${_NL}./a/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory holding a gitignored file and a listed file"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-01] - the directory is listed"
        It "[Normal] T-WDV-GDL-10: lists the directory for its listed file"
          _make_gitignore '*.log'
          _make_files a/tests/x.txt b/tests/y.log b/tests/z.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests${_NL}./b/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory that is empty"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - the empty directory is omitted"
        It "[Edge] T-WDV-GDL-11: lists only the directory holding a file"
          _make_files a/tests/x.txt
          mkdir -p "${_ROOT}/b/tests"
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory holding only gitignored files"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-02] - that directory is omitted"
        It "[Edge] T-WDV-GDL-12: lists only the directory holding a listed file"
          _make_gitignore '*.log'
          _make_files a/tests/x.txt b/tests/y.log
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a hidden directory whose name matches"
    Describe "When: get_dirlist is called with a glob matching it"
      Describe "Then: [T-01-03] - the hidden directory is omitted"
        It "[Edge] T-WDV-GDL-13: lists only the visible directory"
          _make_files a/tests/x.txt .tests/y.txt
          When call get_dirlist "$_ROOT" '*tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory under a hidden directory"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-03] - the directory under it is omitted"
        It "[Edge] T-WDV-GDL-14: lists only the directory outside the hidden one"
          _make_files a/tests/x.txt .cache/tests/y.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a node_modules directory without .gitignore"
    Describe "When: get_dirlist is called with a glob matching it"
      Describe "Then: [T-01-04] - node_modules is omitted"
        It "[Edge] T-WDV-GDL-15: lists no node_modules directory"
          _make_files a/tests/x.txt node_modules/y.txt
          When call get_dirlist "$_ROOT" '*s'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory under node_modules without .gitignore"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-04] - the directory under node_modules is omitted"
        It "[Edge] T-WDV-GDL-16: lists only the directory outside node_modules"
          _make_files a/tests/x.txt a/node_modules/m/tests/y.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory under a gitignored node_modules"
    Describe "When: get_dirlist is called with the name"
      Describe "Then: [T-01-04] - the directory under node_modules is omitted"
        It "[Edge] T-WDV-GDL-17: lists only the directory outside node_modules"
          _make_gitignore 'node_modules/'
          _make_files a/tests/x.txt a/node_modules/m/tests/y.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: matching directories in two packages"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/tests/f.txt b/tests/f.txt"

    Describe "When: a keep filter is given"
      Describe "Then: [T-01-01] - only the matching directories remain"
        It "[Normal] T-WDV-GDL-18: lists the directory passing the keep filter"
          When call get_dirlist "$_ROOT" 'tests' 'a/'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End

    Describe "When: an exclusion is given"
      Describe "Then: [T-01-01] - the matching directories are removed"
        It "[Normal] T-WDV-GDL-19: lists the directory outside the excluded one"
          When call get_dirlist "$_ROOT" 'tests' '!b/'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End

    Describe "When: the exclusion uses backslashes"
      Describe "Then: [T-01-03] - the backslashes are read as /"
        It "[Edge] T-WDV-GDL-28: removes the directory spelled the Windows way"
          When call get_dirlist "$_ROOT" 'tests' '!b\tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: unit and e2e directories in two packages"
    Describe "When: two keep filters are given"
      Describe "Then: [T-01-01] - both have to match"
        It "[Normal] T-WDV-GDL-20: lists the directory passing both keep filters"
          _make_files a/unit/tests/f.txt a/e2e/tests/f.txt b/unit/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' 'a/' 'unit/'
          The status should equal 0
          The output should equal "./a/unit/tests"
        End
      End
    End
  End

  Describe "Given: unit, e2e and slow directories in two packages"
    Describe "When: a keep filter and two exclusions are given"
      Describe "Then: [T-01-01] - all of them are ANDed"
        It "[Normal] T-WDV-GDL-21: lists the directory passing the three filters"
          _make_files a/unit/tests/f.txt a/e2e/tests/f.txt a/slow/tests/f.txt b/unit/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' 'a/' '!e2e/' '!slow'
          The status should equal 0
          The output should equal "./a/unit/tests"
        End
      End
    End
  End

  Describe "Given: an exclusion without a pattern for get_dirlist"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/tests/f.txt b/tests/f.txt"

    Describe "When: the filter is a bare !"
      Describe "Then: [T-01-02] - the filter is rejected"
        It "[Error] T-WDV-GDL-22: fails with status 2 and names the filter"
          When call get_dirlist "$_ROOT" 'tests' '!'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !"
        End
      End
    End

    Describe "When: the filter is !./"
      Describe "Then: [T-01-02] - the filter is rejected"
        It "[Error] T-WDV-GDL-23: fails like a bare ! does"
          When call get_dirlist "$_ROOT" 'tests' '!./'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: exclusion filter without a pattern: !./"
        End
      End
    End
  End

  Describe "Given: a file in a and one in a subdirectory of b"
    Describe "When: the exclusion ends with /"
      Describe "Then: [T-01-03] - only what is below b is removed"
        It "[Edge] T-WDV-GDL-24: keeps ./b itself"
          _make_files a/f.txt b/sub/f.txt
          When call get_dirlist "$_ROOT" '*' '!b/'
          The status should equal 0
          The output should equal "./a${_NL}./b"
        End
      End
    End

    Describe "When: the exclusion has no trailing /"
      Describe "Then: [T-01-03] - b and what is below it are removed"
        It "[Edge] T-WDV-GDL-25: lists only ./a"
          _make_files a/f.txt b/sub/f.txt
          When call get_dirlist "$_ROOT" '*' '!b'
          The status should equal 0
          The output should equal "./a"
        End
      End
    End
  End

  Describe "Given: unit, e2e and slow directories in two packages"
    Describe "When: the exclusions come before the keep filter"
      Describe "Then: [T-01-03] - the order does not change the result"
        It "[Edge] T-WDV-GDL-26: lists the directory passing the three filters"
          _make_files a/unit/tests/f.txt a/e2e/tests/f.txt a/slow/tests/f.txt b/unit/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' '!slow' '!e2e/' 'a/'
          The status should equal 0
          The output should equal "./a/unit/tests"
        End
      End
    End
  End

  Describe "Given: a directory below one whose name holds a !"
    Describe "When: a filter holds a ! after its first character"
      Describe "Then: [T-01-03] - the ! is literal"
        It "[Edge] T-WDV-GDL-27: keeps the directory matching the filter"
          _make_files 'a!b/tests/f.txt' c/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' 'a!b'
          The status should equal 0
          The output should equal "./a!b/tests"
        End
      End
    End
  End

  Describe "Given: a directory whose name ends with the filtered name"
    Describe "When: the filter starts with ./"
      Describe "Then: [T-01-03] - the ./ is not part of the pattern"
        It "[Edge] T-WDV-GDL-29: lists the directory holding the pattern"
          _make_files ab/f.txt
          When call get_dirlist "$_ROOT" 'ab' './b'
          The status should equal 0
          The output should equal "./ab"
        End
      End
    End
  End

  Describe "Given: a matching directory two levels deep"
    Describe "When: the exclusion holds * before the name"
      Describe "Then: [T-01-03] - * also matches /"
        It "[Edge] T-WDV-GDL-30: removes the nested directory"
          _make_files a/x/tests/f.txt b/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' '!a*tests'
          The status should equal 0
          The output should equal "./b/tests"
        End
      End
    End
  End

  Describe "Given: parents with two and three character names"
    Describe "When: the exclusion holds ?"
      Describe "Then: [T-01-03] - ? matches one character"
        It "[Edge] T-WDV-GDL-31: removes only the directory of the two character parent"
          _make_files a1/tests/f.txt a12/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' '!a?/tests'
          The status should equal 0
          The output should equal "./a12/tests"
        End
      End
    End
  End

  Describe "Given: a matching directory and one nested below another package"
    Describe "When: the filter is anchored at the ./ prefix"
      Describe "Then: [T-01-03] - the filter is a regex on the ./-prefixed path"
        It "[Edge] T-WDV-GDL-32: lists only the directory under ./a"
          _make_files a/tests/f.txt b/a/tests/f.txt
          When call get_dirlist "$_ROOT" 'tests' '^./a'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: an empty search root"
    Describe "When: get_dirlist is called under set -euo pipefail"
      Describe "Then: [T-01-01] - nothing is printed and the call succeeds"
        It "[Edge] T-WDV-GDL-33: succeeds with empty stdout and stderr"
          When call _strict_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: no directory name matching the glob"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-01] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GDL-34: succeeds with empty stdout and stderr"
          _make_files a/tests/x.txt
          When call get_dirlist "$_ROOT" 'nomatch'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: matching directories in two packages"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/tests/x.txt b/tests/y.txt"

    Describe "When: one exclusion matches every directory"
      Describe "Then: [T-01-02] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GDL-35: succeeds with empty stdout and stderr"
          When call get_dirlist "$_ROOT" 'tests' '!tests'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End

    Describe "When: further filters follow the exclusion that matched every directory"
      Describe "Then: [T-01-02] - nothing is printed, not even an empty line"
        It "[Edge] T-WDV-GDL-36: succeeds with empty stdout and stderr"
          When call get_dirlist "$_ROOT" 'tests' '!tests' 'a/' '!b/'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: a search root that does not exist"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-01] - the root is reported"
        It "[Error] T-WDV-GDL-37: fails with status 2 and names the root"
          When call get_dirlist "${_ROOT}/missing" '__tests__'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: cannot enter search root: ${_ROOT}/missing"
        End
      End
    End
  End

  Describe "Given: a search root that is a regular file"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-02] - the root is reported"
        It "[Edge] T-WDV-GDL-38: fails with status 2 and names the root"
          _make_files plain
          When call get_dirlist "${_ROOT}/plain" '__tests__'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should equal "Error: cannot enter search root: ${_ROOT}/plain"
        End
      End
    End
  End

  Describe "Given: an rg whose file listing prints a path and fails"
    # Stub of `rg`: the listing fails after printing, so no partial list may come out
    # shellcheck disable=SC2329 # invoked by the library
    rg() {
      [[ $1 == --files ]] || { command rg "$@"; return; }
      printf 'a/tests/x.txt\n'
      return 2
    }

    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-01] - the rg failure is reported"
        It "[Error] T-WDV-GDL-39: fails with the status of rg and lists nothing"
          _make_files a/tests/x.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 2
          The entire stdout should equal ""
          The stderr should include "Error:"
          The stderr should include "failed (exit 2)"
        End
      End
    End
  End

  Describe "Given: an rg that is not installed"
    # Stub of `rg`: what the shell returns for a missing command
    rg() {
      return 127
    }

    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-01] - the rg failure is reported"
        It "[Error] T-WDV-GDL-40: fails with status 127 and lists nothing"
          _make_files a/tests/x.txt
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 127
          The entire stdout should equal ""
          The stderr should include "Error:"
          The stderr should include "failed (exit 127)"
        End
      End
    End
  End

  Describe "Given: an exclusion that rg cannot parse for get_dirlist"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-02] - the rg failure is reported"
        It "[Error] T-WDV-GDL-41: fails with the status of rg and lists nothing"
          _make_files a/tests/x.txt
          When call get_dirlist "$_ROOT" 'tests' '!('
          The status should equal 2
          The entire stdout should equal ""
          The stderr should include "Error: rg filter"
        End
      End
    End
  End

  Describe "Given: a search root without a file"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-03] - rg status 1 is not a failure"
        It "[Edge] T-WDV-GDL-42: succeeds with empty stdout and stderr"
          When call get_dirlist "$_ROOT" 'tests'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: a keep filter matching no directory"
    Describe "When: get_dirlist is called"
      Describe "Then: [T-01-03] - rg status 1 is not a failure"
        It "[Edge] T-WDV-GDL-43: succeeds with empty stdout and stderr"
          _make_files a/tests/x.txt
          When call get_dirlist "$_ROOT" 'tests' 'zzz'
          The status should equal 0
          The entire stdout should equal ""
          The entire stderr should equal ""
        End
      End
    End
  End

  Describe "Given: one-character directory names and a name written in [ ]"
    # Fixture shared by the cases below
    BeforeEach "_make_files a/f.txt b/f.txt c/f.txt '[id]/f.txt' i/f.txt"

    Describe "When: the name glob holds [ab]"
      Describe "Then: [T-01-02] - [...] is a character class"
        It "[Edge] T-WDV-GDL-44: lists the directories a and b"
          When call get_dirlist "$_ROOT" '[ab]'
          The status should equal 0
          The output should equal "./a${_NL}./b"
        End
      End
    End

    Describe "When: the [ and ] are escaped"
      Describe "Then: [T-01-02] - both are literal"
        It "[Edge] T-WDV-GDL-45: lists the directory [id]"
          When call get_dirlist "$_ROOT" '\[id\]'
          The status should equal 0
          The output should equal "./[id]"
        End
      End
    End
  End

  Describe "Given: an exported CDPATH naming another directory of the same name"
    Describe "When: the search root is relative"
      Describe "Then: [T-01-03] - the root under the working directory is listed"
        It "[Edge] T-WDV-GDL-46: lists the directories of that root only"
          _make_files pkg/a/tests/f.txt decoy/pkg/b/tests/f.txt
          When call _with_cdpath get_dirlist pkg 'tests'
          The status should equal 0
          The output should equal "./a/tests"
        End
      End
    End
  End

  Describe "Given: a directory written in [ ] and directories a class would match, for filters"
    # Fixture shared by the cases below
    BeforeEach "_make_files '[id]/tests/f.txt' i/tests/f.txt d/tests/f.txt"

    Describe "When: the exclusion holds \\[ and \\]"
      Describe "Then: [T-01-03] - the brackets are literal"
        It "[Edge] T-WDV-GDL-47: removes only the directory below [id]"
          When call get_dirlist "$_ROOT" 'tests' '!\[id\]'
          The status should equal 0
          The output should equal "./d/tests${_NL}./i/tests"
        End
      End
    End

    Describe "When: the keep filter holds \\[ and \\]"
      Describe "Then: [T-01-03] - the brackets are literal"
        It "[Edge] T-WDV-GDL-48: lists only the directory below [id]"
          When call get_dirlist "$_ROOT" 'tests' '\[id\]'
          The status should equal 0
          The output should equal "./[id]/tests"
        End
      End
    End

    Describe "When: the keep filter holds an unescaped [id]"
      Describe "Then: [T-01-03] - it is a character class"
        It "[Edge] T-WDV-GDL-49: lists the directories below i and d"
          When call get_dirlist "$_ROOT" 'tests' '/[id]/'
          The status should equal 0
          The output should equal "./d/tests${_NL}./i/tests"
        End
      End
    End
  End

  Describe "Given: Git Bash, which rewrites a / argument of a native command into a Windows path"
    Skip if "the shell is not Git Bash" _not_git_bash
    # A value inherited from the host would hide a missing setting
    BeforeEach 'unset MSYS2_ARG_CONV_EXCL MSYS_NO_PATHCONV'

    Describe "When: get_dirlist lists with / as the path separator"
      Describe "Then: [T-01-02] - rg receives the / as is"
        It "[Edge] T-WDV-GDL-50: lists the directory with / separators"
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

# Responsibility of _list_matches(): list the files matching an rg glob under a directory,
# for resolve_lint_filelist
Describe "T-WDV-LMT: _list_matches()"
  BeforeEach '_setup'
  AfterEach '_cleanup'

  # --- test body ---
  Describe "Given: an exported CDPATH naming another directory of the same name"
    Describe "When: the directory is relative"
      Describe "Then: [T-01-03] - the directory under the working directory is listed"
        It "[Edge] T-WDV-LMT-01: lists the files of that directory only"
          _make_files pkg/x.md decoy/pkg/y.md
          When call _with_cdpath _list_matches pkg '*.md'
          The status should equal 0
          The output should equal "x.md"
        End
      End
    End
  End
End
