#!/usr/bin/env bash
# src: runners/run-dart-test.sh
# @(#) : dart test runner
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

set -euo pipefail

# Initialize directory variables
# shellcheck source=runners/libs/init-vars.lib.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/libs/init-vars.lib.sh"

# load argument parser library
# shellcheck source=runners/libs/args.lib.sh disable=SC1091
. "${_AGLA_LIB_DIR}/args.lib.sh"

# load file list library
# shellcheck source=runners/libs/get-filelist.lib.sh disable=SC1091
. "${_AGLA_LIB_DIR}/get-filelist.lib.sh"

#
# @description Run `dart test` on this shell, in the current directory.
#              --system is consumed and becomes "--preset system", once however often it is
#              given. When the first remaining argument is exactly unit, functional,
#              integration or e2e, it is replaced by the *.spec.dart files below
#              __tests__/<type>/ directories, in LC_ALL=C order. all stands for the specs
#              of these four types, as one list in the same order.
#              Every other argument is passed through unchanged and in order.
#              A test type without any spec file is reported, and dart test is not run
# @arg $@ Command line arguments
# @stderr "Error: <message>" when the arguments cannot be parsed
# @stderr "Warning: No spec files found for test type '<type>'" when no spec file matches the type
# @exitcode 0 No spec file matches the test type. dart test is not run
# @exitcode 1 The arguments cannot be parsed. dart test is not run
# @exitcode * The status of get_filelist when the spec search fails. dart test is not run
# @exitcode * Otherwise, the exit code of dart test
#
main() {
  args_init
  args_flag SYSTEM --system
  args_passthrough
  parse_args "$@" || {
    echo "Error: ${ARGS_ERROR}" >&2
    return 1
  }

  local -a preset=()
  if [[ ${OPTIONS[SYSTEM]} == true ]]; then
    preset=(--preset system)
  fi

  local -a rest=("${ARGS_REST[@]+"${ARGS_REST[@]}"}") specs=()
  if [[ ${rest[0]:-} == @(unit|functional|integration|e2e|all) ]]; then
    local found types=${rest[0]}
    if [[ $types == all ]]; then
      types='(unit|functional|integration|e2e)'
    fi
    found=$(get_filelist . '*.spec.dart' "[/]__tests__/${types}/") || return
    if [[ -z $found ]]; then
      echo "Warning: No spec files found for test type '${rest[0]}'" >&2
      return 0
    fi
    found=$(LC_ALL=C sort <<< "$found")
    mapfile -t specs <<< "$found"
    rest=("${rest[@]:1}")
  fi

  dart test "${preset[@]+"${preset[@]}"}" "${specs[@]+"${specs[@]}"}" "${rest[@]+"${rest[@]}"}"
}

# Execute main only if script is run directly (not sourced)
if [[ ${BASH_SOURCE[0]} == "${0}" ]]; then
  main "$@"
fi
