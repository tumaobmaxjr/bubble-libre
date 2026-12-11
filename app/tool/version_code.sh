#!/usr/bin/env bash
# Prints the Android versionCode for a version: MAJOR*1000000 + MINOR*10000 + PATCH*100 + (N for -beta.N, 99 stable).
# The same version gives the same code on any branch, and a hotfix from main is above every earlier beta (issue #20).
# Usage: tool/version_code.sh [1.2.3-beta.4]   (default: the version in pubspec.yaml)
set -euo pipefail
cd "$(dirname "$0")/.."
v="${1:-$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)}"
[[ "$v" =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(-beta\.([0-9]+))?$ ]] || { echo "Not a version like 1.2.3 or 1.2.3-beta.4: $v" >&2; exit 1; }
major=${BASH_REMATCH[1]} minor=$((10#${BASH_REMATCH[2]})) patch=$((10#${BASH_REMATCH[3]})) beta=${BASH_REMATCH[5]:-99}
beta=$((10#$beta))
(( minor <= 99 && patch <= 99 )) || { echo "Minor and patch go up to 99: $v" >&2; exit 1; }
(( ${BASH_REMATCH[5]:+1}+0 == 0 || (beta >= 1 && beta <= 98) )) || { echo "Beta numbers go from 1 to 98: $v" >&2; exit 1; }
echo $(( major * 1000000 + minor * 10000 + patch * 100 + beta ))
