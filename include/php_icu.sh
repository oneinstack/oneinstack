#!/bin/bash

# Return the highest ICU version tested with the PHP intl extension.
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

# Minimums follow PHP's intl build requirements (the low endpoints were not
# empirically swept here): ICU 4.0 before PHP 7.4, ICU 50.1 from PHP 7.4, and
# ICU 57.1 from PHP 8.5.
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
  if [[ "${version}" =~ ^([0-9]+\.[0-9]+(\.[0-9]+)?) ]]; then
    echo "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# Expected ICU package versions from the tested OS images. Prefer the installed
# package version below; these values are only used before dependency packages
# have been installed so the interactive PHP menu can be filtered up front.
PHP_OS_ICU_Fallback_Version() {
  case "${Platform}:${VERSION_MAIN_ID}" in
    centos:7|rhel:7) echo "50.2" ;;
    almalinux:8|rocky:8) echo "60.3" ;;
    almalinux:9|rocky:9|amzn:2023) echo "67.1" ;;
    alinux:4) echo "72.1" ;;
    almalinux:10|rocky:10) echo "74.2" ;;
    fedora:45) echo "78.3" ;;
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
    *) return 1 ;;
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
    version=$(dpkg-query -W -f='${Version}\n' libicu-dev 2>/dev/null)
    version=$(PHP_ICU_Normalize_Version "${version}") && { echo "${version}"; return 0; }
    version=$(dpkg-query -W -f='${binary:Package} ${Version}\n' 'libicu[0-9]*' 2>/dev/null |
      awk '$1 ~ /^libicu[0-9]+(:[^ ]+)?$/ { print $2; exit }')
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
    echo "${CWARNING}No tested ICU fallback is mapped for ${Platform} ${os_version}. Detected ICU ${icu_version} will be used to filter PHP versions, but this OS/PHP combination is unverified.${CEND}"
  else
    echo "${CWARNING}No tested ICU fallback is mapped for ${Platform} ${os_version}, and no installed ICU version could be detected.${CEND}"
  fi
  return 1
}

# Return 0 for a compatible system ICU, 1 for an incompatible one, and 2 when
# the OS package version is not known yet (the installer rechecks after deps).
PHP_Check_ICU_Compatibility() {
  local php_code="$1" icu_version="${2:-}" minimum maximum os_mapped=1
  [ -n "${icu_version}" ] || icu_version=$(PHP_System_ICU_Version)
  if [ -z "${icu_version}" ]; then
    PHP_ICU_OS_Compatibility_Notice
    echo "${CWARNING}Cannot determine the system ICU version yet; compatibility will be checked again after dependencies are installed.${CEND}"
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
    echo "${CFAILURE}PHP ${php_code} intl supports ICU ${minimum}-${maximum}; system ICU ${icu_version} is outside this range.${CEND}"
    PHP_ICU_Manual_Test_Advice
    return 1
  fi
  [ "${os_mapped}" -eq 0 ] && PHP_ICU_Manual_Test_Advice
  return 0
}

PHP_Highest_Compatible_Option() {
  local icu_version="$1" option php_code
  for option in 16 15 14 13 12 11 10 9 8 7 6 5 4 3 2 1; do
    php_code=$(PHP_Option_To_Code "${option}")
    PHP_ICU_Is_Compatible "${php_code}" "${icu_version}" && { echo "${option}"; return 0; }
  done
  return 1
}

# Select the OS-provided ICU for this PHP build. The bounds are checked before
# DNF/APT installs as well, because their PHP packages link to the same ICU ABI.
PHP_Prepare_ICU() {
  local php_code="$1" icu_version multiarch
  icu_version=$(PHP_System_ICU_Version)
  if [ -z "${icu_version}" ]; then
    echo "${CFAILURE}Cannot determine the system ICU version after dependency installation.${CEND}"
    PHP_ICU_OS_Compatibility_Notice
    PHP_ICU_Manual_Test_Advice
    return 1
  fi
  PHP_Check_ICU_Compatibility "${php_code}" "${icu_version}" || return 1

  multiarch=$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || true)
  export PHP_ICU_PREFIX=/usr
  export PATH="/usr/bin:${PATH}"
  export PKG_CONFIG_PATH="/usr/lib/pkgconfig:/usr/lib64/pkgconfig${multiarch:+:/usr/lib/${multiarch}/pkgconfig}"
  echo "Using system ICU ${icu_version} for PHP ${php_code}; supported range: $(PHP_ICU_Range "${php_code}")"
}
