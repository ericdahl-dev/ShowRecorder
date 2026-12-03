#!/bin/sh
# `swift format lint` (#1165), the check CI runs: swift-format comes with the Swift toolchain, so nothing to install.
# It changes no file. Every finding fails it.
#
# What it checks is in .swift-format at the top of the repo:
#   - The rules list is complete on purpose. A rule left out is off, and a name the toolchain doesn't know fails
#     every file ("unrecognized rule"), so add a rule only when CI's Xcode and your own toolchain both have it.
#   - Off because the code breaks them widely (counts from 2026-12-03): DoNotUseSemicolons (820), OrderedImports (218,
#     mostly `@testable import` first), OneVariableDeclarationPerLine (161) and NoAccessLevelOnExtensionDeclaration
#     (7 `private extension`s). Turning one on is its own PR, with the cleanup.
#   - Layout (indentation, line length, line breaks, spacing, trailing commas) isn't checked at all:
#     --debug-disable-pretty-print turns that half of the linter off. The code is laid out by hand, and with the
#     config's 4 spaces and 130 columns swift-format still wants about 3,200 changes. The layout settings in
#     .swift-format are there for Xcode's "Format with swift-format" and for a later reformat.
#
# spikes/ (experiments) isn't checked. With no Swift toolchain it says so and passes: CI still checks.
#   SHOWRECORDER_REAL_SWIFT=<path>  the swift to use (default /usr/bin/swift, then `swift` on PATH), as scripts/bin/swift
set -eu
cd "$(dirname "$0")/.."

swift="${SHOWRECORDER_REAL_SWIFT:-/usr/bin/swift}"
[ -x "$swift" ] || swift=$(command -v swift || true)
if [ -z "$swift" ] || ! version=$("$swift" format --version 2>/dev/null); then
  echo "== swift format lint: no swift format here; skipped, CI still checks"
  exit 0
fi
echo "swift-format $version"

# Tracked files only, so build folders and package checkouts stay out.
files=$(git ls-files -- '*.swift' ':!spikes/')
# shellcheck disable=SC2086  # one path per word: no tracked Swift file has a space in its name
"$swift" format lint --strict --parallel --debug-disable-pretty-print $files
