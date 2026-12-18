#!/bin/bash

# Return the highest ICU version tested with the PHP intl extension for source builds.
PHP_ICU_Version() {
  case "$1" in
    53|54|55|56|70) echo "${icu4c_php53_70_ver//_/.}" ;;
    71|72) echo "${icu4c_php71_72_ver//_/.}" ;;
    73) echo "${icu4c_php73_ver//_/.}" ;;
    74|80) echo "${icu4c_php74_80_ver//_/.}" ;;
    81|82|83|84|85|86) echo "${icu4c_php81_86_ver//_/.}" ;;
    *) return 1 ;;
  esac
}

# Minimums follow PHP's intl build requirements:
# ICU 4.0 before PHP 7.4, ICU 50.1 from PHP 7.4, and ICU 57.1 from PHP 8.5.
PHP_ICU_Min_Version() {
  case "$1" in
    53|54|55|56|70|71|72|73) echo "${icu4c_php53_73_min_ver}" ;;
    74|80|81|82|83|84) echo "${icu4c_php74_84_min_ver}" ;;
    85|86) echo "${icu4c_php85_86_min_ver}" ;;
    *) return 1 ;;
  esac
}

PHP_ICU_Range() {
  local minimum maximum
  minimum=$(PHP_ICU_Min_Version "$1") || return 1
  maximum=$(PHP_ICU_Version "$1") || return 1
  echo "${minimum} - ${maximum}"
}

# Compare dotted numeric versions and print -1, 0, or 1.
PHP_ICU_Compare_Version() {
  local left="$1" right="$2" i left_part right_part
  local -a left_parts right_parts
  IFS=. read -r -a left_parts <<< "${left}"
  IFS=. read -r -a right_parts <<< "${right}"
  for i in 0 1 2; do
    left_part=${left_parts[$i]:-0}
    right_part=${right_parts[$i]:-0}
    left_part=$((10#${left_part}))
    right_part=$((10#${right_part}))
    if [ "${left_part}" -lt "${right_part}" ]; then
      echo -1
      return 0
    elif [ "${left_part}" -gt "${right_part}" ]; then
      echo 1
      return 0
    fi
  done
  echo 0
}

PHP_ICU_Normalize_Version() {
  local version="$1"
  # Strip optional Debian/RPM epoch prefix (e.g. "1:72.1-3" -> "72.1-3")
  version="${version#[0-9]*:}"
  if [[ "${version}" =~ ^([0-9]+\.[0-9]+(\.[0-9]+)?) ]]; then
    echo "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# Expected system ICU versions for OneinStack-supported OS distributions.
# Installed package versions detected below always take precedence; these values
# are only used before dependency packages are installed so the interactive PHP
# menu can be filtered up front for source-build paths.
PHP_OS_ICU_Fallback_Version() {
  case "${Platform}:${VERSION_MAIN_ID}" in
    centos:7|rhel:7|ol:7|alinux:2|anolis:7|amzn:2|openeuler:20|kylin:V10|kylin:v10) echo "50.2" ;;
    almalinux:8|rocky:8|rhel:8|centos:8|ol:8|alinux:3|anolis:8|tencentos:3|opencloudos:8|uos:20) echo "60.3" ;;
    almalinux:9|rocky:9|rhel:9|centos:9|ol:9|amzn:2023|anolis:23|tencentos:4|opencloudos:9) echo "67.1" ;;
    alinux:4) echo "72.1" ;;
    almalinux:10|rocky:10|rhel:10|centos:10|ol:10) echo "74.2" ;;
    fedora:40|fedora:41) echo "74.2" ;;
    fedora:42|fedora:43) echo "76.1" ;;
    fedora:44|fedora:45) echo "78.3" ;;
    debian:9) echo "57.1" ;;
    debian:10) echo "63.1" ;;
    debian:11) echo "67.1" ;;
    debian:12) echo "72.1" ;;
    debian:13) echo "76.1" ;;
    ubuntu:16) echo "55.1" ;;
    ubuntu:18) echo "60.2" ;;
    ubuntu:20) echo "66.1" ;;
    ubuntu:22) echo "70.1" ;;
    ubuntu:24) echo "74.2" ;;
    ubuntu:26) echo "78.2" ;;
    *)
      # Fallback for derivative distros already mapped by include/check_os.sh
      if [ "${Family}" == "debian" ] && [ -n "${Debian_ver}" ]; then
        case "${Debian_ver}" in
          9) echo "57.1"; return 0 ;;
          10) echo "63.1"; return 0 ;;
          11) echo "67.1"; return 0 ;;
          12) echo "72.1"; return 0 ;;
          13) echo "76.1"; return 0 ;;
        esac
      elif [ "${Family}" == "ubuntu" ] && [ -n "${Ubuntu_ver}" ]; then
        case "${Ubuntu_ver}" in
          16) echo "55.1"; return 0 ;;
          18) echo "60.2"; return 0 ;;
          20) echo "66.1"; return 0 ;;
          22) echo "70.1"; return 0 ;;
          24) echo "74.2"; return 0 ;;
          26) echo "78.2"; return 0 ;;
        esac
      elif [ "${Family}" == "rhel" ] && [ -n "${RHEL_ver}" ]; then
        case "${RHEL_ver}" in
          7) echo "50.2"; return 0 ;;
          8) echo "60.3"; return 0 ;;
          9) echo "67.1"; return 0 ;;
          10) echo "74.2"; return 0 ;;
        esac
      fi
      return 1
      ;;
  esac
}

