#!/usr/bin/env bash
# Exercise the source upgrade with fake binaries and no host service changes.
set -e
repo=$(cd "$(dirname "$0")/.." && pwd)
. "$repo/include/upgrade_php.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
oneinstack_dir=$work
php_install_dir=$work/php
apache_install_dir=$work/apache
php_flag=y
THREAD=1
mkdir -p "$work"/{src,include,php/bin,apache/bin}
cp "$repo/include/php56_build.sh" "$work/include/"
echo 'PHP_Prepare_ICU() { return 0; }' > "$work/include/php_icu.sh"
cat > "$php_install_dir/bin/php-config" <<'EOF'
#!/bin/bash
case "$1" in
  --version) echo "$OLD_VERSION" ;;
  --configure-options) echo "$OPTIONS"; exit "${CONFIG_STATUS:-0}" ;;
esac
EOF
echo 'echo "Configure Command => ./configure"' > "$php_install_dir/bin/php"
chmod +x "$php_install_dir"/bin/*
curl() { echo '{}'; }
make() { echo "$*" >> "$work/build"; }
systemctl() { echo "$*" >> "$work/services"; }
service() { return 1; }
export OLD_VERSION OPTIONS CONFIG_STATUS
for version in 5.6.40 8.3.1; do
  mkdir -p "$work/php-$version"
  printf '#!/bin/bash\necho "EXTRA_LDFLAGS_PROGRAM =" > Makefile\n' > "$work/php-$version/configure"
  chmod +x "$work/php-$version/configure"
  tar -C "$work" -czf "$work/src/php-$version.tar.gz" "php-$version"
done

check_upgrade() {
  NEW_php_ver=$1
  OLD_VERSION=${1%.*}.0
  OPTIONS=$2
  local expected=$3 result=0
  CONFIG_STATUS=${4:-0}
  : > "$work/services"
  : > "$work/build"
  Upgrade_PHP > "$work/log" 2>&1 || result=$?
  if [ "$expected" = reject ]; then
    [ "$result" != 0 ] && [ ! -s "$work/services" ] && [ ! -s "$work/build" ] || exit 1
    return
  fi
  [ "$result" = 0 ] || { cat "$work/log"; exit 1; }
  printf 'stop %s\nstart %s\nis-active --quiet %s\n' "$expected" "$expected" "$expected" | diff - "$work/services"
  if [ "$1" = 8.3.1 ] && [ "$expected" = php-fpm ]; then
    grep -q -- '-fPIE' "$work/build"
  elif grep -q -- '-fPIE' "$work/build"; then
    exit 1
  fi
}

check_upgrade 5.6.40 --enable-fpm php-fpm
touch "$apache_install_dir/bin/httpd"
for version in 5.6.40 8.3.1; do
  check_upgrade "$version" --enable-fpm php-fpm
  check_upgrade "$version" '--without-apxs2 --enable-fpm=yes' php-fpm
  check_upgrade "$version" '--disable-fpm --with-apxs2=/opt/apache/bin/apxs' httpd
  check_upgrade "$version" '--enable-fpm --with-apxs2' reject
  check_upgrade "$version" '--disable-fpm --without-apxs2' reject
  check_upgrade "$version" '' reject
  check_upgrade "$version" --enable-fpm reject 1
done
echo 'PHP upgrade service checks passed.'
