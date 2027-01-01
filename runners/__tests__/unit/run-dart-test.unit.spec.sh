#!/usr/bin/env bash
# src: runners/__tests__/unit/run-dart-test.unit.spec.sh
# @(#) : unit tests of the dart test runner
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

# shellcheck shell=bash

# Responsibility of main(): turn the arguments into one `dart test` call on the current shell
Describe "T-WDV-RDT: run-dart-test.sh main()"
  # --- test target ---
  Include "${SHELLSPEC_PROJECT_ROOT}/runners/run-dart-test.sh"

  # --- internal helpers ---
  # constants

  # Paths of the specs made by _make_typed_specs, in LC_ALL=C order. Used by the all cases
  _TYPED_SPECS=(./__tests__/{e2e,functional,integration,unit}/a.spec.dart)

  # functions

  #
  # @description Stub of `dart`: record the current directory and the arguments, one `<argument>`
  #              per line. Used by every case
  # @arg $@ Arguments given to dart
  # @exitcode ${_DART_EXIT}, 0 when unset
  #
  dart() {
    pwd > "${_DART_PWD_FILE:-/dev/null}"
    printf '<%s>\n' "$@" > "${_DART_ARGS_FILE:-/dev/null}"
    return "${_DART_EXIT:-0}"
  }

  #
  # @description Stub of `dart` that appends each call to the records of the `dart` stub. Used by
  #              the single run cases
  # @arg $@ Arguments given to dart
  # @exitcode ${_DART_EXIT}, 0 when unset
  #
  _dart_append() {
    pwd >> "$_DART_PWD_FILE"
    printf '<%s>\n' "$@" >> "$_DART_ARGS_FILE"
    return "${_DART_EXIT:-0}"
  }

  #
  # @description Print each argument as `<argument>` on its own line, as the stub records them.
  #              The brackets keep an empty argument visible, so equality also fixes the count
  # @arg $@ Expected arguments of dart
  # @stdout One argument per line
  #
  _lines() {
    printf '<%s>\n' "$@"
  }

  #
  # @description Stub of `uname` that reports a Git Bash host. Used by the Windows host case
  # @noargs
  # @stdout The OS name of a Windows host
  # @exitcode 0 Always
  #
  _uname_windows() {
    echo "MINGW64_NT-10.0"
  }

  #
  # @description Stub of `wsl.exe`: leave a mark that it was called. Used by the Windows host case
  # @noargs
  # @exitcode 0 Always
  #
  _wsl_spy() {
    : > "$_WSL_CALLED_FILE"
  }

  #
  # @description Run the runner as a script from the package directory, with the exported stub
  #              of `dart`. Used by the current directory case
  # @arg $@ Arguments of the runner
  # @exitcode Exit code of the runner
  #
  _run_in_package() {
    (
      cd "$_PKG_DIR" || exit 1
      export -f dart
      export _DART_ARGS_FILE _DART_PWD_FILE
      bash "${SHELLSPEC_PROJECT_ROOT}/runners/run-dart-test.sh" "$@"
    )
  }

  #
  # @description Source the runner in a new shell, with the exported stub of `dart`, then list
  #              main. Used by the source case
  # @noargs
  # @stdout "main" when main is defined
  # @exitcode 0 The runner was sourced and main is defined
  #
  _source_runner() {
    (
      export -f dart
      export _DART_ARGS_FILE
      bash -c '. "$1"; declare -F main' bash "${SHELLSPEC_PROJECT_ROOT}/runners/run-dart-test.sh"
    )
  }

  #
  # @description Make empty files, with their parent directories, relative to the package directory
  # @arg $@ File paths
  # @exitcode 0 on success
  #
  _make_files() {
    local file
    for file in "$@"; do
      mkdir -p "$(dirname "${_PKG_DIR}/${file}")"
      : > "${_PKG_DIR}/${file}"
    done
  }

  #
  # @description Make one spec of each test type in the package directory
  # @noargs
  # @exitcode 0 on success
  #
  _make_typed_specs() {
    _make_files __tests__/{unit,functional,integration,e2e}/a.spec.dart
  }

  #
  # @description Call main() with the package directory as the current directory
  # @arg $@ Arguments of main
  # @exitcode Exit code of main
  #
  _main_in_package() {
    (
      cd "$_PKG_DIR" || exit 1
      main "$@"
    )
  }

  #
  # @description Make a spec under unit and under directories whose names resemble a type, so
  #              that a wrong type detection changes the result. Used by the pass-through cases
  # @noargs
  # @exitcode 0 on success
  #
  _make_lookalike_specs() {
    _make_files lib/__tests__/unit/a.unit.spec.dart lib/__tests__/units/a.units.spec.dart \
      lib/__tests__/all/a.all.spec.dart lib/__tests__/system/a.system.spec.dart
  }

  #
  # @description Stub of get_filelist: leave a mark that the specs were searched. Used by the
  #              pass-through cases
  # @noargs
  # @exitcode 0 Always
  #
  _search_spy() {
    : > "$_SEARCH_CALLED_FILE"
  }

  #
  # @description Make the temporary directory of a case and set the paths of the records
  # @noargs
  # @exitcode 0 on success
  #
  _setup() {
    _TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp}/run-dart-test.XXXXXX")"
    _DART_ARGS_FILE="${_TEST_DIR}/dart.args"
    _WSL_CALLED_FILE="${_TEST_DIR}/wsl.called"
    _SEARCH_CALLED_FILE="${_TEST_DIR}/search.called"
    _DART_PWD_FILE="${_TEST_DIR}/dart.pwd"
    _PKG_DIR="${_TEST_DIR}/package"
    mkdir -p "$_PKG_DIR"
  }

  #
  # @description Remove the temporary directory of a case
  # @noargs
  # @exitcode 0 on success
  #
  _cleanup() {
    rm -rf "$_TEST_DIR"
  }

  # --- test body ---
  BeforeEach '_setup'
  AfterEach '_cleanup'

  # Argument list of dart test
  Describe "Given: a dart stub that records its arguments"
    Describe "When: main is called with arguments"
      Describe "Then: [T-01-01] - builds the dart test argument list"
        It "[Normal] T-WDV-RDT-01: without --system, passes options and paths unchanged"
          When call main --name foo -r expanded test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --name foo -r expanded test/a_test.dart)"
        End

        It "[Normal] T-WDV-RDT-02: turns --system alone into --preset system"
          When call main --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system)"
        End

        It "[Normal] T-WDV-RDT-03: consumes --system between other arguments and keeps their order"
          When call main -r expanded --system --name foo test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system -r expanded --name foo test/a_test.dart)"
        End
      End

      Describe "Then: [T-01-02] - keeps its behavior with parser-reserved tokens and on Windows"
        It "[Edge] T-WDV-RDT-04: passes -h and -- to dart test unchanged"
          When call main -h -- test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test -h -- test/a_test.dart)"
        End
      End
    End

    Describe "When: main is called with no arguments"
      Describe "Then: [T-01-01] - runs dart test with no further arguments"
        It "[Edge] T-WDV-RDT-10: passes only test to dart"
          When call main
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test)"
        End
      End
    End

    Describe "When: main is called with an argument containing special characters"
      Describe "Then: [T-01-02] - passes it to dart as one unchanged argument"
        It "[Edge] T-WDV-RDT-11: does not split an argument containing spaces"
          When call main --name "adds two numbers"
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --name "adds two numbers")"
        End

        It "[Edge] T-WDV-RDT-12: does not expand an argument containing a glob character"
          _make_files test/{a,b}.dart
          When call _main_in_package 'test/*.dart'
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test 'test/*.dart')"
        End
      End
    End

    Describe "When: main is called with --system twice"
      Describe "Then: [T-01-03] - adds --preset system only once"
        It "[Edge] T-WDV-RDT-13: passes one --preset system for a repeated --system"
          When call main --system --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system)"
        End
      End
    End

    Describe "When: main is called with --system and a value"
      Describe "Then: [T-01-01] - reports the parse error and does not run dart test"
        It "[Error] T-WDV-RDT-14: returns 1 with the parser message on stderr for --system=x"
          When call main --system=x
          The status should equal 1
          The stderr should equal "Error: --system does not take a value"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Host independence: dart always runs on the current shell
  Describe "Given: a Windows host with a wsl.exe stub"
    uname() { _uname_windows; }
    wsl.exe() { _wsl_spy; }

    Describe "When: main is called with a test path"
      Describe "Then: [T-01-02] - runs dart on the current shell"
        It "[Edge] T-WDV-RDT-05: calls the local dart and not wsl.exe"
          When call main test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test test/a_test.dart)"
          The path "$_WSL_CALLED_FILE" should not be exist
        End
      End
    End
  End

  # Execution context of the script itself
  Describe "Given: a package directory as the current directory"
    Describe "When: the script is executed"
      Describe "Then: [T-01-03] - keeps the execution context of the caller"
        It "[Normal] T-WDV-RDT-06: runs dart test in the caller's current directory"
          When run _run_in_package
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
        End
      End
    End

    Describe "When: the script is sourced"
      Describe "Then: [T-01-03] - defines main without running it"
        It "[Normal] T-WDV-RDT-07: does not call dart on source"
          When run _source_runner
          The status should equal 0
          The output should equal "main"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Test type selection: a test type word stands for the specs of that type
  Describe "Given: a package directory with one spec of each test type"
    BeforeEach '_make_typed_specs'

    Describe "When: main is called with a test type"
      Describe "Then: [T-01-01] - passes the specs of that type instead of the word"
        It "[Normal] T-WDV-RDT-15: passes only the unit specs for unit"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-16: passes only the functional specs for functional"
          When call _main_in_package functional
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/functional/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-17: passes only the integration specs for integration"
          When call _main_in_package integration
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/integration/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-18: passes only the e2e specs for e2e"
          When call _main_in_package e2e
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/e2e/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with all"
      Describe "Then: [N-012-01][T-01-01] - passes the specs of the four types as one sorted list"
        It "[Normal] T-WDV-RDT-46: passes the spec of each type instead of all"
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End
      End
    End

    Describe "When: main is called with all and dart test fails"
      Describe "Then: [N-012-01][T-01-02][N-012-08][T-01-01] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-81: returns 65 for a failing dart test after all"
          _DART_EXIT=65
          When call _main_in_package all
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
          The stderr should equal ""
        End

        It "[Error] T-WDV-RDT-50: returns 65 for a failing dart test after --system all"
          _DART_EXIT=65
          When call _main_in_package --system all
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system "${_TYPED_SPECS[@]}")"
          The stderr should equal ""
        End
      End
    End

    Describe "When: main is called with --system and all"
      Describe "Then: [N-012-02][T-01-01] - puts --preset system before the spec files"
        It "[Normal] T-WDV-RDT-53: turns --system before all into --preset system"
          When call _main_in_package --system all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system "${_TYPED_SPECS[@]}")"
        End

        It "[Normal] T-WDV-RDT-54: turns --system after all into --preset system"
          When call _main_in_package all --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system "${_TYPED_SPECS[@]}")"
        End
      End
    End

    Describe "When: main is called with all and other arguments"
      Describe "Then: [N-012-02][T-01-02] - passes the other arguments after the spec files"
        It "[Normal] T-WDV-RDT-55: passes the options after all unchanged and in order"
          When call _main_in_package all --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}" --name foo -r expanded)"
        End
      End
    End

    Describe "When: main is called with all and an argument that could be reinterpreted"
      Describe "Then: [N-012-02][T-01-03] - passes the argument unchanged"
        It "[Edge] T-WDV-RDT-56: does not split an argument containing spaces after all"
          When call _main_in_package all --name "adds two numbers"
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}" --name "adds two numbers")"
        End

        It "[Edge] T-WDV-RDT-57: passes a type word after all without expanding it"
          When call _main_in_package all unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}" unit)"
        End
      End
    End

    Describe "When: main is called with all and a file that is not a spec of the four types"
      Describe "Then: [N-012-03][T-01-01] - passes no file other than the specs of the four types"
        It "[Edge] T-WDV-RDT-58: ignores a spec below another directory under __tests__/"
          _make_files __tests__/all/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-59: ignores a directory that only ends in __tests__"
          _make_files not__tests__/unit/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-60: ignores a directory that only starts with a type name"
          _make_files __tests__/unit_extra/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-61: ignores the specs under .dart_tool"
          _make_files .dart_tool/__tests__/unit/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-62: ignores the specs under node_modules"
          _make_files node_modules/pkg/__tests__/unit/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-63: ignores a spec outside the current directory"
          _make_files ../__tests__/unit/x.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End

        It "[Edge] T-WDV-RDT-64: ignores a Dart file that is not *.spec.dart"
          _make_files __tests__/unit/helper.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "${_TYPED_SPECS[@]}")"
        End
      End
    End
  End

  # Test type selection: all runs the types that have specs, without a warning
  Describe "Given: a package directory with specs of only some test types"
    Describe "When: main is called with all"
      Describe "Then: [N-012-04][T-01-01] - runs dart test with those specs without a warning"
        It "[Normal] T-WDV-RDT-65: passes the unit and e2e specs when only they exist"
          _make_files __tests__/{unit,e2e}/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,unit}/a.spec.dart)"
          The stderr should equal ""
        End
      End

      Describe "Then: [N-012-04][T-01-02] - handles one and three test types without a warning"
        It "[Edge] T-WDV-RDT-66: passes the functional spec when only it exists"
          _make_files __tests__/functional/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/functional/a.spec.dart)"
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-67: passes the specs of the three types that exist"
          _make_files __tests__/{unit,functional,integration}/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{functional,integration,unit}/a.spec.dart)"
          The stderr should equal ""
        End
      End
    End
  End

  # Test type selection: where the specs are searched and in which order they are passed
  Describe "Given: a package directory with specs in several directories"
    Describe "When: main is called with unit"
      Describe "Then: [T-01-02] - passes every unit spec below the directory in sorted order"
        It "[Normal] T-WDV-RDT-19: finds __tests__/unit trees at any depth and their subdirectories"
          _make_files __tests__/unit/a.spec.dart pkg/lib/__tests__/unit/sub/deep/b.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./pkg/lib/__tests__/unit/sub/deep/b.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-20: passes the specs in LC_ALL=C order"
          _make_files __tests__/unit/{c/a.spec.dart,a.spec.dart,B.spec.dart}
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/{B,a,c/a}.spec.dart)"
        End
      End
    End

    Describe "When: main is called with all"
      Describe "Then: [N-012-01][T-01-01] - passes the specs of the four types as one sorted list"
        It "[Normal] T-WDV-RDT-51: sorts the specs in LC_ALL=C path order, not grouped by type"
          _make_files B/__tests__/unit/a.spec.dart __tests__/integration/a.spec.dart \
            a/__tests__/functional/a.spec.dart c/__tests__/e2e/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./B/__tests__/unit/a.spec.dart ./__tests__/integration/a.spec.dart ./a/__tests__/functional/a.spec.dart ./c/__tests__/e2e/a.spec.dart)"
        End
      End

      Describe "Then: [N-012-01][T-01-03] - finds the specs of all four types at any depth"
        It "[Edge] T-WDV-RDT-52: finds nested __tests__/<type>/ directories and their subdirectories"
          _make_files __tests__/unit/sub/deep/a.spec.dart pkg/__tests__/functional/sub/b.spec.dart \
            pkg/lib/__tests__/integration/c.spec.dart x/y/z/__tests__/e2e/sub/deep/d.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/sub/deep/a.spec.dart ./pkg/__tests__/functional/sub/b.spec.dart ./pkg/lib/__tests__/integration/c.spec.dart ./x/y/z/__tests__/e2e/sub/deep/d.spec.dart)"
        End
      End
    End
  End

  # Test type selection together with the other arguments
  Describe "Given: a package directory with a unit spec"
    BeforeEach '_make_files __tests__/unit/a.spec.dart'

    Describe "When: main is called with unit and other arguments"
      Describe "Then: [T-01-03] - applies the other arguments together with the type"
        It "[Normal] T-WDV-RDT-21: passes the options after the type unchanged and in order"
          When call _main_in_package unit --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart --name foo -r expanded)"
        End

        It "[Normal] T-WDV-RDT-22: turns --system after the type into --preset system"
          When call _main_in_package unit --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-23: selects the type after --system is consumed"
          When call _main_in_package --system unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Test type selection: only *.spec.dart files under a whole __tests__/<type>/ path are specs
  Describe "Given: a package directory with a unit spec and a file that is not a unit spec of it"
    BeforeEach '_make_files __tests__/unit/a.spec.dart'

    Describe "When: main is called with unit"
      Describe "Then: [T-01-04] - passes only the unit spec"
        It "[Edge] T-WDV-RDT-24: ignores a directory that only ends in __tests__"
          _make_files not__tests__/unit/x.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-25: ignores a directory that only starts with the type name"
          _make_files __tests__/unit_extra/x.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-26: ignores the specs under .dart_tool"
          _make_files .dart_tool/__tests__/unit/x.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-27: ignores the specs under node_modules"
          _make_files node_modules/pkg/__tests__/unit/x.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-28: ignores a Dart file that is not *.spec.dart"
          _make_files __tests__/unit/helper.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-29: ignores a spec outside the current directory"
          _make_files ../__tests__/unit/x.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Test type selection: a spec path reaches dart as one argument
  Describe "Given: a package directory with a unit spec whose name contains a space"
    BeforeEach '_make_files "__tests__/unit/two words.spec.dart"'

    Describe "When: main is called with unit"
      Describe "Then: [T-01-04] - passes the path unsplit"
        It "[Edge] T-WDV-RDT-30: passes a spec path containing a space as one argument"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "./__tests__/unit/two words.spec.dart")"
        End
      End
    End
  End

  # Test type selection: a failed spec search stops the run
  Describe "Given: a rg stub that fails"
    rg() { return 2; }

    Describe "When: main is called with unit"
      Describe "Then: [N-010-01] - reports the search failure and does not run dart test"
        It "[Error] T-WDV-RDT-31: returns the rg exit status without calling dart"
          When call _main_in_package unit
          The status should equal 2
          The stderr should start with "Error: rg --files"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with all"
      Describe "Then: [N-012-07][T-01-01] - reports the search failure and does not run dart test"
        It "[Error] T-WDV-RDT-80: returns the rg exit status for all without calling dart"
          When call _main_in_package all
          The status should equal 2
          The stderr should start with "Error: rg --files"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Exit status of a failing dart test in a test type run reaches the caller
  Describe "Given: a package directory with a unit spec and a dart stub that fails"
    BeforeEach '_make_files __tests__/unit/a.spec.dart'

    Describe "When: main is called with unit"
      Describe "Then: [N-010-02][T-01-01] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-32: returns 65 for a test type run without --system"
          _DART_EXIT=65
          When call _main_in_package unit
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Error] T-WDV-RDT-33: returns 79 for a test type run with --system"
          _DART_EXIT=79
          When call _main_in_package --system unit
          The status should equal 79
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Test type selection: a type without specs is reported and dart is not run
  Describe "Given: a package directory with a Dart test file and no spec file"
    BeforeEach '_make_files test/a_test.dart'

    Describe "When: main is called with unit"
      Describe "Then: [N-010-03][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Normal] T-WDV-RDT-34: reports that unit has no spec files"
          When call _main_in_package unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-35: reports no spec files when other arguments follow the type"
          When call _main_in_package unit --name foo
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-36: reports no spec files with --system before the type"
          When call _main_in_package --system unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-37: reports no spec files with --system after the type"
          When call _main_in_package unit --system
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with all"
      Describe "Then: [N-012-05][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Normal] T-WDV-RDT-68: reports that all has no spec files"
          When call _main_in_package all
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-69: reports no spec files when other arguments follow all"
          When call _main_in_package all --name foo
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-70: reports no spec files with --system before all"
          When call _main_in_package --system all
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-71: reports no spec files with --system after all"
          When call _main_in_package all --system
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Test type selection: all is not a test type directory
  Describe "Given: a package directory whose only spec is below __tests__/all/"
    Describe "When: main is called with all"
      Describe "Then: [N-012-05][T-01-02] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-72: ignores a spec that exists only below __tests__/all/"
          _make_files __tests__/all/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Test type selection: specs under excluded directories do not count
  Describe "Given: a package directory whose only unit spec is under an excluded directory"
    Describe "When: main is called with unit"
      Describe "Then: [N-010-03][T-01-02] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-38: ignores a spec that exists only under .dart_tool"
          _make_files .dart_tool/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-39: ignores a spec that exists only under node_modules"
          _make_files node_modules/pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with all"
      Describe "Then: [N-012-05][T-01-02] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-73: ignores a spec that exists only under .dart_tool for all"
          _make_files .dart_tool/__tests__/unit/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-74: ignores a spec that exists only under node_modules for all"
          _make_files node_modules/pkg/__tests__/unit/a.spec.dart
          When call _main_in_package all
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Test type selection: every other first argument is passed through without a spec search
  Describe "Given: a package directory with specs under directories that resemble a test type"
    BeforeEach '_make_lookalike_specs'
    get_filelist() { _search_spy; }

    Describe "When: main is called with a type word that is not the first remaining argument"
      Describe "Then: [N-010-04][T-01-01] - passes the word through without a spec search"
        It "[Normal] T-WDV-RDT-40: passes an option value that is a type word"
          When call _main_in_package --name unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --name unit)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-41: passes a path that contains a type directory"
          When call _main_in_package lib/__tests__/unit/a.unit.spec.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test lib/__tests__/unit/a.unit.spec.dart)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-42: passes a type word that follows a path and --system"
          When call _main_in_package test/a_test.dart --system unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system test/a_test.dart unit)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End

      Describe "Then: [N-012-06][T-01-01] - passes all through without a spec search"
        It "[Normal] T-WDV-RDT-75: passes an option value that is all"
          When call _main_in_package --name all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --name all)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-76: passes all that follows a path"
          When call _main_in_package test/a_test.dart all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test test/a_test.dart all)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End
    End

    Describe "When: main is called with a word that resembles a type"
      Describe "Then: [N-010-04][T-01-02] - passes the word through without a spec search"
        It "[Edge] T-WDV-RDT-43: passes units"
          When call _main_in_package units
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test units)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-44: passes Unit"
          When call _main_in_package Unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test Unit)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-45: passes unit/"
          When call _main_in_package unit/
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test unit/)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End

      Describe "Then: [N-012-06][T-01-02] - passes a word that resembles all through"
        It "[Edge] T-WDV-RDT-77: passes All"
          When call _main_in_package All
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test All)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-78: passes all/"
          When call _main_in_package all/
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test all/)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End
    End

    Describe "When: main is called with system"
      Describe "Then: [N-010-04][T-01-03] - passes the word through without a spec search"
        It "[Edge] T-WDV-RDT-47: passes the word system without --preset"
          When call _main_in_package system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test system)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End
    End

    Describe "When: main is called with an empty or missing first argument"
      Describe "Then: [N-010-04][T-01-04] - selects no type"
        It "[Edge] T-WDV-RDT-48: runs dart test with only the preset when nothing remains"
          When call _main_in_package --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-49: passes an empty first argument and the type word after it"
          When call _main_in_package "" unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "" unit)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End

      Describe "Then: [N-012-06][T-01-03] - selects no type"
        It "[Edge] T-WDV-RDT-79: passes an empty first argument and all after it"
          When call _main_in_package "" all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "" all)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End
      End
    End
  End

  # Exit status of dart test reaches the caller
  Describe "Given: a dart stub that fails"
    Describe "When: main is called"
      Describe "Then: [T-01-01] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-08: returns 65 without --system"
          _DART_EXIT=65
          When call main
          The status should equal 65
        End

        It "[Error] T-WDV-RDT-09: returns 79 with --system"
          _DART_EXIT=79
          When call main --system
          The status should equal 79
        End
      End
    End
  End

  # --dir: the specs are searched below the base directory, and dart test runs there
  Describe "Given: a package directory with specs below and outside a --dir base directory"
    BeforeEach '_make_files app/__tests__/{unit,functional,integration,e2e}/a.spec.dart __tests__/unit/outside.spec.dart'

    Describe "When: main is called with --dir and a test type"
      Describe "Then: [N-013-01][T-01-01] - runs dart test once in the base directory with its specs"
        It "[Normal] T-WDV-RDT-82: passes only the unit specs below the base directory"
          When call _main_in_package --dir app unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-83: passes the specs of the four types below the base directory"
          When call _main_in_package --dir app all
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,functional,integration,unit}/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-84: consumes --dir after the type word"
          When call _main_in_package unit --dir app
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-85: applies --system and other arguments together with --dir"
          When call _main_in_package --system --dir app unit --name foo
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart --name foo)"
        End
      End
    End
  End

  # --dir: a failing dart test in the base directory
  Describe "Given: a unit spec below a --dir base directory and a dart stub that fails"
    BeforeEach '_make_files app/__tests__/unit/a.spec.dart'

    Describe "When: main is called with --dir and unit"
      Describe "Then: [N-013-01][T-01-02] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-86: returns 65 for a failing dart test after --dir"
          _DART_EXIT=65
          When call _main_in_package --dir app unit
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # --dir: path form, order and single run at the limits of the base directory layout
  Describe "Given: a --dir base directory with an unusual layout"
    Describe "When: main is called with --dir and unit"
      Describe "Then: [N-013-01][T-01-03] - keeps the path form, order and single run"
        It "[Edge] T-WDV-RDT-87: passes specs at different depths to one call in LC_ALL=C order"
          _make_files app/__tests__/unit/a.spec.dart app/B/__tests__/unit/a.spec.dart app/pkg/lib/__tests__/unit/sub/c.spec.dart
          When call _main_in_package --dir app unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./B/__tests__/unit/a.spec.dart ./__tests__/unit/a.spec.dart ./pkg/lib/__tests__/unit/sub/c.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-88: stays in the base directory below a pubspec.yaml"
          _make_files pubspec.yaml app/__tests__/unit/a.spec.dart
          When call _main_in_package --dir app unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-89: gives ./ paths for a multi-segment base directory with a trailing slash"
          _make_files pkgs/app/__tests__/unit/a.spec.dart
          When call _main_in_package --dir pkgs/app/ unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkgs/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-90: uses a base directory containing a space as one path"
          _make_files "my app/__tests__/unit/a.spec.dart"
          When call _main_in_package --dir 'my app' unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/my app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # --dir without a test type word: the type is all
  Describe "Given: specs of each test type in the current directory and in pkg/"
    BeforeEach '_make_typed_specs' '_make_files pkg/__tests__/{unit,functional,integration,e2e}/a.spec.dart'

    Describe "When: main is called with --dir and no test type word"
      Describe "Then: [N-013-02][T-01-01] - runs the specs of the four types below the base directory"
        It "[Normal] T-WDV-RDT-91: runs the four types below the base directory only"
          When call _main_in_package --dir pkg
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,functional,integration,unit}/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-92: applies --system to the --dir run as --preset system"
          When call _main_in_package --system --dir pkg
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/{e2e,functional,integration,unit}/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-93: passes the other options after the spec files, unchanged and in order"
          When call _main_in_package --dir pkg --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,functional,integration,unit}/a.spec.dart --name foo -r expanded)"
        End
      End
    End
  End

  # --dir: a word that only resembles a test type does not select a type
  Describe "Given: a unit and an e2e spec below a --dir base directory"
    BeforeEach '_make_files pkg/__tests__/{unit,e2e}/a.spec.dart'

    Describe "When: main is called with --dir and a word that resembles a type"
      Describe "Then: [N-013-02][T-01-02] - takes the type as all and passes the word through"
        It "[Edge] T-WDV-RDT-94: passes units after the specs of all types"
          When call _main_in_package --dir pkg units
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,unit}/a.spec.dart units)"
        End
      End
    End
  End

  # Without --dir, the specs under the top-level poc/ are not searched
  Describe "Given: a package directory with specs under the top-level poc/ and elsewhere"
    Describe "When: main is called with a test type and no --dir"
      Describe "Then: [N-013-03][T-01-01] - leaves out the specs under the top-level poc/"
        It "[Normal] T-WDV-RDT-95: passes only the unit spec outside poc/"
          _make_files packages/core/__tests__/unit/a.spec.dart poc/windows/w1/__tests__/unit/p.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./packages/core/__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-96: passes none of the specs under poc/ for all"
          _make_typed_specs
          _make_files poc/windows/w1/__tests__/{unit,functional,integration,e2e}/p.spec.dart
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/{e2e,functional,integration,unit}/a.spec.dart)"
        End
      End
    End
  End

  # Without --dir, a __tests__ directory directly below poc/ is left out too
  Describe "Given: a package directory with a unit spec in poc/__tests__/unit/"
    Describe "When: main is called with unit and no --dir"
      Describe "Then: [N-013-03][T-01-02] - leaves out the spec directly below poc/"
        It "[Edge] T-WDV-RDT-97: passes only the spec outside poc/"
          _make_files __tests__/unit/a.spec.dart poc/__tests__/unit/p.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # --dir selects the specs under poc/: the poc/ exclusion applies only without --dir
  Describe "Given: a package directory with specs under poc/"
    Describe "When: main is called with --dir on or above poc/"
      Describe "Then: [N-013-04][T-01-01] - runs the specs under poc/"
        It "[Normal] T-WDV-RDT-98: runs the spec under poc/ for --dir poc"
          _make_files poc/__tests__/unit/a.spec.dart
          When call _main_in_package --dir poc unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/poc"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-99: runs the specs under poc/ and outside it for --dir ."
          _make_files __tests__/unit/a.spec.dart poc/__tests__/unit/b.spec.dart
          When call _main_in_package --dir . unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./poc/__tests__/unit/b.spec.dart)"
        End
      End
    End
  End

  # --dir below poc/ excludes nothing
  Describe "Given: a package directory with a unit spec in poc/windows/"
    Describe "When: main is called with --dir below poc/"
      Describe "Then: [N-013-04][T-01-02] - runs the specs below that directory"
        It "[Edge] T-WDV-RDT-100: runs the spec for --dir poc/windows"
          _make_files poc/windows/__tests__/unit/a.spec.dart
          When call _main_in_package --dir poc/windows unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/poc/windows"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Without --dir and a type word: one dart test in the current directory, no spec search
  Describe "Given: a package directory with packages in poc/p/ and pkg/"
    BeforeEach '_make_files poc/p/pubspec.yaml poc/p/__tests__/unit/a.spec.dart pkg/pubspec.yaml pkg/__tests__/unit/b.spec.dart'
    get_filelist() { _search_spy; }
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: main is called without --dir and a type word"
      Describe "Then: [N-013-05][T-01-01] - passes the arguments to one dart test in the current directory"
        It "[Normal] T-WDV-RDT-101: passes options and a test path unchanged and in order"
          When call _main_in_package --name foo -r expanded test/a_test.dart
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --name foo -r expanded test/a_test.dart)"
        End

        It "[Normal] T-WDV-RDT-102: turns --system into --preset system for the single run"
          When call _main_in_package -r expanded --system test/a_test.dart
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system -r expanded test/a_test.dart)"
        End
      End

      Describe "Then: [N-013-05][T-01-02] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-103: returns 65 for a failing dart test without --dir and a type word"
          _DART_EXIT=65
          When call _main_in_package test/a_test.dart
          The status should equal 65
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test test/a_test.dart)"
        End
      End
    End

    Describe "When: main is called with no arguments"
      Describe "Then: [N-013-05][T-01-03] - runs one dart test without a spec search"
        It "[Edge] T-WDV-RDT-104: runs dart test once with no further arguments"
          When call _main_in_package
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test)"
        End
      End
    End
  End


  # --dir without a value is rejected by the parser before dart runs
  Describe "Given: a dart stub and no --dir value"
    Describe "When: main is called with --dir as the last argument"
      Describe "Then: [N-013-06][T-01-01] - reports the parse error and does not run dart test"
        It "[Error] T-WDV-RDT-105: returns 1 with the parser message on stderr for a trailing --dir"
          When call main --dir
          The status should equal 1
          The stderr should equal "Error: --dir requires a value"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with an empty --dir value"
      Describe "Then: [N-013-06][T-01-02] - reports the parse error and does not run dart test"
        It "[Edge] T-WDV-RDT-106: returns 1 with the parser message on stderr for --dir \"\""
          When call main --dir ""
          The status should equal 1
          The stderr should equal "Error: --dir requires a value"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End


  # --dir naming no directory is rejected before the spec search and dart
  Describe "Given: a package directory with a unit spec and no directory at the --dir path"
    BeforeEach '_make_files __tests__/unit/a.spec.dart'

    Describe "When: main is called with --dir and a test type"
      Describe "Then: [N-013-07][T-01-01] - reports an error and does not run dart test"
        It "[Error] T-WDV-RDT-107: returns 1 when nothing exists at the --dir path"
          When call _main_in_package --dir missing unit
          The status should equal 1
          The stderr should start with "Error: "
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Error] T-WDV-RDT-108: returns 1 when the --dir path is a regular file"
          _make_files afile
          When call _main_in_package --dir afile unit
          The status should equal 1
          The stderr should start with "Error: "
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with --dir and no test type word"
      Describe "Then: [N-013-07][T-01-01] - reports an error and does not run dart test"
        It "[Error] T-WDV-RDT-109: returns 1 when nothing exists at the --dir path"
          When call _main_in_package --dir missing
          The status should equal 1
          The stderr should start with "Error: "
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End


  # Without --dir, only the top-level poc/ is left out, not other directories named like it
  Describe "Given: a package directory with a unit spec in a directory named like poc/"
    Describe "When: main is called with unit and no --dir"
      Describe "Then: [N-013-08][T-01-01] - runs the spec outside the top-level poc/"
        It "[Edge] T-WDV-RDT-110: runs the spec under a nested directory named poc"
          _make_files lib/poc/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./lib/poc/__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-111: runs the spec under a directory whose name only starts with poc"
          _make_files pocket/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./pocket/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End


  # --dir: the directories left out of the spec search stay left out below the base directory
  Describe "Given: a --dir base directory with specs under .dart_tool or node_modules"
    Describe "When: main is called with --dir and unit"
      Describe "Then: [N-013-09][T-01-01] - runs dart test without those specs"
        It "[Edge] T-WDV-RDT-112: ignores the specs under .dart_tool for --dir pkg"
          _make_files pkg/__tests__/unit/a.spec.dart pkg/.dart_tool/__tests__/unit/x.spec.dart
          When call _main_in_package --dir pkg unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-113: ignores the specs under node_modules for --dir pkg"
          _make_files pkg/__tests__/unit/a.spec.dart pkg/node_modules/dep/__tests__/unit/x.spec.dart
          When call _main_in_package --dir pkg unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-114: ignores the specs under .dart_tool for --dir poc"
          _make_files poc/__tests__/unit/a.spec.dart poc/.dart_tool/__tests__/unit/x.spec.dart
          When call _main_in_package --dir poc unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/poc"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-115: ignores the specs under node_modules for --dir poc"
          _make_files poc/__tests__/unit/a.spec.dart poc/node_modules/dep/__tests__/unit/x.spec.dart
          When call _main_in_package --dir poc unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR/poc"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End


  # A test type run without any spec file is reported, with --dir and with the poc/ exclusion
  Describe "Given: a --dir base directory with a Dart test file and no spec file"
    BeforeEach '_make_files pkg/test/a_test.dart'

    Describe "When: main is called with --dir and unit"
      Describe "Then: [N-013-10][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-116: reports that unit has no spec files below the base directory"
          When call _main_in_package --dir pkg unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End

    Describe "When: main is called with --dir and no test type word"
      Describe "Then: [N-013-10][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-117: reports that all has no spec files below the base directory"
          When call _main_in_package --dir pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End


  # Specs left out by the poc/ exclusion do not count
  Describe "Given: a package directory whose only unit spec is under the top-level poc/"
    Describe "When: main is called with unit and no --dir"
      Describe "Then: [N-013-10][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Edge] T-WDV-RDT-118: reports that unit has no spec files outside poc/"
          _make_files poc/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End
End
