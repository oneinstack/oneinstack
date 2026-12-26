#!/usr/bin/env bash
# Exercise Upgrade_PHP without touching host packages or services.
set -e
repo=$(cd "$(dirname "$0")/.." && pwd)
. "$repo/include/upgrade_php.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
oneinstack_dir=$work
php_install_dir=$work/php
php_flag=y
mkdir -p "$work/src" "$php_install_dir/bin"
printf 'method=apt\napt_pkg=php8.6\napt_ver=8.6\n' > "$php_install_dir/.install_method"
printf '#!/bin/sh\necho 8.6.1\n' > "$php_install_dir/bin/php-config"
chmod +x "$php_install_dir/bin/php-config"
dpkg-query() { cat "$work/packages"; return "$query_status"; }
apt-get() {
  if [ "$2" = update ]; then return 0; fi
  echo "$*" >> "$work/apt"
  return "$apt_status"
}
systemctl() { echo "$*" >> "$work/services"; }
service() { return 1; }
check_upgrade() {
  local expected=$1 result=0 query_status=$2 apt_status=$3
  : > "$work/apt"
  : > "$work/services"
  Upgrade_PHP > "$work/log" 2>&1 || result=$?
  [ "$result" = "$expected" ] || { cat "$work/log"; exit 1; }
}
cat > "$work/packages" <<'EOF'
php8.6-cli installed install
php8.6-dev installed hold
php8.6-fpm:amd64 installed install
php8.6-json not-installed unknown
php8.6-old config-files deinstall
php8.6-zip unpacked install
php8.60-cli installed install
php8.5-cli installed install
EOF
check_upgrade 0 0 0
grep -Fxq -- '--no-install-recommends -y install --only-upgrade php8.6-cli php8.6-fpm:amd64' "$work/apt"
grep -Fq 'Skipping held package: php8.6-dev' "$work/log"
grep -Fxq 'restart php-fpm' "$work/services"
check_upgrade 1 0 100
[ ! -s "$work/services" ]
for status in 1 2; do
  check_upgrade 1 "$status" 0
  [ ! -s "$work/apt" ]
  [ ! -s "$work/services" ]
done
echo 'php8.6-cli installed hold' > "$work/packages"
check_upgrade 0 0 0
grep -Fq 'Held packages left unchanged' "$work/log"
[ ! -s "$work/apt" ]
[ ! -s "$work/services" ]
: > "$work/packages"
check_upgrade 1 0 0
[ ! -s "$work/apt" ]
[ ! -s "$work/services" ]
echo 'PHP APT upgrade checks passed.'