PHP_System_ICU_Version() {
  local version

  if command -v rpm >/dev/null 2>&1; then
    version=$(rpm -q --qf '%{VERSION}\n' libicu-devel 2>/dev/null | head -n1)
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
    version=$(rpm -q --qf '%{VERSION}\n' libicu 2>/dev/null | head -n1)
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
  fi

  if command -v dpkg-query >/dev/null 2>&1; then
    version=$(dpkg-query -W -f='${Status}\t${Version}\n' libicu-dev 2>/dev/null |
      awk -F'\t' '$1 == "install ok installed" { print $2; exit }')
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
    version=$(dpkg-query -W -f='${Status}\t${binary:Package}\t${Version}\n' 'libicu[0-9]*' 2>/dev/null |
      awk -F'\t' '$1 == "install ok installed" && $2 ~ /^libicu[0-9]+(:[^ ]+)?$/ { print $3; exit }')
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
  fi

  if command -v pkg-config >/dev/null 2>&1; then
    version=$(env -u PKG_CONFIG_PATH -u PKG_CONFIG_LIBDIR pkg-config --modversion icu-uc 2>/dev/null)
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
  fi

  PHP_OS_ICU_Fallback_Version
}

PHP_ICU_Is_Compatible() {
  local php_code="$1" icu_version="$2" minimum maximum
  minimum=$(PHP_ICU_Min_Version "${php_code}") || return 1
  maximum=$(PHP_ICU_Version "${php_code}") || return 1
  icu_version=$(PHP_ICU_Normalize_Version "${icu_version}") || return 1
  [ "$(PHP_ICU_Compare_Version "${icu_version}" "${minimum}")" -ge 0 ] || return 1
  [ "$(PHP_ICU_Compare_Version "${icu_version}" "${maximum}")" -le 0 ] || return 1
  return 0
}

PHP_ICU_Manual_Test_Advice() {
  echo "${CWARNING}For an unsupported or untested OS/PHP/ICU combination, upgrade ICU, try another PHP version and verify compatibility yourself, or upgrade the OS release.${CEND}"
}

