#!/usr/bin/env bash
# Use the installer's option parser and both dependency passes without running setup.
set -eo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
php_install_dir=$work/php
wwwroot_dir=$work/www
sed -n '/^skipped_components=""/,/^# Check md5sum/p' "$repo/install.sh" > options.sh
sed -n '/^if \[ "${mphp_flag}" == .y. \]; then$/,/^fi$/p' "$repo/install.sh" > additional.sh
grep -q Install_MPHP additional.sh
sed -n '/^if .*skipped_components.*then$/,/^fi$/p; /phpMyAdmin Control Panel URL:/p' "$repo/install.sh" > summary.sh
mkdir include
echo 'Install_MPHP() { return 17; }' > include/mphp.sh
oneinstack_dir=$work
PHP_addons() { echo unexpected > "$work/addons"; }

check_dependencies() (
  local scenario=$1
  shift
  set +e
  . ./options.sh "$@" --phpmyadmin --php_extensions imap,grpc,zstd,xlswriter,swoole,yar --phpcache_option 1
  set -e
  if [ "$scenario" = skipped ]; then
    Skip_PHP_Component mphp 85 incompatible
  fi
  Normalize_Skipped_PHP_Dependencies
  local first=$skipped_components
  Normalize_Skipped_PHP_Dependencies
  test "$first" = "$skipped_components"
  case "$scenario" in
    missing|additional) test "$phpmyadmin_flag" = n ;;
    *) test "$phpmyadmin_flag" = y ;;
  esac
  case "$scenario" in
    missing|skipped|untargeted)
      test -z "$php_extensions$phpcache_option"
      test "$pecl_imap$pecl_grpc$pecl_zstd$pecl_xlswriter$pecl_swoole$pecl_yar" = 000000 ;;
    *) test "$pecl_imap$pecl_grpc$pecl_zstd$pecl_xlswriter$pecl_swoole$pecl_yar" = 111111 ;;
  esac
  ( set +e; . ./summary.sh; : ) > summary
  if [ "$phpmyadmin_flag" = y ]; then
    grep -q 'phpMyAdmin Control Panel URL:' summary
  else
    grep -q 'skipped for manual installation: phpMyAdmin' summary
    if grep -q 'phpMyAdmin Control Panel URL:' summary; then exit 1; fi
  fi
  echo "$scenario passed"
)
check_dependencies missing
check_dependencies primary --php_option 14
check_dependencies additional --mphp_ver 84
check_dependencies both --php_option 14 --mphp_ver 83
mkdir -p php/bin
touch php/bin/phpize
check_dependencies existing
check_dependencies skipped --mphp_ver 85 --mphp_addons --skip-unsupported
check_dependencies untargeted --mphp_addons
check_dependencies targeted --mphp_ver 84 --mphp_addons
rc=0
( set +e; mphp_flag=y; mphp_ver=84; . ./additional.sh; echo continued ) || rc=$?
test "$rc" = 17
test ! -e "$work/addons"
echo 'Install_MPHP() { return 0; }' > include/mphp.sh
rc=0
( set +e; mphp_flag=y; mphp_ver=84; . ./additional.sh; echo continued ) || rc=$?
test "$rc" = 1
test ! -e "$work/addons"
mkdir -p php84/bin
touch php84/bin/phpize
PHP_addons() { echo "$php_install_dir" > "$work/addons"; }
mphp_flag=y mphp_ver=84
. ./additional.sh
test "$(cat "$work/addons")" = "$work/php84"
test "$php_install_dir" = "$work/php"
echo 'PHP dependency checks passed.'
