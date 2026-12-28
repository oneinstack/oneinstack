#!/usr/bin/env bash
# Drive the real extension scripts and logging pipeline with disposable build tools.
set -eo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
ln -s "$repo/include" include
sed -n '/^Install_Required_PHP_Extension() {/,/^}/p; /^PHP_addons() {/,/^}/p' "$repo/install.sh" > dispatcher
. ./dispatcher
oneinstack_dir=$work
php_install_dir=$work/php
pgsql_install_dir=$work/pgsql
Platform=debian PM=apt THREAD=1
mkdir -p src php/bin php/ext php/etc/php.d
cat > php/bin/php-config <<'SCRIPT'
#!/bin/sh
[ "$stage" != metadata ] || exit 1
case "$1" in
  --extension-dir) echo "$php_install_dir/ext" ;;
  --version) echo 8.3.1 ;;
  --vernum) echo 80301 ;;
esac
SCRIPT
cat > php/bin/phpize <<'SCRIPT'
#!/bin/sh
[ "$stage" != phpize ] || exit 1
printf '#!/bin/sh\n[ "$stage" != configure ]\n' > configure
chmod +x configure
SCRIPT
cat > php/bin/php <<'SCRIPT'
#!/bin/sh
echo '[PHP Modules]'
if [ "$stage" != load ] && grep -Fxq "extension=$mod.so" "$ini" 2>/dev/null; then
  echo "$mod"
  if [ "$stage" = crash ]; then exit 2; fi
fi
SCRIPT
chmod +x php/bin/*
export php_install_dir stage mod ini
apt-get() { return 0; }
Download_src() {
  [ "$stage" != download ] || return 1
  if [ "$stage" = corrupt ]; then
    mv "${src_url##*/}" saved-archive
    echo invalid > "${src_url##*/}"
  fi
}
make() {
  if [ "$1" = install ]; then
    [ "$stage" != install ] || return 7
    if [ "$stage" != absent ]; then touch "$php_install_dir/ext/$mod.so"; fi
  elif [ "$stage" = build ]; then
    return 9
  fi
}
for mod in imap zstd xlswriter swoole grpc; do (
  export "pecl_$mod=1" "${mod}_ver=1"
  case "$mod" in
    imap|zstd) ini="$php_install_dir/etc/php.d/04-$mod.ini" ;;
    *) ini="$php_install_dir/etc/php.d/06-$mod.ini" ;;
  esac
  if [ "$mod" = imap ]; then
    archive=php-8.3.1.tar.gz
    mkdir -p src/php-8.3.1/ext/imap
    tar czf src/php-8.3.1.tar.gz -C src php-8.3.1
  else
    archive=$mod-1.tgz
    mkdir -p "src/$mod-1"
    tar czf "src/$mod-1.tgz" -C src "$mod-1"
  fi
  for stage in metadata download corrupt phpize configure build install absent directory symlink load crash success; do
    rm -f "$ini" "$php_install_dir/ext/$mod.so"
    echo '; previous' > "$ini"
    case "$stage" in
      build|install) touch "$php_install_dir/ext/$mod.so" ;; # stale file
      directory) mv php/etc/php.d php/etc/saved ;;
      symlink) mv "$ini" original; ln -s "$work/original" "$ini" ;;
    esac
    rc=0
    ( set +e; PHP_addons; echo continued ) > output 2>&1 || rc=$?
    if [ "$stage" = success ]; then
      [ "$rc" = 0 ] && grep -Fxq "extension=$mod.so" "$ini" && grep -q continued output || { cat output; exit 1; }
    else
      if [ "$rc" = 0 ] || grep -Eq 'continued|installed successfully' output; then
        echo "$mod $stage failed" >&2
        cat output
        exit 1
      fi
      if [ "$stage" = corrupt ]; then mv src/saved-archive "src/$archive"; fi
      if [ "$stage" = directory ]; then mv php/etc/saved php/etc/php.d; fi
      if [ "$stage" = symlink ]; then test -L "$ini"; fi
      grep -Fxq '; previous' "$ini"
    fi
  done
  echo "$mod: all extension checks passed"
); done