PHP_ICU_OS_Compatibility_Notice() {
  local icu_version="${1:-}" os_version="${VERSION_ID:-${VERSION_MAIN_ID:-unknown}}"
  PHP_OS_ICU_Fallback_Version >/dev/null 2>&1 && return 0

  if [ -n "${icu_version}" ]; then
    echo "${CWARNING}No tested ICU fallback is mapped for ${Platform} ${os_version}. Detected ICU ${icu_version} will be used to filter source-compiled PHP versions, but this OS/PHP combination is unverified.${CEND}"
  else
    echo "${CWARNING}No tested ICU fallback is mapped for ${Platform} ${os_version}, and no installed ICU version could be detected.${CEND}"
  fi
  return 1
}

# PHP versions that can fall back to an isolated source-built ICU when the
# OS-provided system ICU is outside their tested compatibility range.
PHP_ICU_Allows_Isolated_Fallback() {
  [ "$1" == "56" ] && PHP_ICU_Version "$1" >/dev/null 2>&1
}

# Return 0 if php_code can be installed via package manager (DNF/Remi or APT/Sury)
# OR its source build is compatible with the given (or unknown) system ICU
# (or supports an isolated source-built ICU fallback).
PHP_Option_Is_Available() {
  local php_code="$1" icu_version="${2:-}"
  if type PHP_Pkg_Eligible >/dev/null 2>&1 && PHP_Pkg_Eligible "${php_code}"; then
    return 0
  fi
  [ -z "${icu_version}" ] && return 0
  PHP_ICU_Is_Compatible "${php_code}" "${icu_version}" && return 0
  PHP_ICU_Allows_Isolated_Fallback "${php_code}"
}

# Return 0 for a compatible system ICU, 1 for an incompatible one, and 2 when
# the OS package version is not known yet (the installer rechecks before source build).
PHP_Check_ICU_Compatibility() {
  local php_code="$1" icu_version="${2:-}" minimum maximum os_mapped=1
  [ -n "${icu_version}" ] || icu_version=$(PHP_System_ICU_Version)
  if [ -z "${icu_version}" ]; then
    PHP_ICU_OS_Compatibility_Notice
    echo "${CWARNING}Cannot determine the system ICU version yet; compatibility will be checked again before source compilation.${CEND}"
    PHP_ICU_Manual_Test_Advice
    return 2
  fi

  PHP_ICU_OS_Compatibility_Notice "${icu_version}" || os_mapped=0

  minimum=$(PHP_ICU_Min_Version "${php_code}") || {
    echo "${CFAILURE}No ICU compatibility range is configured for PHP ${php_code}.${CEND}"
    PHP_ICU_Manual_Test_Advice
    return 1
  }
  maximum=$(PHP_ICU_Version "${php_code}") || return 1
  if ! PHP_ICU_Is_Compatible "${php_code}" "${icu_version}"; then
    if PHP_ICU_Allows_Isolated_Fallback "${php_code}"; then
      echo "${CMSG}System ICU ${icu_version} is outside PHP ${php_code}'s ${minimum}-${maximum} range; PHP ${php_code} will use an isolated ICU ${maximum} source build.${CEND}"
      return 0
    fi
    echo "${CFAILURE}PHP ${php_code} source intl build supports ICU ${minimum}-${maximum}; system ICU ${icu_version} is outside this range.${CEND}"
    PHP_ICU_Manual_Test_Advice
    return 1
  fi
  [ "${os_mapped}" -eq 0 ] && PHP_ICU_Manual_Test_Advice
  return 0
}

# Choose the default interactive PHP option: preserve option 15 (PHP 8.5) when
# available; otherwise pick the highest available version (e.g. 14 / PHP 8.4 on CentOS 7).
PHP_Default_Compatible_Option() {
  local icu_version="$1" option php_code
  for option in 15 14 16 13 12 11 10 9 8 7 6 5 4 3 2 1; do
    php_code=$(PHP_Option_To_Code "${option}")
    PHP_Option_Is_Available "${php_code}" "${icu_version}" && { echo "${option}"; return 0; }
  done
  return 1
}

