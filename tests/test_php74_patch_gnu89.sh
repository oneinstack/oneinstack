#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
patch_file="${repo_root}/src/php-7.4-CVE-2026-1217.patch"

if grep -nE '^\+[[:space:]]*for[[:space:]]*\([[:space:]]*([[:alnum:]_]+[[:space:]]+)+\*?[[:alnum:]_]+[[:space:]]*=' "${patch_file}"; then
  echo "PHP 7.4 security patch uses a C99 for-loop declaration that fails with the CentOS 7 compiler." >&2
  exit 1
fi

echo "PHP 7.4 security patch has no C99 for-loop declarations."
