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

# Test type words, as an alternation. The first-argument match and the all filter are built from it
_DART_TEST_TYPES='unit|functional|integration|e2e'

#
# @description List the *.spec.dart files below the __tests__/<type>/ directories of a
#              directory, in LC_ALL=C order. Without a directory, the current directory is
#              searched and the specs below its top-level poc/ are left out
# @arg $1 string Directory of the search, relative or absolute. Empty when not given
# @arg $2 string Test type: one of _DART_TEST_TYPES, or all for all of them
# @stdout Newline-separated spec paths. Below an absolute directory (starting with / or a drive
#         letter X:) they are absolute; otherwise ./-prefixed and relative to the current directory
# @exitcode 0 on success, including when no spec file matches
# @exitcode * The status of get_filelist when the spec search fails
#
_find_specs() {
  local dir=$1 types=$2 found
  if [[ $types == all ]]; then
    types="(${_DART_TEST_TYPES})"
  fi
  found=$(get_filelist "${dir:-.}" '*.spec.dart' "[/]__tests__/${types}/") || return
  if [[ -z $dir ]]; then
    found=$(sed '\|^\./poc/|d' <<< "$found")
  else
    local base prefix
    base=$(_normalize_positive "$dir")
    case $base in
      .) prefix=./ ;;
      /* | [A-Za-z]:*) prefix="${base%/}/" ;;
      *) prefix="./${base%/}/" ;;
    esac
    found=$(_print_prefixed "$prefix" "$found")
  fi
  if [[ -n $found ]]; then
    LC_ALL=C sort <<< "$found"
  fi
}

#
# @description Rewrite a spec path relative to the current directory, with / separators:
#              backslashes are read as /. A path that is absolute or contains ".." is resolved
#              first; one outside the current directory stays absolute
# @arg $1 string Spec path, relative or absolute
# @arg $2 string Physical path of the current directory
# @set REPLY The path, without a leading ./
# @exitcode 0 on success
# @exitcode * The status of cd when the directory of the spec cannot be entered
#
_relative_to_cwd() {
  local path abs
  path=$(to_slash_path "$1")
  REPLY=${path#./}
  _is_outside "$REPLY" || return 0
  abs=$(CDPATH='' cd "${path%/*}/" && pwd -P) || return
  abs="${abs%/}/${path##*/}"
  REPLY=${abs#"${2%/}/"}
}