# Build an isolated ICU under /usr/local/oneinstack/icu/<ver> with self-contained RPATH,
# without mutating global PATH, LD_LIBRARY_PATH, or /etc/ld.so.conf.d.
PHP_Build_Isolated_ICU() {
  local php_code="$1" icu_version icu_source_ver icu_prefix archive build_dir
  icu_version=$(PHP_ICU_Version "${php_code}") || {
    echo "${CFAILURE}No tested ICU source version is configured for PHP ${php_code}.${CEND}"
    return 1
  }
  icu_source_ver=${icu_version//./_}
  icu_prefix="/usr/local/oneinstack/icu/${icu_version}"
  archive="icu4c-${icu_source_ver}-src.tgz"

  if [ ! -x "${icu_prefix}/bin/icu-config" ] || [ "$("${icu_prefix}/bin/icu-config" --version 2>/dev/null)" != "${icu_version}" ]; then
    [ -d "${oneinstack_dir}/src" ] || mkdir -p "${oneinstack_dir}/src"
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    if [ ! -s "${archive}" ]; then
      src_url="${mirror_link}/oneinstack/src/${archive}"
      Download_src no_kill
      if [ ! -s "${archive}" ]; then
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
      LDFLAGS="-Wl,-rpath,${icu_prefix}/lib${LDFLAGS:+ ${LDFLAGS}}" ./configure --prefix="${icu_prefix}" --enable-rpath &&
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

  export PHP_ISOLATED_ICU_DIR="${icu_prefix}"
  export PHP_ICU_PKG_CONFIG_PATH="${icu_prefix}/lib/pkgconfig:${icu_prefix}/lib64/pkgconfig"
  export PHP_ICU_PREPARED_FOR="${php_code}"
  echo "Using isolated ICU ${icu_version} for PHP ${php_code} source build (${icu_prefix})"
}

# Validate system ICU for a source-compiled PHP build and export system pkgconfig
# paths for appending (never prepending) in PHP source build scripts.
# Fall back to an isolated ICU build only when system ICU is incompatible and
# the target PHP version explicitly supports isolated fallback.
PHP_Prepare_ICU() {
  local php_code="$1" icu_version multiarch
  unset PHP_ISOLATED_ICU_DIR PHP_ICU_PREPARED_FOR
  icu_version=$(PHP_System_ICU_Version)
  if [ -z "${icu_version}" ]; then
    if PHP_ICU_Allows_Isolated_Fallback "${php_code}"; then
      PHP_Build_Isolated_ICU "${php_code}"
      return $?
    fi
    echo "${CFAILURE}Cannot determine the system ICU version after dependency installation.${CEND}"
    PHP_ICU_OS_Compatibility_Notice
    PHP_ICU_Manual_Test_Advice
    return 1
  fi

  if ! PHP_ICU_Is_Compatible "${php_code}" "${icu_version}"; then
    if PHP_ICU_Allows_Isolated_Fallback "${php_code}"; then
      echo "${CMSG}System ICU ${icu_version} is outside PHP ${php_code}'s $(PHP_ICU_Range "${php_code}") range; building isolated ICU $(PHP_ICU_Version "${php_code}").${CEND}"
      PHP_Build_Isolated_ICU "${php_code}"
      return $?
    fi
    PHP_Check_ICU_Compatibility "${php_code}" "${icu_version}"
    return 1
  fi

  multiarch=$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || true)
  export PHP_ICU_PKG_CONFIG_PATH="/usr/lib/pkgconfig:/usr/lib64/pkgconfig${multiarch:+:/usr/lib/${multiarch}/pkgconfig}"
  export PHP_ICU_PREPARED_FOR="${php_code}"
  echo "Using system ICU ${icu_version} for PHP ${php_code} source build; supported range: $(PHP_ICU_Range "${php_code}")"
}
