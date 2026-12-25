#!/usr/bin/env bash
# Linux regression test for the PHP 5.6 configure and upgrade paths.
set -eu
repo="$(cd "$(dirname "$0")/.." && pwd)"
. "$repo/include/php56_build.sh"
. "$repo/include/upgrade_php.sh"
NEW_php_ver=5.6.40
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
php_install_dir="$work/php"
mkdir -p php/bin icu/bin
cat > php/bin/php-config <<'EOF'
#!/bin/bash
[ "$1" = --configure-options ] || exit 1
old=/usr/local/oneinstack/icu/old
echo "--enable-intl --enable-fpm --with-icu-dir=$old LDFLAGS=-L$old/lib -Wl,--disable-new-dtags -Wl,-rpath,$old/lib -L/opt/custom/lib CPPFLAGS=-I$old/include -DTEST=1 CFLAGS=-O2 -march=native"
EOF
cat > configure <<'EOF'
#!/bin/bash
: <<'PROBE'
checking for type of readdir_r
#include <dirent.h>
main() {
_ACEOF
PROBE
printf '%s\n' "$@" > args
printf '%s\n' "${CFLAGS:-}" "${CPPFLAGS:-}" "${LDFLAGS:-}" > flags
echo 'EXTRA_LDFLAGS = -shared-flag' > Makefile
echo 'EXTRA_LDFLAGS_PROGRAM = -program-flag' >> Makefile
EOF
touch icu/bin/icu-config
chmod +x php/bin/php-config configure icu/bin/icu-config
PHP_Prepare_ICU() {
  [ "$1" = 56 ] || return 1
  PHP_ISOLATED_ICU_DIR="$work/icu"
}
unset PHP_ISOLATED_ICU_DIR LD_LIBRARY_PATH
PHP56_Configure --enable-intl
grep -Fxq 'int main(void) {' configure
grep -Fxq '#include <stdlib.h>' configure
if grep -q rpath Makefile; then exit 1; fi
PHP_Upgrade_Configure "$("$php_install_dir/bin/php-config" --configure-options)"
[ "$(grep -Fc '#include <stdlib.h>' configure)" = 1 ]
grep -Fxq -- '-O2 -march=native' flags
grep -Fxq -- "-I$work/icu/include -DTEST=1" flags
grep -Fxq -- "-L$work/icu/lib -L/opt/custom/lib" flags
if grep -q /old args flags; then exit 1; fi
grep -Fxq -- --enable-fpm args
grep -Fxq -- "--with-icu-dir=$work/icu" args
[ "$(grep -c -- --with-icu-dir args)" = 1 ]
flags="-Wl,--disable-new-dtags -Wl,-rpath,$work/icu/lib"
grep -Fxq "EXTRA_LDFLAGS = $flags -shared-flag" Makefile
grep -Fxq "EXTRA_LDFLAGS_PROGRAM = $flags -program-flag" Makefile
make() { [ "$LD_LIBRARY_PATH" = "$work/icu/lib" ] && [ "$1" = install ]; }
PHP56_Make install
[ -z "${LD_LIBRARY_PATH:-}" ]
printf '#!/bin/bash\nexit 1\n' > configure
if PHP_Upgrade_Configure "$("$php_install_dir/bin/php-config" --configure-options)"; then exit 1; fi
echo 'PHP 5.6 build checks passed.'
