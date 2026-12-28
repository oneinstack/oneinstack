#!/usr/bin/env bash
# Run the installer's add-on dispatcher without starting a system installation.
set -eo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
mkdir -p include
sed -n '/^Install_Required_PHP_Extension() {/,/^}/p; /^PHP_addons() {/,/^}/p' "$repo/install.sh" > dispatcher.sh
. ./dispatcher.sh
type PHP_addons >/dev/null
oneinstack_dir=$work
pgsql_install_dir=$work/pgsql
cat > include/pecl_imap.sh <<'STUB'
Install_pecl_imap() {
  echo "IMAP status $status"
  return "$status"
}
STUB

check_dispatch() {
  local pecl_imap=$1 status=$2 expected=$3 result=0
  : > install.log
  # install.sh uses pipefail without errexit. A later command must not mask failure.
  (
    set +e
    PHP_addons
    echo continued
  ) > output 2>&1 || result=$?
  if [ "$result" != "$expected" ]; then
    cat output
    echo "Expected exit $expected, got $result" >&2
    exit 1
  fi
  if [ "$expected" = 0 ]; then
    grep -qx continued output
  else
    ! grep -qx continued output || exit 1
  fi
  if [ "$pecl_imap" = 1 ]; then
    grep -qx "IMAP status $status" install.log
  else
    [ ! -s install.log ]
  fi
}
check_dispatch 1 1 1
check_dispatch 1 42 42
check_dispatch 1 0 0
check_dispatch 0 1 0
echo 'IMAP installer status checks passed.'
