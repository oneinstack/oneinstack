#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
patch_file="${repo_root}/src/php-7.4-CVE-2026-1217.patch"

if [[ ! -f "$patch_file" || ! -s "$patch_file" || ! -r "$patch_file" ]]; then
  echo "Missing, empty or unreadable PHP 7.4 patch: $patch_file" >&2
  exit 1
fi

if grep -nE '^\+[[:space:]]*for[[:space:]]*\([[:space:]]*([[:alnum:]_]+[[:space:]]+)+\*?[[:alnum:]_]+[[:space:]]*=' "${patch_file}"; then
  echo "PHP 7.4 security patch uses a C99 for-loop declaration that fails with the CentOS 7 compiler." >&2
  exit 1
else
  # Only exit status 1 means the search completed without a match.
  status=$?
  if (( status != 1 )); then
    echo "Could not scan PHP 7.4 patch (grep status $status)." >&2
    exit "$status"
  fi
fi

echo "PHP 7.4 security patch has no C99 for-loop declarations."
