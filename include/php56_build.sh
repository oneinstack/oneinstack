#!/bin/bash

# Keep isolated ICU paths scoped to the PHP 5.6 configure/make subshells.
PHP56_Build_Env() {
  local prefix="${PHP_ISOLATED_ICU_DIR:-}"
  [ -n "${prefix}" ] || return 0
  [ -x "${prefix}/bin/icu-config" ] || return 1
  export PATH="${prefix}/bin:${PATH}"
  export LD_LIBRARY_PATH="${prefix}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
  export PKG_CONFIG_PATH="${prefix}/lib/pkgconfig:${prefix}/lib64/pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}"
  export CPPFLAGS="-I${prefix}/include${CPPFLAGS:+ ${CPPFLAGS}}"
  export LDFLAGS="-L${prefix}/lib${LDFLAGS:+ ${LDFLAGS}}"
}

# PHP 5.6's readdir_r configure probe uses implicit-int main() and undeclared
# exit(); modern GCC (14+) rejects those declarations and falls back to the
# legacy two-argument readdir_r implementation on modern glibc.
PHP56_Patch_Configure_ReaddirR() {
  local cfg="${1:-configure}"
  [ -f "${cfg}" ] || return 1
  sed -i '/checking for type of readdir_r/,/^_ACEOF$/ {
    /^main() {$/i\
#include <stdlib.h>
    s/^main() {$/int main(void) {/
  }' "${cfg}" || return 1
}

PHP56_Configure() (
  local prefix="${PHP_ISOLATED_ICU_DIR:-}" arg has_icu_dir=no flags
  PHP56_Build_Env || return 1
  PHP56_Patch_Configure_ReaddirR configure || return 1
  if [ -n "${prefix}" ]; then
    for arg in "$@"; do
      case "${arg}" in
        --with-icu-dir=*) has_icu_dir=yes; break ;;
      esac
    done
    [ "${has_icu_dir}" == "yes" ] || set -- "$@" "--with-icu-dir=${prefix}"
  fi
  ./configure "$@" || return 1
  if [ -n "${prefix}" ]; then
    # Inject RPATH after configure because PHP 5.6 passes --disable-rpath.
    # EXTRA_LDFLAGS covers libphp5.la (mod_php); EXTRA_LDFLAGS_PROGRAM covers CLI/FPM.
    flags="-Wl,--disable-new-dtags -Wl,-rpath,${prefix}/lib"
    sed -i -E "s@^(EXTRA_LDFLAGS(_PROGRAM)?[[:space:]]*=)@\1 ${flags}@" Makefile || return 1
    grep -Eq "^EXTRA_LDFLAGS[[:space:]]*=.*${flags}" Makefile &&
      grep -Eq "^EXTRA_LDFLAGS_PROGRAM[[:space:]]*=.*${flags}" Makefile
  fi
)

PHP56_Make() (
  PHP56_Build_Env || return 1
  make "$@"
)