#
# @description Find the package of a spec: its nearest ancestor directory with pubspec.yaml,
#              not above the current directory
# @arg $1 string Spec path relative to the current directory, without a leading ./
# @set REPLY The package directory; "." when no ancestor below the current directory has one
# @exitcode 0 Always
#
_package_of() {
  REPLY=$1
  while [[ $REPLY == */* ]]; do
    REPLY=${REPLY%/*}
    [[ -f $REPLY/pubspec.yaml ]] && return 0
  done
  REPLY=.
}

#
# @description Pair each spec path with its package
# @arg $@ Spec paths, relative or absolute
# @stdout One line per spec, in the given order: "<package><TAB><path>". The path is ./-prefixed
#         and relative to the package. A spec outside the current directory belongs to "." and
#         keeps the given path
# @exitcode 0 on success
# @exitcode * The status of cd when the directory of a spec cannot be entered
#
_group_by_package() {
  local spec path root
  root=$(pwd -P)
  for spec in "$@"; do
    _relative_to_cwd "$spec" "$root" || return
    path=$REPLY
    if [[ $path == /* ]]; then
      printf '.\t%s\n' "$spec"
      continue
    fi
    _package_of "$path"
    printf '%s\t./%s\n' "$REPLY" "${path#"$REPLY"/}"
  done
}

#
# @description Run `dart test` once per package of the specs, inside that package, with the
#              packages in LC_ALL=C order. Takes the other arguments from the arrays preset and
#              rest of the caller through dynamic scope. A failing run does not stop the later ones
# @arg $@ Spec paths, relative or absolute. At least one
# @exitcode 0 when every run succeeds
# @exitcode * The status of cd or dart test of the first run that fails, after all runs
#
_run_by_package() {
  local grouped i dir status=0
  local -a lines batch=()
  # -s keeps the order of the specs within a package
  grouped=$(_group_by_package "$@" | LC_ALL=C sort -s -t $'\t' -k1,1) || return
  mapfile -t lines <<< "$grouped"
  for ((i = 0; i < ${#lines[@]}; i++)); do
    dir=${lines[i]%%$'\t'*}
    batch+=("${lines[i]#*$'\t'}")
    # The next line belongs to the same package: collect it before the run
    [[ ${lines[i + 1]:-} == "$dir"$'\t'* ]] && continue
    (CDPATH='' cd "./$dir" && dart test "${preset[@]+"${preset[@]}"}" "${batch[@]}" "${rest[@]+"${rest[@]}"}") || status=$((status ? status : $?))
    batch=()
  done
  return "$status"
}

#
# @description Run `dart test` on this shell.
#              --system is consumed and becomes "--preset system", once however often it is
#              given. When the first remaining argument is exactly unit, functional,
#              integration or e2e, it is replaced by the *.spec.dart files below
#              __tests__/<type>/ directories. all stands for the specs of these four types.
#              The argument right after the type word is consumed when it exists. A file is
#              run alone, without a spec search. A directory limits the search to the specs
#              below it. Without a file or directory there, the specs below the top-level
#              poc/ are left out.
#              Note: give a directory above __tests__/. The __tests__/<type>/ directories are
#              looked up below it, so __tests__ itself or a directory inside it finds no spec.
#              With a type word, dart test runs once per package, inside that package: the
#              nearest ancestor of a spec with pubspec.yaml, not above the current directory,
#              or the current directory when there is none. Packages run in LC_ALL=C order,
#              with ./-prefixed package-relative paths in LC_ALL=C order. A spec outside the
#              current directory runs in the current directory, as given. A failing run does not
#              stop the runs of the later packages.
#              Without a type word, dart test runs once, in the current directory.
#              Every other argument is passed through unchanged and in order to every run.
#              A spec search that finds no file is reported, and dart test is not run
# @arg $@ Command line arguments: [<type> [<file>|<dir>]] and the arguments of dart test
# @stderr "Error: <message>" when the arguments cannot be parsed
# @stderr "Warning: No spec files found for test type '<type>'" when no spec file matches the type
# @exitcode 0 No spec file matches the test type. dart test is not run
# @exitcode 1 The arguments cannot be parsed. dart test is not run
# @exitcode * The status of get_filelist when the spec search fails. dart test is not run
# @exitcode * Otherwise, the exit code of dart test, of the first failing run with a type word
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
  if [[ ${rest[0]:-} == @(${_DART_TEST_TYPES}|all) ]]; then
    local type=${rest[0]} dir='' found
    rest=("${rest[@]:1}")
    if [[ -f ${rest[0]:-} ]]; then
      specs=("${rest[0]}")
      rest=("${rest[@]:1}")
    else
      if [[ -d ${rest[0]:-} ]]; then
        dir=${rest[0]}
        rest=("${rest[@]:1}")
      fi
      found=$(_find_specs "$dir" "$type") || return
      if [[ -z $found ]]; then
        echo "Warning: No spec files found for test type '${type}'" >&2
        return 0
      fi
      mapfile -t specs <<< "$found"
    fi
  fi

  if ((${#specs[@]} == 0)); then
    dart test "${preset[@]+"${preset[@]}"}" "${rest[@]+"${rest[@]}"}"
    return
  fi
  _run_by_package "${specs[@]}"
}

# Execute main only if script is run directly (not sourced)
if [[ ${BASH_SOURCE[0]} == "${0}" ]]; then
  main "$@"
fi
