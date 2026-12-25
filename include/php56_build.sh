#!/bin/bash

# Keep isolated ICU paths local to the PHP 5.6 build.
PHP56_Build_Env() {
  local prefix="${PHP_ISOLATED_ICU_DIR:-}"
  [ -n "$prefix" ] || return 0
  [ -x "$prefix/bin/icu-config" ] || return 1
  export PATH="$prefix/bin:$PATH"
  export LD_LIBRARY_PATH="$prefix/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export PKG_CONFIG_PATH="$prefix/lib/pkgconfig:$prefix/lib64/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
  export CPPFLAGS="-I$prefix/include${CPPFLAGS:+ $CPPFLAGS}"
  export LDFLAGS="-L$prefix/lib${LDFLAGS:+ $LDFLAGS}"
}

PHP56_Configure() (
  local prefix="${PHP_ISOLATED_ICU_DIR:-}" flags
  PHP56_Build_Env || return 1
  # PHP 5.6's readdir_r configure probe uses implicit-int main() and exit();
  # modern GCC rejects those declarations and incorrectly selects the legacy
  # two-argument readdir_r implementation on current glibc.
  sed -i '/checking for type of readdir_r/,/^_ACEOF$/ {
    /^main() {$/i\
#include <stdlib.h>
    s/^main() {$/int main(void) {/
  }' configure || return 1
  if [ -n "$prefix" ]; then
    set -- "$@" "--with-icu-dir=$prefix"
  fi
  ./configure "$@" || return 1
  if [ -n "$prefix" ]; then
    # libphp5.la uses EXTRA_LDFLAGS, CLI and FPM use EXTRA_LDFLAGS_PROGRAM.
    flags="-Wl,--disable-new-dtags -Wl,-rpath,$prefix/lib"
    sed -i -E "s@^(EXTRA_LDFLAGS(_PROGRAM)? =)@\1 $flags@" Makefile || return 1
    grep -Fq "EXTRA_LDFLAGS = $flags" Makefile &&
      grep -Fq "EXTRA_LDFLAGS_PROGRAM = $flags" Makefile
  fi
)

PHP56_Make() (
  PHP56_Build_Env || return 1
  make "$@"
)

PHP56_Upgrade_Configure() {
  local options arg managed=/usr/local/oneinstack/icu intl=no custom_icu=no
  local -a args=()
  options=$("${php_install_dir}/bin/php-config" --configure-options) || return 1
  # php-config prints unquoted options. Never execute them as a shell script.
  local -a saved build_env=()
  local key= value= managed_ld=no
  read -r -a saved <<< "$options"
  for arg in "${saved[@]}"; do
    # php-config strips quotes, so collect flag values until the next option
    # or assignment. Only restore known compiler variables, never eval them.
    case "$arg" in
      --*|[a-zA-Z_]*=*)
        if [ -n "$key" ] && [ -n "$value" ]; then
          build_env+=("$key=$value")
        fi
        key= value= managed_ld=no
        ;;
    esac
    case "$arg" in
      CFLAGS=*|CXXFLAGS=*|CPPFLAGS=*|LDFLAGS=*|LIBS=*)
        key=${arg%%=*}
        arg=${arg#*=}
        ;;
    esac
    if [ -n "$key" ]; then
      # Remove only the generated ICU paths, keeping other user flags.
      case "$key:$arg" in
        LDFLAGS:-L"$managed"/*) managed_ld=yes; continue ;;
        LDFLAGS:-Wl,--disable-new-dtags) [ "$managed_ld" = no ] || continue ;;
        CPPFLAGS:-I"$managed"/*|LDFLAGS:-Wl,-rpath,"$managed"/*) continue ;;
      esac
      value="${value:+$value }$arg"
      continue
    fi
    case "$arg" in
      # Autoconf also records the build environment after the options.
      # Recreate OneinStack ICU flags from the current version instead.
      --with-icu-dir="$managed"/*) continue ;;
      --enable-intl|--enable-intl=yes|--enable-intl=shared) intl=yes ;;
      --disable-intl|--enable-intl=no) intl=no ;;
      --with-icu-dir=*) custom_icu=yes ;;
      --*) ;;
      *) echo "Unsupported PHP 5.6 configure option format" >&2; return 1 ;;
    esac
    args+=("$arg")
  done
  [ "${#args[@]}" -gt 0 ] || return 1
  if [ "$intl" = yes ] && [ "$custom_icu" = no ]; then
    PHP_Prepare_ICU 56 || return 1
  fi
  if [ -n "$key" ] && [ -n "$value" ]; then
    build_env+=("$key=$value")
  fi
  for arg in ${build_env[@]+"${build_env[@]}"}; do
    local -x "$arg" || return 1
  done
  PHP56_Configure "${args[@]}"
}
