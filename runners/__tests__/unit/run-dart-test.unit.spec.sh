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
  # @description Run the runner as a script from the package directory, with the stub of `dart`
  #              that fails by package and everything it uses exported. Used by the package
  #              failure script case
  # @arg $@ Arguments of the runner
  # @exitcode Exit code of the runner
  #
  _run_script_by_package() {
    export -f _dart_by_package _dart_append
    export _DART_EXIT_a _DART_EXIT_b
    _run_in_package "$@"
  }

  #
  # @description Copy the runner and its libraries into the package directory, so that it can be
  #              started by a bare relative path, and make a decoy directory that holds the same
  #              relative library directory. Used by the CDPATH cases
  # @noargs
  # @exitcode 0 on success
  #
  _make_runner_copy_and_decoy() {
    mkdir -p "${_PKG_DIR}/runners/libs" "${_TEST_DIR}/decoy/runners/libs"
    cp "${SHELLSPEC_PROJECT_ROOT}/runners/run-dart-test.sh" "${_PKG_DIR}/runners/"
    cp "${SHELLSPEC_PROJECT_ROOT}"/runners/libs/*.lib.sh "${_PKG_DIR}/runners/libs/"
  }

  #
  # @description Run the copied runner from the package directory by a bare relative path, with
  #              CDPATH naming the decoy and the stubs of `dart` exported. Used by the CDPATH
  #              script cases
  # @arg $@ Arguments of the runner
  # @exitcode Exit code of the runner
  #
  _run_copy_with_cdpath() {
    (
      cd "$_PKG_DIR" || exit 1
      export -f dart _dart_append
      export _DART_ARGS_FILE _DART_PWD_FILE _DART_EXIT
      CDPATH="${_TEST_DIR}/decoy" bash runners/run-dart-test.sh "$@"
    )
  }

  #
  # @description Call main() from the package directory with CDPATH exported, naming a decoy
  #              directory that holds a unit spec below app/. Used by the CDPATH directory cases
  # @arg $@ Arguments of main
  # @exitcode Exit code of main
  #
  _main_with_cdpath() {
    (
      export CDPATH="${_TEST_DIR}/decoy"
      _main_in_package "$@"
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
  # @description Run the specs by package with the package directory as the current directory,
  #              without main(). Used by the backslash cases, whose paths main() does not take
  #              as files outside Git Bash
  # @arg $@ Spec paths
  # @exitcode Exit code of _run_by_package
  #
  _run_specs_in_package() {
    (
      cd "$_PKG_DIR" || exit 1
      _run_by_package "$@"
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
  # @description Stub of `dart` that appends each call to the records and fails by package: the
  #              exit code is _DART_EXIT_<name of the current directory>. Used by the package
  #              failure cases
  # @arg $@ Arguments given to dart
  # @exitcode ${_DART_EXIT_<name>}, 0 when unset
  #
  _dart_by_package() {
    local name=_DART_EXIT_${PWD##*/}
    _DART_EXIT=${!name:-0} _dart_append "$@"
  }

  #
  # @description Make the packages a/, b/ and c/ below the package directory, each with one unit
  #              spec. Used by the package failure cases
  # @noargs
  # @exitcode 0 on success
  #
  _make_three_packages() {
    _make_files {a,b,c}/pubspec.yaml {a,b,c}/__tests__/unit/a.spec.dart
  }

  #
  # @description Print the directories recorded when each of a/, b/ and c/ runs once, in order
  # @noargs
  # @stdout One directory per line
  #
  _three_dirs() {
    printf '%s\n' "$_PKG_DIR"/{a,b,c}
  }

  #
  # @description Print the arguments recorded when each of a/, b/ and c/ runs its unit spec
  # @noargs
  # @stdout One argument per line
  #
  _three_runs() {
    local -a run=(test ./__tests__/unit/a.spec.dart)
    _lines "${run[@]}" "${run[@]}" "${run[@]}"
  }

  #
  # @description Remove pubspec.yaml of the package directory, for the cases whose current
  #              directory is not a package
  # @noargs
  # @exitcode 0 on success
  #
  _remove_root_pubspec() {
    rm "${_PKG_DIR}/pubspec.yaml"
  }

  #
  # @description Make the temporary directory of a case, with a package directory holding
  #              pubspec.yaml, and set the paths of the records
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
    # The current directory of a case is a Dart package
    : > "${_PKG_DIR}/pubspec.yaml"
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

  # Directory argument: the specs are searched below the directory right after the type word
  Describe "Given: a package directory with specs below and outside app/"
    BeforeEach '_make_files app/__tests__/{unit,functional,integration,e2e}/a.spec.dart __tests__/unit/outside.spec.dart'

    Describe "When: main is called with a test type and a directory"
      Describe "Then: [N-016-01][T-01-01] - runs dart test in the current directory with the specs below it"
        It "[Normal] T-WDV-RDT-119: passes only the unit specs below the directory"
          When call _main_in_package unit app
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-120: passes the specs of the four types below the directory for all"
          When call _main_in_package all app
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/{e2e,functional,integration,unit}/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-121: finds the specs at every depth below a multi-segment directory"
          _make_files pkgs/app/__tests__/unit/a.spec.dart pkgs/app/lib/__tests__/unit/sub/b.spec.dart
          When call _main_in_package unit pkgs/app
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./pkgs/app/__tests__/unit/a.spec.dart ./pkgs/app/lib/__tests__/unit/sub/b.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-122: puts --preset system before the specs and other arguments after them"
          When call _main_in_package --system unit app --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./app/__tests__/unit/a.spec.dart --name foo -r expanded)"
        End

        It "[Normal] T-WDV-RDT-123: takes the directory that follows --system after the type"
          When call _main_in_package unit --system app
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./app/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Directory argument: a failure of dart test or of the spec search reaches the caller
  Describe "Given: a unit spec below app/ and a dart stub that fails"
    BeforeEach '_make_files app/__tests__/unit/a.spec.dart'

    Describe "When: main is called with unit and a directory"
      Describe "Then: [N-016-01][T-01-02] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-124: returns 65 for a failing dart test in a directory run"
          _DART_EXIT=65
          When call _main_in_package unit app
          The status should equal 65
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  Describe "Given: a directory app/ and a rg stub that fails"
    BeforeEach '_make_files app/__tests__/unit/a.spec.dart'
    rg() { return 2; }

    Describe "When: main is called with unit and a directory"
      Describe "Then: [N-016-01][T-01-02] - reports the search failure and does not run dart test"
        It "[Error] T-WDV-RDT-125: returns the rg exit status without calling dart"
          When call _main_in_package unit app
          The status should equal 2
          The stderr should start with "Error: rg --files"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Directory argument: the spellings of the directory, and what is left out below it
  Describe "Given: a package directory with specs to be selected by a directory"
    Describe "When: main is called with a test type and a directory"
      Describe "Then: [N-016-01][T-01-03] - selects the specs below that directory"
        It "[Edge] T-WDV-RDT-126: runs the specs under poc/ when poc is given"
          _make_files poc/__tests__/unit/a.spec.dart poc/windows/w1/__tests__/e2e/b.spec.dart
          When call _main_in_package all poc
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./poc/__tests__/unit/a.spec.dart ./poc/windows/w1/__tests__/e2e/b.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-127: gives ./ paths for . and includes poc/"
          _make_files __tests__/unit/a.spec.dart poc/__tests__/unit/b.spec.dart
          When call _main_in_package unit .
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./poc/__tests__/unit/b.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-128: leaves out .dart_tool and node_modules below the directory"
          _make_files poc/__tests__/unit/a.spec.dart poc/.dart_tool/__tests__/unit/x.spec.dart poc/node_modules/dep/__tests__/unit/x.spec.dart
          When call _main_in_package unit poc
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./poc/__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-129: gives no doubled / for a directory with a trailing slash"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package unit app/
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-130: gives no repeated ./ for a directory written with a leading ./"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package unit ./app
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-131: passes a spec path below a directory containing a space as one argument"
          _make_files "my app/__tests__/unit/a.spec.dart"
          When call _main_in_package unit "my app"
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "./my app/__tests__/unit/a.spec.dart")"
        End

        It "[Edge] T-WDV-RDT-132: consumes only one directory and passes the next through"
          _make_files app/__tests__/unit/a.spec.dart pkg/__tests__/unit/b.spec.dart
          When call _main_in_package unit app pkg
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart pkg)"
        End

        It "[Edge] T-WDV-RDT-141: gives package-relative paths for an absolute directory"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package unit "${_PKG_DIR}/app"
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End

        # WSL has no drive letters: "C:" is an ordinary directory name there, which fixes the spelling only
        It "[Edge] T-WDV-RDT-142: runs a directory that starts with a drive letter in its package"
          _make_files C:/app/pubspec.yaml C:/app/__tests__/unit/a.spec.dart
          When call _main_in_package unit C:/app
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/C:/app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # File argument: the file right after the type word is run alone
  Describe "Given: a package directory with two unit specs"
    BeforeEach '_make_files __tests__/unit/{a,b}.spec.dart'
    get_filelist() { _search_spy; }

    Describe "When: main is called with a test type and a file"
      Describe "Then: [N-016-02][T-01-01] - runs that file alone, without a spec search"
        It "[Normal] T-WDV-RDT-133: passes only the given spec file, in the current directory"
          When call _main_in_package unit __tests__/unit/a.spec.dart
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  Describe "Given: a package directory with files that can be named as the file argument"
    Describe "When: main is called with a test type and a file"
      Describe "Then: [N-016-02][T-01-01] - runs that file alone, without a warning"
        It "[Normal] T-WDV-RDT-134: runs only the given file in place of the specs of the four types"
          _make_typed_specs
          When call _main_in_package all __tests__/unit/a.spec.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-135: runs a file that is not a spec of the type without a warning"
          _make_files test/a_test.dart
          When call _main_in_package unit test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./test/a_test.dart)"
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-136: runs a named file under the top-level poc/"
          _make_files poc/windows/w1/__tests__/unit/p.spec.dart
          When call _main_in_package unit poc/windows/w1/__tests__/unit/p.spec.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./poc/windows/w1/__tests__/unit/p.spec.dart)"
          The stderr should equal ""
        End
      End

      Describe "Then: [N-016-02][T-01-02] - places the other arguments around the file"
        It "[Normal] T-WDV-RDT-137: puts --preset system before the file when --system follows it"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit __tests__/unit/a.spec.dart --system
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-138: passes the other arguments after the file, unchanged and in order"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit __tests__/unit/a.spec.dart --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart --name foo -r expanded)"
        End
      End

      Describe "Then: [N-016-02][T-01-03] - keeps the file path as one argument"
        It "[Edge] T-WDV-RDT-139: passes a file path containing a space as one argument"
          _make_files "test/two words_test.dart"
          When call _main_in_package unit "test/two words_test.dart"
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test "./test/two words_test.dart")"
        End
      End
    End

    Describe "When: main is called with a file that is not right after the type word"
      Describe "Then: [N-016-02][T-01-04] - searches the specs of the type"
        It "[Edge] T-WDV-RDT-140: passes the later file through after the specs"
          _make_files __tests__/unit/a.spec.dart test/a_test.dart
          When call _main_in_package unit --name test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart --name test/a_test.dart)"
        End
      End
    End
  End

  # Without a directory argument, the specs under the top-level poc/ are not searched
  Describe "Given: a package directory with specs under the top-level poc/ and elsewhere"
    Describe "When: main is called with a test type and no directory"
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

  # Without a directory argument, a __tests__ directory directly below poc/ is left out too
  Describe "Given: a package directory with a unit spec in poc/__tests__/unit/"
    Describe "When: main is called with unit and no directory"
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

  # Without a type word: one dart test in the current directory, no spec search
  Describe "Given: a package directory with packages in poc/p/ and pkg/"
    BeforeEach '_make_files poc/p/pubspec.yaml poc/p/__tests__/unit/a.spec.dart pkg/pubspec.yaml pkg/__tests__/unit/b.spec.dart'
    get_filelist() { _search_spy; }
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: main is called without a type word"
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
        It "[Error] T-WDV-RDT-103: returns 65 for a failing dart test without a type word"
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

  # Without a directory argument, only the top-level poc/ is left out, not other directories named like it
  Describe "Given: a package directory with a unit spec in a directory named like poc/"
    Describe "When: main is called with unit and no directory"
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

  # Specs left out by the poc/ exclusion do not count
  Describe "Given: a package directory whose only unit spec is under the top-level poc/"
    Describe "When: main is called with unit and no directory"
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

  # Spec path argument: an argument that is not a file or directory right after the type word stays as it is
  Describe "Given: a package directory and arguments that are not a spec path"
    Describe "When: main is called with a test type and such arguments"
      Describe "Then: [N-016-03][T-01-01] - passes them through after the searched spec files"
        It "[Normal] T-WDV-RDT-143: passes a missing path through and searches the current directory without poc/"
          _make_files __tests__/unit/a.spec.dart pkg/lib/__tests__/unit/sub/b.spec.dart poc/__tests__/unit/p.spec.dart
          When call _main_in_package unit test/missing_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./pkg/lib/__tests__/unit/sub/b.spec.dart test/missing_test.dart)"
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-144: passes --dir and its value through although the value is a directory"
          _make_files __tests__/unit/a.spec.dart app/__tests__/unit/b.spec.dart
          When call _main_in_package unit --dir app
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./app/__tests__/unit/b.spec.dart --dir app)"
          The stderr should equal ""
        End

        It "[Normal] T-WDV-RDT-145: keeps a missing path and options in order after --preset system and the specs"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package --system unit test/missing_test.dart -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart test/missing_test.dart -r expanded)"
        End
      End

      Describe "Then: [N-016-03][T-01-02] - takes nothing as a spec path at the limits of the position and value"
        It "[Edge] T-WDV-RDT-146: passes an empty argument after the type word through as one argument"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit ""
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart "")"
          The stderr should equal ""
        End

        It "[Edge] T-WDV-RDT-147: searches the specs when an existing file is not right after the type word"
          _make_files __tests__/unit/a.spec.dart test/a_test.dart
          When call _main_in_package unit --name foo test/a_test.dart
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart --name foo test/a_test.dart)"
        End
      End
    End
  End

  # Without a type word, no argument is a spec path: one dart test in the current directory, no spec search
  Describe "Given: a package directory and a spy of the spec search, without a type word"
    get_filelist() { _search_spy; }
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: main is called with a path and no type word"
      Describe "Then: [N-016-03][T-01-03] - passes the path through without a spec search"
        It "[Normal] T-WDV-RDT-148: passes an existing directory through"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package app
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test app)"
        End

        It "[Normal] T-WDV-RDT-149: passes an existing file through"
          _make_files __tests__/unit/{a,b}.spec.dart
          When call _main_in_package __tests__/unit/a.spec.dart
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test __tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-150: turns --system into --preset system before an existing directory"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package --system app
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system app)"
        End
      End
    End

    Describe "When: main is called with --dir, which is not a runner option"
      Describe "Then: [N-016-03][T-01-04] - passes it through and reports no error"
        It "[Error] T-WDV-RDT-151: passes a trailing --dir without a value through"
          When call _main_in_package --dir
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --dir)"
          The stderr should equal ""
        End

        It "[Error] T-WDV-RDT-152: passes --dir and its empty value through"
          When call _main_in_package --dir ""
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --dir "")"
          The stderr should equal ""
        End

        It "[Error] T-WDV-RDT-153: passes --dir and its value through without a spec search"
          _make_files app/__tests__/unit/a.spec.dart
          When call _main_in_package --dir app
          The status should equal 0
          The path "$_SEARCH_CALLED_FILE" should not be exist
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --dir app)"
          The stderr should equal ""
        End
      End
    End
  End

  # Directory argument: a directory without a spec of the type is reported, although specs exist outside it
  Describe "Given: a directory pkg/ without a spec of the type, and specs outside it"
    Describe "When: main is called with a test type and pkg"
      Describe "Then: [N-016-04][T-01-01] - warns, returns 0 and does not run dart test"
        It "[Normal] T-WDV-RDT-154: reports that unit has no spec files below the directory"
          _make_files pkg/test/a_test.dart __tests__/unit/a.spec.dart other/__tests__/unit/b.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-155: reports that all has no spec files below the directory"
          _make_files pkg/test/a_test.dart __tests__/{unit,functional,integration,e2e}/a.spec.dart
          When call _main_in_package all pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'all'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-156: reports no spec files when only another type is below the directory"
          _make_files pkg/__tests__/e2e/a.spec.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End

      Describe "Then: [N-016-04][T-01-02] - warns the same way with other arguments and with --system"
        It "[Normal] T-WDV-RDT-157: reports no spec files when other arguments follow the directory"
          _make_files pkg/test/a_test.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg --name foo
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-158: reports no spec files with --system before the type"
          _make_files pkg/test/a_test.dart __tests__/unit/a.spec.dart
          When call _main_in_package --system unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Normal] T-WDV-RDT-159: reports no spec files with --system after the directory"
          _make_files pkg/test/a_test.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg --system
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End

      Describe "Then: [N-016-04][T-01-03] - warns for a directory that holds nothing that counts as a spec"
        It "[Edge] T-WDV-RDT-160: reports an empty directory"
          mkdir -p "${_PKG_DIR}/pkg"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-161: ignores a spec file outside any __tests__/<type>/ directory"
          _make_files pkg/lib/a.spec.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-162: ignores a Dart file that is not *.spec.dart"
          _make_files pkg/__tests__/unit/a_test.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-163: ignores a spec that exists only under .dart_tool"
          _make_files pkg/.dart_tool/__tests__/unit/a.spec.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End

        It "[Edge] T-WDV-RDT-164: ignores a spec that exists only under node_modules"
          _make_files pkg/node_modules/p/__tests__/unit/a.spec.dart __tests__/unit/a.spec.dart
          When call _main_in_package unit pkg
          The status should equal 0
          The stderr should equal "Warning: No spec files found for test type 'unit'"
          The path "$_DART_ARGS_FILE" should not be exist
        End
      End
    End
  End

  # Package runs: a test type run calls dart test once per package, inside that package
  Describe "Given: a current directory without pubspec.yaml, with packages below it"
    BeforeEach '_remove_root_pubspec'
    # Every run is appended, so that the records show the runs in order
    dart() { _dart_append "$@"; }

    Describe "When: main is called with a test type"
      Describe "Then: [N-017-01][T-01-01] - runs the searched specs once per package, inside that package"
        It "[Normal] T-WDV-RDT-165: runs in the package of a subdirectory"
          _make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-166: runs two packages one after the other"
          _make_files {a,b}/pubspec.yaml {a,b}/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR"/{a,b})"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-167: puts all specs of a package into one run, sorted"
          _make_files pkg/pubspec.yaml pkg/lib/__tests__/unit/b.spec.dart pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./lib/__tests__/unit/b.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a directory"
      Describe "Then: [N-017-01][T-01-02] - groups the specs below the directory by package"
        It "[Normal] T-WDV-RDT-169: runs each package below the directory, and no other"
          _make_files {apps/a,apps/b,other}/pubspec.yaml {apps/a,apps/b,other}/__tests__/unit/a.spec.dart
          When call _main_in_package unit apps
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR"/apps/{a,b})"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-170: finds the package above a directory argument"
          _make_files pkg/pubspec.yaml pkg/lib/__tests__/unit/a.spec.dart
          When call _main_in_package unit pkg/lib
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./lib/__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-171: makes the paths of an absolute directory package-relative"
          _make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit "${_PKG_DIR}/pkg"
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a file"
      Describe "Then: [N-017-01][T-01-03] - runs the file in its package"
        It "[Normal] T-WDV-RDT-172: runs a file of a nested package inside that package"
          _make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit pkg/__tests__/unit/a.spec.dart
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-174: makes an absolute file path package-relative"
          _make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart
          When call _main_in_package unit "${_PKG_DIR}/pkg/__tests__/unit/a.spec.dart"
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and other arguments"
      Describe "Then: [N-017-01][T-01-04] - applies --system and the other arguments to every run"
        It "[Normal] T-WDV-RDT-175: puts --preset system before the specs of every run"
          _make_files {a,b}/pubspec.yaml {a,b}/__tests__/unit/a.spec.dart
          When call _main_in_package --system unit
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test --preset system ./__tests__/unit/a.spec.dart test --preset system ./__tests__/unit/a.spec.dart)"
        End

        It "[Normal] T-WDV-RDT-176: puts the other arguments after the specs of every run"
          _make_files {a,b}/pubspec.yaml {a,b}/__tests__/unit/a.spec.dart
          When call _main_in_package unit --name foo -r expanded
          The status should equal 0
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart --name foo -r expanded test ./__tests__/unit/a.spec.dart --name foo -r expanded)"
        End
      End
    End

    Describe "When: main is called with a test type at the boundaries of grouping"
      Describe "Then: [N-017-01][T-01-05] - keeps package order, grouping and paths"
        It "[Edge] T-WDV-RDT-177: orders packages by package path, not by spec path"
          _make_files {app,app-x}/pubspec.yaml {app,app-x}/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR"/app "$_PKG_DIR"/app-x)"
        End

        It "[Edge] T-WDV-RDT-178: orders packages in LC_ALL=C order"
          _make_files {a,B}/pubspec.yaml {a,B}/__tests__/unit/a.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR"/B "$_PKG_DIR"/a)"
        End

        It "[Edge] T-WDV-RDT-180: handles a package directory containing a space"
          _make_files "my app/pubspec.yaml" "my app/__tests__/unit/a.spec.dart"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/my app"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called without a type word"
      Describe "Then: [N-017-01][T-01-05] - runs one dart test in the current directory"
        It "[Edge] T-WDV-RDT-182: does not move into a package without a type word"
          _make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart
          When call _main_in_package pkg/__tests__/unit/a.spec.dart
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test pkg/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Package runs: the current directory is a package itself
  Describe "Given: a current directory that is a package, with packages below it"
    # Every run is appended, so that the records show the runs in order
    dart() { _dart_append "$@"; }

    Describe "When: main is called with a test type"
      Describe "Then: [N-017-01][T-01-01] - runs the searched specs once per package, inside that package"
        It "[Normal] T-WDV-RDT-168: takes the nearest ancestor with pubspec.yaml"
          _make_files __tests__/unit/a.spec.dart pkg/pubspec.yaml pkg/lib/__tests__/unit/b.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR" "${_PKG_DIR}/pkg")"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart test ./lib/__tests__/unit/b.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a file"
      Describe "Then: [N-017-01][T-01-03] - runs the file in its package"
        It "[Normal] T-WDV-RDT-173: prefixes ./ to a file of the current directory package"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit __tests__/unit/a.spec.dart
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type at the boundaries of grouping"
      Describe "Then: [N-017-01][T-01-05] - keeps package order, grouping and paths"
        It "[Edge] T-WDV-RDT-179: keeps one run when a nested package sorts between the specs of its parent"
          _make_files __tests__/unit/a.spec.dart pkg/pubspec.yaml pkg/__tests__/unit/b.spec.dart z/__tests__/unit/c.spec.dart
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(printf '%s\n' "$_PKG_DIR" "${_PKG_DIR}/pkg")"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart ./z/__tests__/unit/c.spec.dart test ./__tests__/unit/b.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a file written with ./"
      Describe "Then: [N-017-01][T-01-05] - keeps one ./ on the file"
        It "[Edge] T-WDV-RDT-181: does not double ./ on a file argument written with it"
          _make_files __tests__/unit/a.spec.dart
          When call _main_in_package unit ./__tests__/unit/a.spec.dart
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Package runs: a failing package does not stop the later ones
  Describe "Given: packages a/, b/ and c/ and a dart stub that fails by package"
    BeforeEach '_make_three_packages'
    dart() { _dart_by_package "$@"; }

    Describe "When: main is called with a test type and every package run succeeds"
      Describe "Then: [N-017-02][T-01-01] - returns 0"
        It "[Normal] T-WDV-RDT-183: runs the three packages and returns 0"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$(_three_dirs)"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_three_runs)"
        End
      End
    End

    Describe "When: main is called with a test type and a package run fails"
      Describe "Then: [N-017-02][T-01-02] - runs the later packages and returns the first failing exit code"
        It "[Error] T-WDV-RDT-184: returns 65 and runs b/ and c/ when a/ fails"
          _DART_EXIT_a=65
          When call _main_in_package unit
          The status should equal 65
          The contents of file "$_DART_PWD_FILE" should equal "$(_three_dirs)"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_three_runs)"
        End

        It "[Error] T-WDV-RDT-185: returns the code of a/, not of b/, when both fail"
          _DART_EXIT_a=65
          _DART_EXIT_b=79
          When call _main_in_package unit
          The status should equal 65
          The contents of file "$_DART_PWD_FILE" should equal "$(_three_dirs)"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_three_runs)"
        End
      End
    End

    Describe "When: main is called with a test type and only the last package run fails"
      Describe "Then: [N-017-02][T-01-03] - keeps the exit code of the last run"
        It "[Edge] T-WDV-RDT-186: returns 79 when only c/ fails"
          _DART_EXIT_c=79
          When call _main_in_package unit
          The status should equal 79
          The contents of file "$_DART_PWD_FILE" should equal "$(_three_dirs)"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_three_runs)"
        End
      End
    End

    Describe "When: the script is executed with a test type and package runs fail"
      Describe "Then: [N-017-02][T-01-03] - keeps running under errexit"
        It "[Edge] T-WDV-RDT-187: runs all three packages and exits with the code of a/"
          _DART_EXIT_a=65
          _DART_EXIT_b=79
          When run _run_script_by_package unit
          The status should equal 65
          The contents of file "$_DART_PWD_FILE" should equal "$(_three_dirs)"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_three_runs)"
        End
      End
    End
  End

  # Package runs: a pubspec.yaml above the current directory does not make a package
  Describe "Given: a current directory that is a package, below a directory with pubspec.yaml"
    BeforeEach '_make_files ../pubspec.yaml lib/__tests__/unit/a.spec.dart'
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: main is called with a test type"
      Describe "Then: [N-017-03][T-01-01] - counts the current directory as the package"
        It "[Normal] T-WDV-RDT-188: runs in the current directory, not in its parent"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./lib/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # Package runs: the search of a package stops at the current directory
  Describe "Given: a current directory without pubspec.yaml, below a directory with pubspec.yaml"
    BeforeEach '_remove_root_pubspec' '_make_files ../pubspec.yaml lib/__tests__/unit/a.spec.dart'
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: main is called with a test type"
      Describe "Then: [N-017-03][T-01-02] - runs the spec in the current directory"
        It "[Edge] T-WDV-RDT-189: does not take the parent directory as the package of a searched spec"
          When call _main_in_package unit
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./lib/__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and an absolute file"
      Describe "Then: [N-017-03][T-01-02] - runs the file in the current directory"
        It "[Edge] T-WDV-RDT-190: does not take the parent directory as the package of the file"
          When call _main_in_package unit "${_PKG_DIR}/lib/__tests__/unit/a.spec.dart"
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./lib/__tests__/unit/a.spec.dart)"
        End
      End
    End
  End

  # CDPATH: an exported CDPATH must not redirect any cd of the runner
  Describe "Given: a package directory with a unit spec, and CDPATH naming a decoy directory"
    BeforeEach '_make_files __tests__/unit/a.spec.dart'
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: the script is executed by a relative path"
      BeforeEach '_make_runner_copy_and_decoy'

      Describe "Then: [N-017-04][T-01-01] - searches and runs below the current directory"
        It "[Normal] T-WDV-RDT-191: loads its own libraries and prints nothing"
          When run _run_copy_with_cdpath unit
          The status should equal 0
          The output should equal ""
          The stderr should equal ""
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a directory that CDPATH also holds"
      BeforeEach '_make_files app/__tests__/unit/a.spec.dart ../decoy/app/__tests__/unit/decoy.spec.dart'

      Describe "Then: [N-017-04][T-01-01] - searches and runs below the current directory"
        It "[Normal] T-WDV-RDT-192: takes app/ of the current directory and prints nothing"
          When call _main_with_cdpath unit app
          The status should equal 0
          The output should equal ""
          The stderr should equal ""
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./app/__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: the script is executed by a relative path and dart test fails"
      BeforeEach '_make_runner_copy_and_decoy'

      Describe "Then: [N-017-04][T-01-02] - returns the exit code of dart test unchanged"
        It "[Error] T-WDV-RDT-193: returns 3 for a failing dart test and prints nothing"
          _DART_EXIT=3
          When run _run_copy_with_cdpath unit
          The status should equal 3
          The output should equal ""
          The stderr should equal ""
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: main is called with a test type and a name that is a directory only in CDPATH"
      BeforeEach '_make_files ../decoy/app/__tests__/unit/decoy.spec.dart'

      Describe "Then: [N-017-04][T-01-03] - does not take it as the directory of the search"
        It "[Edge] T-WDV-RDT-194: passes app through after the specs of the current directory"
          When call _main_with_cdpath unit app
          The status should equal 0
          The output should equal ""
          The stderr should equal ""
          The contents of file "$_DART_PWD_FILE" should equal "$_PKG_DIR"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart app)"
        End
      End
    End
  End

  # Backslash paths: a spec written with \ is grouped and run like one written with /
  Describe "Given: a spec of a package below the current directory"
    BeforeEach '_make_files pkg/pubspec.yaml pkg/__tests__/unit/a.spec.dart'
    # Every run is appended, so that a second run changes the records
    dart() { _dart_append "$@"; }

    Describe "When: the spec is run by a relative path written with backslashes"
      Describe "Then: [N-017-01] - runs the spec in its package"
        It "[Normal] T-WDV-RDT-195: takes the package of a relative backslash path"
          When call _run_specs_in_package 'pkg\__tests__\unit\a.spec.dart'
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-196: drops a leading .\\ of a relative backslash path"
          When call _run_specs_in_package '.\pkg\__tests__\unit\a.spec.dart'
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End

    Describe "When: the spec is run by an absolute or .. path written with backslashes"
      Describe "Then: [N-017-01] - runs the spec in its package"
        It "[Normal] T-WDV-RDT-197: takes the package of an absolute backslash path"
          spec="${_PKG_DIR}/pkg/__tests__/unit/a.spec.dart"
          When call _run_specs_in_package "${spec//\//\\}"
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End

        It "[Edge] T-WDV-RDT-198: takes the package of a backslash path with .."
          When call _run_specs_in_package '..\package\pkg\__tests__\unit\a.spec.dart'
          The status should equal 0
          The contents of file "$_DART_PWD_FILE" should equal "${_PKG_DIR}/pkg"
          The contents of file "$_DART_ARGS_FILE" should equal "$(_lines test ./__tests__/unit/a.spec.dart)"
        End
      End
    End
  End
End
