#!/usr/bin/env bash
# src: runners/libs/__tests__/helpers/get-filelist.helper.sh
# @(#) : temporary search root helpers shared by the specs of the file list library
#
# Copyright (c) 2026- atsushifx <https://github.com/atsushifx>
#
# This software is released under the MIT License.
# https://opensource.org/licenses/MIT

# shellcheck shell=bash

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
