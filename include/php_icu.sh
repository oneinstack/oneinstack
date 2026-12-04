#!/bin/bash

# Return the ICU source version selected from the verified PHP/ICU build matrix.
PHP_ICU_Version() {
  case "$1" in
    53|54|55|56|70) echo "${icu4c_php53_70_ver}" ;;
    71|72) echo "${icu4c_php71_72_ver}" ;;
    73) echo "${icu4c_php73_ver}" ;;
    74|80) echo "${icu4c_php74_80_ver}" ;;
    81|82|83|84|85|86) echo "${icu4c_php81_86_ver}" ;;
    *) return 1 ;;
  esac
}

# Build a versioned ICU prefix before compiling PHP from source. This keeps the
# headers, pkg-config metadata, and shared libraries for each PHP ABI isolated.
PHP_Prepare_ICU() {
  local php_code="$1"
  local icu_source_ver icu_version icu_prefix archive build_dir ld_conf

  icu_source_ver=$(PHP_ICU_Version "${php_code}") || {
    echo "${CFAILURE}No tested ICU version is configured for PHP ${php_code}.${CEND}"
    return 1
  }
  [ -n "${icu_source_ver}" ] || {
    echo "${CFAILURE}ICU version is empty for PHP ${php_code}.${CEND}"
    return 1
  }

  icu_version=${icu_source_ver//_/.}
  icu_prefix="/usr/local/oneinstack/icu/${icu_version}"
  if [ "${icu_source_ver%%_*}" -ge 78 ]; then
    archive="icu4c-${icu_version}-sources.tgz"
  else
    archive="icu4c-${icu_source_ver}-src.tgz"
  fi

  if [ ! -x "${icu_prefix}/bin/icu-config" ] || [ "$("${icu_prefix}/bin/icu-config" --version 2>/dev/null)" != "${icu_version}" ]; then
    [ ! -d "${oneinstack_dir}/src" ] && mkdir -p "${oneinstack_dir}/src"
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    if [ ! -s "${archive}" ]; then
      src_url="${mirror_link}/oneinstack/src/${archive}"
      if ! Download_src; then
        echo "${CFAILURE}Failed to download ICU ${icu_version}.${CEND}"
        popd > /dev/null
        return 1
      fi
    fi

    build_dir=$(mktemp -d "${oneinstack_dir}/src/.icu-${icu_source_ver}-XXXXXX") || {
      popd > /dev/null
      return 1
    }
    if ! tar xzf "${archive}" -C "${build_dir}"; then
      rm -rf "${build_dir}"
      popd > /dev/null
      echo "${CFAILURE}Failed to extract ICU ${icu_version}.${CEND}"
      return 1
    fi
    if ! (
      cd "${build_dir}/icu/source" &&
      ./configure --prefix="${icu_prefix}" &&
      make -j "${THREAD:-2}" &&
      make install
    ); then
      rm -rf "${build_dir}"
      popd > /dev/null
      echo "${CFAILURE}Failed to build ICU ${icu_version}.${CEND}"
      return 1
    fi
    rm -rf "${build_dir}"
    popd > /dev/null
  fi

  if [ ! -x "${icu_prefix}/bin/icu-config" ] || [ "$("${icu_prefix}/bin/icu-config" --version 2>/dev/null)" != "${icu_version}" ]; then
    echo "${CFAILURE}ICU ${icu_version} was not installed correctly.${CEND}"
    return 1
  fi

  mkdir -p /etc/ld.so.conf.d || return 1
  ld_conf="/etc/ld.so.conf.d/oneinstack-icu-${icu_source_ver}.conf"
  printf '%s/lib\n' "${icu_prefix}" > "${ld_conf}" || return 1
  ldconfig || return 1

  export PATH="${icu_prefix}/bin:${PATH}"
  export PHP_ICU_PREFIX="${icu_prefix}"
  export PKG_CONFIG_PATH="${icu_prefix}/lib/pkgconfig:${icu_prefix}/lib64/pkgconfig:${PKG_CONFIG_PATH:-}"
  export CPPFLAGS="-I${icu_prefix}/include ${CPPFLAGS:-}"
  export LDFLAGS="-L${icu_prefix}/lib -Wl,-rpath,${icu_prefix}/lib ${LDFLAGS:-}"
  export LD_LIBRARY_PATH="${icu_prefix}/lib:${LD_LIBRARY_PATH:-}"
  echo "Using ICU ${icu_version} for PHP ${php_code} (${icu_prefix})"
}
