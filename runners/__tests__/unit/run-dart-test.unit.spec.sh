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
    End

    Describe "When: main is called with all or system"
      Describe "Then: [N-010-04][T-01-03] - passes the word through without a spec search"
        It "[Edge] T-WDV-RDT-46: passes all"
          When call _main_in_package all
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test all)"
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The stderr should equal ""
        End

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
    End

    Describe "When: main is called with --system all and dart test fails"
      Describe "Then: [N-010-04][T-01-05] - returns the exit code of dart test"
        It "[Error] T-WDV-RDT-50: returns 65 for a failing dart test after --system all"
          _DART_EXIT=65
          When call _main_in_package --system all
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system all)"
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
End
