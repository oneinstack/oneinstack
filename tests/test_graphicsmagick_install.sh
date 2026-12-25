#!/usr/bin/env bash
set -eo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
. "$repo/include/GraphicsMagick.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
oneinstack_dir=$work
gmagick_install_dir=$work/gm
php_install_dir=$work/php
graphicsmagick_ver=demo
gmagick_ver=demo
THREAD=1
mkdir -p "$work"/{src,gm/bin,php/bin,php/etc/php.d,ext}
export work FAIL
for name in GraphicsMagick gmagick; do
  mkdir "$work/$name-demo"
  printf '#!/bin/bash\ntest "$FAIL" != configure\n' > "$work/$name-demo/configure"
  chmod +x "$work/$name-demo/configure"
done
tar -C "$work" -czf "$work/src/GraphicsMagick-demo.tar.gz" GraphicsMagick-demo
tar -C "$work" -czf "$work/src/gmagick-demo.tgz" gmagick-demo
cat > "$work/php/bin/php-config" <<'EOF'
#!/bin/bash
case "$1" in
  --extension-dir) echo "$work/ext" ;;
  --version) echo 7.4.33 ;;
esac
EOF
printf '#!/bin/bash\ntest "$FAIL" != phpize\n' > "$work/php/bin/phpize"
printf '#!/bin/bash\ntest "$FAIL" != load\n' > "$work/php/bin/php"
chmod +x "$work/php/bin/"*
touch "$work/ext/gmagick.so"
make() {
  if [ "$1" = install ]; then
    [ "$FAIL" != install ] || return 1
    if [ "$FAIL" = none ]; then
      printf '#!/bin/bash\nexit 0\n' > "$work/gm/bin/gm"
      chmod +x "$work/gm/bin/gm"
    fi
  else
    [ "$FAIL" != compile ]
  fi
}
expect_failure() {
  if "$1" 2>&1 | tee "$work/log" >/dev/null; then
    echo "$1 ignored $FAIL failure" >&2
    exit 1
  fi
  [ ! -e "$work/php/etc/php.d/03-gmagick.ini" ]
}
for FAIL in configure compile install; do
  expect_failure Install_GraphicsMagick
  expect_failure Install_pecl_gmagick
done
FAIL=missing_binary
expect_failure Install_GraphicsMagick
for FAIL in phpize load; do expect_failure Install_pecl_gmagick; done
FAIL=none
Install_GraphicsMagick
Install_GraphicsMagick
Install_pecl_gmagick
grep -Fxq 'extension=gmagick.so' "$work/php/etc/php.d/03-gmagick.ini"
