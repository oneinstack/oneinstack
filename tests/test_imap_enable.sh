#!/usr/bin/env bash
# Exercise the source install path without installing packages or compiling PHP.
set -eo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
. "$repo/include/pecl_imap.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
oneinstack_dir=$work
php_install_dir=$work/php
ini_dir=$php_install_dir/etc/php.d
ini=$ini_dir/04-imap.ini
PM=apt THREAD=1
mkdir -p "$work/src/php-8.3.1/ext/imap" "$php_install_dir/bin" "$php_install_dir/ext"
printf '#!/bin/sh\nexit 0\n' > "$work/src/php-8.3.1/ext/imap/configure"
chmod +x "$work/src/php-8.3.1/ext/imap/configure"
tar -czf "$work/src/php-8.3.1.tar.gz" -C "$work/src" php-8.3.1
cp "$work/src/php-8.3.1/ext/imap/configure" "$php_install_dir/bin/phpize"
cat > "$php_install_dir/bin/php-config" <<'SCRIPT'
#!/bin/sh
case "$1" in
  --extension-dir) echo "$php_install_dir/ext" ;;
  --version) echo 8.3.1 ;;
  --vernum) echo 80301 ;;
esac
SCRIPT
cat > "$php_install_dir/bin/php" <<'SCRIPT'
#!/bin/sh
echo '[PHP Modules]'
if grep -Fxq 'extension=imap.so' "$ini" 2>/dev/null && [ "$mode" != missing ]; then
  echo imap
  if [ "$mode" = crash ]; then exit 2; fi
fi
SCRIPT
chmod +x "$php_install_dir/bin/"*
export php_install_dir ini mode
apt-get() { return 0; }
Download_src() { return 0; }
make() { touch "$php_install_dir/ext/imap.so"; }

check_install() {
  mode=$1
  local rc=0
  Install_pecl_imap > "$work/log" 2>&1 || rc=$?
  if [ "$rc" != "$2" ]; then
    cat "$work/log"
    echo "$mode: expected exit $2, got $rc" >&2
    exit 1
  fi
  if [ "$rc" != 0 ] && grep -q 'installed successfully' "$work/log"; then exit 1; fi
}
check_install no_directory 1
mkdir -p "$ini_dir"
check_install missing 1
[ ! -e "$ini" ]
echo '; original' > "$ini"
check_install crash 1
grep -Fxq '; original' "$ini"
check_install loaded 0
grep -Fxq 'extension=imap.so' "$ini"
check_install enabled 0
grep -q 'already enabled' "$work/log"
echo 'IMAP configuration checks passed.'
