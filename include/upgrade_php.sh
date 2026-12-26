#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

# Determine which web/PHP service manages the installed PHP build from its
# configure options (rather than checking if an unrelated httpd binary exists).
PHP_Source_Service() {
  local arg fpm=no apxs=no
  local -a args=()
  read -r -a args <<< "$1"
  for arg in "${args[@]}"; do
    arg=${arg#\'}
    arg=${arg%\'}
    case "${arg}" in
      --enable-fpm|--enable-fpm=yes) fpm=yes ;;
      --disable-fpm|--enable-fpm=no) fpm=no ;;
      --without-apxs2|--with-apxs2=no) apxs=no ;;
      --with-apxs2|--with-apxs2=?*) apxs=yes ;;
    esac
  done
  case "${fpm}:${apxs}" in
    yes:no) echo php-fpm ;;
    no:yes) echo httpd ;;
    no:no) echo none ;;
    *) return 1 ;;
  esac
}

PHP_Upgrade_Service() {
  local name="$1" action="$2"
  if [ "${name}" == "none" ] || [ -z "${name}" ]; then
    return 0
  fi
  if [ "${action}" == "stop" ]; then
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet "${name}" 2>/dev/null; then
      systemctl stop "${name}"
      return $?
    elif command -v systemctl >/dev/null 2>&1 && systemctl stop "${name}" 2>/dev/null; then
      return 0
    elif command -v service >/dev/null 2>&1; then
      if service "${name}" stop 2>/dev/null; then
        return 0
      fi
      # SysV init scripts often return non-zero when the service is already stopped.
      ! service "${name}" status >/dev/null 2>&1
      return $?
    elif [ -x "/etc/init.d/${name}" ]; then
      "/etc/init.d/${name}" stop 2>/dev/null || ! "/etc/init.d/${name}" status >/dev/null 2>&1
      return $?
    fi
    return 1
  else
    if command -v systemctl >/dev/null 2>&1 && systemctl "${action}" "${name}" 2>/dev/null; then
      systemctl is-active --quiet "${name}"
      return $?
    elif command -v service >/dev/null 2>&1 && service "${name}" "${action}"; then
      return 0
    elif [ -x "/etc/init.d/${name}" ] && "/etc/init.d/${name}" "${action}"; then
      return 0
    fi
    return 1
  fi
}

# Filter out OneinStack-managed isolated ICU flags from a single saved env value
# while preserving any user-supplied compiler/linker flags.
PHP_Strip_Managed_ICU_Flags() {
  local key="$1" raw="$2" managed="/usr/local/oneinstack/icu"
  local tok managed_ld=no out=""
  local -a toks=()
  read -r -a toks <<< "${raw}"
  for tok in "${toks[@]}"; do
    case "${key}:${tok}" in
      LDFLAGS:-L"${managed}"/*) managed_ld=yes; continue ;;
      LDFLAGS:-Wl,--disable-new-dtags) [ "${managed_ld}" == "no" ] || continue ;;
      CPPFLAGS:-I"${managed}"/*|LDFLAGS:-Wl,-rpath,"${managed}"/*) continue ;;
    esac
    out="${out:+${out} }${tok}"
  done
  printf '%s' "${out}"
}

PHP_Upgrade_Configure() {
  local options="$1" managed="/usr/local/oneinstack/icu" intl=no custom_icu=no
  local -a saved=() args=() build_env=()
  local tok key="" value="" py_bin=""

  # Tokenize saved php-config --configure-options safely without eval or bash piping.
  command -v python3 >/dev/null 2>&1 && py_bin=python3 || { command -v python >/dev/null 2>&1 && py_bin=python || true; }
  if [ -n "${py_bin}" ]; then
    while IFS= read -r -d '' tok; do
      saved+=("${tok}")
    done < <("${py_bin}" -c '
import shlex, sys
s = sys.argv[1]
try:
    parts = shlex.split(s)
except ValueError:
    parts = s.split()
for p in parts:
    sys.stdout.write(p + "\0")
' "${options}" 2>/dev/null || true)
  fi
  if [ "${#saved[@]}" -eq 0 ] && [ -n "${options}" ]; then
    read -r -a saved <<< "${options}"
    local i
    for ((i=0; i<${#saved[@]}; i++)); do
      saved[$i]=${saved[$i]#\'}
      saved[$i]=${saved[$i]%\'}
    done
  fi

  local flush_env
  for tok in "${saved[@]}"; do
    case "${tok}" in
      --*)
        if [ -n "${key}" ]; then
          if [[ "${NEW_php_ver}" == 5.6.* ]]; then
            value=$(PHP_Strip_Managed_ICU_Flags "${key}" "${value}")
          fi
          [ -n "${value}" ] && build_env+=("${key}=${value}")
          key=""
          value=""
        fi
        case "${tok}" in
          --with-icu-dir="${managed}"/*) [[ "${NEW_php_ver}" == 5.6.* ]] && continue ;;
          --enable-intl|--enable-intl=yes|--enable-intl=shared) intl=yes ;;
          --disable-intl|--enable-intl=no) intl=no ;;
          --with-icu-dir=*) custom_icu=yes ;;
        esac
        args+=("${tok}")
        ;;
      *)
        if [[ "${tok}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
          if [ -n "${key}" ]; then
            if [[ "${NEW_php_ver}" == 5.6.* ]]; then
              value=$(PHP_Strip_Managed_ICU_Flags "${key}" "${value}")
            fi
            [ -n "${value}" ] && build_env+=("${key}=${value}")
          fi
          key="${tok%%=*}"
          value="${tok#*=}"
        elif [ -n "${key}" ]; then
          # Continuation token of an unquoted multi-word env value (e.g. CFLAGS=-O2 -march=native).
          value="${value:+${value} }${tok}"
        else
          echo "Unsupported PHP configure option format: ${tok}" >&2
          return 1
        fi
        ;;
    esac
  done
  if [ -n "${key}" ]; then
    if [[ "${NEW_php_ver}" == 5.6.* ]]; then
      value=$(PHP_Strip_Managed_ICU_Flags "${key}" "${value}")
    fi
    [ -n "${value}" ] && build_env+=("${key}=${value}")
  fi

  [ "${#args[@]}" -gt 0 ] || return 1
  if [[ "${NEW_php_ver}" == 5.6.* ]] && [ "${intl}" == "yes" ] && [ "${custom_icu}" == "no" ]; then
    PHP_Prepare_ICU 56 || return 1
  fi
  local env_kv
  (
    for env_kv in ${build_env[@]+"${build_env[@]}"}; do
      export "${env_kv}" || return 1
    done
    if [[ "${NEW_php_ver}" == 5.6.* ]]; then
      PHP56_Configure "${args[@]}"
    else
      ./configure "${args[@]}"
    fi
  )
}

PHP_Upgrade_Patch() {
  command -v patch >/dev/null 2>&1 || "${PM}" -y install patch || return 1
  local src_url="${mirror_link}/oneinstack/src/$2"
  Download_src no_kill && [ -s "$2" ] && patch -t -N -d "${source_dir}" "$1" < "$2"
}

Upgrade_PHP() (
  pushd "${oneinstack_dir}/src" > /dev/null || return 1
  [ ! -e "${php_install_dir}" ] && echo "${CWARNING}PHP is not installed on your system! ${CEND}" && exit 1
  OLD_php_ver=$("${php_install_dir}/bin/php-config" --version) || return 1
  [[ "${OLD_php_ver}" =~ ^[0-9]+\.[0-9]+\. ]] || return 1

  # Handle DNF or APT-managed PHP installations via system package manager
  if [ -f "${php_install_dir}/.install_method" ]; then
    local _php_method _remi_pkg _apt_pkg _apt_ver
    _php_method=$(awk -F= '/^method=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    _remi_pkg=$(awk -F= '/^remi_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    _apt_pkg=$(awk -F= '/^apt_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    _apt_ver=$(awk -F= '/^apt_ver=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    if [ "${_php_method}" == "dnf" ] && [ -n "${_remi_pkg}" ] && command -v dnf >/dev/null 2>&1; then
      echo
      echo "Current PHP Version: ${CMSG}${OLD_php_ver}${CEND} (DNF package: ${_remi_pkg})"
      if [ "${php_flag}" != 'y' ]; then
        echo "Press Ctrl+c to cancel or Press any key to upgrade via DNF..."
        char=`get_char`
      fi
      type PHP_DNF_Build_Repo_Args >/dev/null 2>&1 || . "${oneinstack_dir}/include/php_dnf.sh"
      PHP_DNF_Build_Repo_Args
      dnf -y ${PHP_DNF_REPO_ARGS} upgrade "${_remi_pkg}-php-*" || return 1
      # Refresh binary symlinks and prevent Remi's 10-opcache.ini from colliding with 02-opcache.ini
      local _remi_root="/opt/remi/${_remi_pkg}/root"
      local _remi_etc="/etc/opt/remi/${_remi_pkg}"
      local _bin_item
      for _bin_item in "${_remi_root}/usr/bin/"*; do
        [ -e "${_bin_item}" ] && ln -sfn "${_bin_item}" "${php_install_dir}/bin/$(basename "${_bin_item}")"
      done
      [ -e "${_remi_root}/usr/sbin/php-fpm" ] && ln -sfn "${_remi_root}/usr/sbin/php-fpm" "${php_install_dir}/sbin/php-fpm"
      if [ -f "${_remi_etc}/php.d/02-opcache.ini" ] && [ -f "${_remi_etc}/php.d/10-opcache.ini" ]; then
        /bin/mv "${_remi_etc}/php.d/10-opcache.ini" "${_remi_etc}/php.d/10-opcache.ini.remi.bak"
      fi
      systemctl stop "${_remi_pkg}-php-fpm" >/dev/null 2>&1 || true
      systemctl disable "${_remi_pkg}-php-fpm" >/dev/null 2>&1 || true
      echo "Restarting php-fpm..."
      PHP_Upgrade_Service php-fpm restart || {
        echo "Failed to restart php-fpm" >&2
        return 1
      }
      NEW_php_ver=`${php_install_dir}/bin/php-config --version`
      echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}${OLD_php_ver}${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
      return 0
    elif [ "${_php_method}" == "apt" ] && [ -n "${_apt_pkg}" ] && command -v apt-get >/dev/null 2>&1; then
      echo
      echo "Current PHP Version: ${CMSG}${OLD_php_ver}${CEND} (APT package: ${_apt_pkg})"
      if [ "${php_flag}" != 'y' ]; then
        echo "Press Ctrl+c to cancel or Press any key to upgrade via APT..."
        char=`get_char`
      fi
      DEBIAN_FRONTEND=noninteractive apt-get -y update || return 1
      # Query once without patterns: the version metapackage may be absent
      # even when CLI/FPM are installed, and virtual/not-installed entries must be excluded.
      local _packages _pkg _status _want _held=0
      local -a _installed_apt_pkgs=()
      if ! _packages=$(dpkg-query -W -f='${binary:Package} ${db:Status-Status} ${db:Status-Want}\n'); then
        echo "Cannot query installed packages for ${_apt_pkg}. Upgrade cancelled." >&2
        return 1
      fi
      while read -r _pkg _status _want; do
        case "${_pkg%%:*}" in
          "${_apt_pkg}"|"${_apt_pkg}-"*) ;;
          *) continue ;;
        esac
        [ "${_status}" == "installed" ] || continue
        if [ "${_want}" == "hold" ]; then
          echo "Skipping held package: ${_pkg}"
          _held=1
        elif [ "${_want}" == "install" ]; then
          _installed_apt_pkgs+=("${_pkg}")
        fi
      done <<< "${_packages}"
      if [ "${#_installed_apt_pkgs[@]}" -eq 0 ]; then
        if [ "${_held}" -eq 1 ]; then
          echo "No eligible ${_apt_pkg} packages to upgrade. Held packages left unchanged."
          return 0
        fi
        echo "No eligible installed PHP packages found for ${_apt_pkg}" >&2
        return 1
      fi
      DEBIAN_FRONTEND=noninteractive apt-get --no-install-recommends -y install --only-upgrade "${_installed_apt_pkgs[@]}" || return 1
      # Prevent Debian's stock 10-opcache.ini from colliding with OneinStack's 02-opcache.ini after upgrade
      if [ -n "${_apt_ver}" ] && [ -f "${php_install_dir}/etc/php.d/02-opcache.ini" ]; then
        command -v phpdismod >/dev/null 2>&1 && phpdismod -v "${_apt_ver}" opcache >/dev/null 2>&1 || true
        rm -f "/etc/php/${_apt_ver}/fpm/conf.d/"*opcache.ini "/etc/php/${_apt_ver}/cli/conf.d/"*opcache.ini 2>/dev/null || true
      fi
      systemctl stop "${_apt_pkg}-fpm" >/dev/null 2>&1 || true
      systemctl disable "${_apt_pkg}-fpm" >/dev/null 2>&1 || true
      echo "Restarting php-fpm..."
      PHP_Upgrade_Service php-fpm restart || {
        echo "Failed to restart php-fpm" >&2
        return 1
      }
      NEW_php_ver=$("${php_install_dir}/bin/php-config" --version) || return 1
      [[ "${NEW_php_ver}" =~ ^[0-9]+\.[0-9]+\. ]] || return 1
      if [ "${NEW_php_ver}" == "${OLD_php_ver}" ]; then
        echo "${CWARNING}PHP version unchanged (${OLD_php_ver}). Check available versions with: apt-cache policy ${_apt_pkg}-cli ${_apt_pkg}-fpm ${_apt_pkg}-dev${CEND}"
      else
        echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}${OLD_php_ver}${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
      fi
      return 0
    fi
  fi

  local php_service configure_options
  if ! configure_options=$("${php_install_dir}/bin/php-config" --configure-options) ||
     ! php_service=$(PHP_Source_Service "${configure_options}"); then
    echo "Cannot determine PHP SAPI service from php-config --configure-options. Upgrade cancelled." >&2
    return 1
  fi

  php_branch_ver=$(echo ${OLD_php_ver%.*} | tr -d '.')
  local version_key="php${php_branch_ver}_ver"
  default_php_ver=${!version_key:-}
  pythonCtl=python
  command -v python3 > /dev/null 2>&1 && pythonCtl=python3
  Latest_php_ver=`curl --connect-timeout 2 -m 3 -s "https://www.php.net/releases/index.php?json&version=${OLD_php_ver%.*}" | ${pythonCtl} -mjson.tool 2>/dev/null | awk '/"version"/{print $2}' | head -n 1 | sed 's/[",]//g'`
  Latest_php_ver=${Latest_php_ver:-${default_php_ver:-5.5.38}}
  echo
  echo "Current PHP Version: ${CMSG}$OLD_php_ver${CEND}"
  while :; do echo
    [ "${php_flag}" != 'y' ] && read -e -p "Please input upgrade PHP Version(Default: $Latest_php_ver): " NEW_php_ver
    NEW_php_ver=${NEW_php_ver:-${Latest_php_ver}}
    if [[ "${NEW_php_ver}" =~ ^[0-9]+\.[0-9]+\.[0-9]+([a-zA-Z]+[0-9]*)?$ ]] && [ "${NEW_php_ver%.*}" == "${OLD_php_ver%.*}" ]; then
      [ ! -e "php-${NEW_php_ver}.tar.gz" ] && src_url=https://www.php.net/distributions/php-${NEW_php_ver}.tar.gz && Download_src
      if [ -e "php-${NEW_php_ver}.tar.gz" ]; then
        echo "Download [${CMSG}php-${NEW_php_ver}.tar.gz${CEND}] successfully! "
      else
        echo "${CWARNING}PHP version does not exist! ${CEND}"
        return 1
      fi
      break
    else
      echo "${CWARNING}input error! ${CEND}Please only input '${CMSG}${OLD_php_ver%.*}.xx${CEND}'"
      [ "${php_flag}" == 'y' ] && exit 1
    fi
  done

  if [ -e "php-${NEW_php_ver}.tar.gz" ]; then
    echo "[${CMSG}php-${NEW_php_ver}.tar.gz${CEND}] found"
    if [ "${php_flag}" != 'y' ]; then
      echo "Press Ctrl+c to cancel or Press any key to continue..."
      char=`get_char`
    fi
    local build source_dir
    build=$(mktemp -d "${PWD}/.php-build.XXXXXX") || return 1
    source_dir="${build}/php-${NEW_php_ver}"
    trap 'rm -rf -- "${build}"' EXIT
    tar xzf "php-${NEW_php_ver}.tar.gz" -C "${build}" || return 1
    [ -x "${source_dir}/configure" ] || return 1
    if [[ "${NEW_php_ver}" =~ ^5\.[3-5]\. ]]; then
      PHP_Upgrade_Patch -p0 fpm-race-condition.patch || return 1
    elif [[ "${NEW_php_ver}" =~ ^7\.3\. ]]; then
      PHP_Upgrade_Patch -p1 php-7.3-CVE-2026-1119.patch || return 1
      PHP_Upgrade_Patch -p1 php-7.3-CVE-2026-1217.patch || return 1
    elif [[ "${NEW_php_ver}" =~ ^7\.4\. ]]; then
      PHP_Upgrade_Patch -p1 php-7.4-CVE-2026-109618-109619.patch || return 1
      PHP_Upgrade_Patch -p1 php-7.4-CVE-2026-1119.patch || return 1
      PHP_Upgrade_Patch -p1 php-7.4-CVE-2026-1217.patch || return 1
    elif [[ "${NEW_php_ver}" =~ ^8\.0\. ]]; then
      PHP_Upgrade_Patch -p1 php-8.0-CVE-2026-1217.patch || return 1
    elif [[ "${NEW_php_ver}" =~ ^8\.1\. ]]; then
      PHP_Upgrade_Patch -p1 php-8.1-CVE-2026-109618-109619.patch || return 1
      PHP_Upgrade_Patch -p1 php-8.1-CVE-2026-1217.patch || return 1
    fi
    cd "${source_dir}" || return 1
    if [[ "${OLD_php_ver%.*}" =~ ^7.[1-4]$|^8.[0-1]$ ]] && [ -e ext/openssl/openssl.c ] && ! grep -Eqi '^#ifdef RSA_SSLV23_PADDING' ext/openssl/openssl.c; then
      sed -i '/OPENSSL_SSLV23_PADDING/i#ifdef RSA_SSLV23_PADDING' ext/openssl/openssl.c
      sed -i '/OPENSSL_SSLV23_PADDING/a#endif' ext/openssl/openssl.c
    fi
    [ -e ext/libxml/libxml.c ] && sed -i 's/ATTRIBUTE_UNUSED/__attribute__((unused))/g' ext/libxml/libxml.c
    if [ -e ext/openssl/php_openssl.h ] && ! grep -q '^#ifndef ERR_NUM_ERRORS' ext/openssl/php_openssl.h; then
      sed -i '/struct php_openssl_errors {/i #ifndef ERR_NUM_ERRORS\n#define ERR_NUM_ERRORS 16\n#endif' ext/openssl/php_openssl.h
    fi
    for f in ext/openssl/xp_ssl.c ext/openssl/openssl.c; do
      if [ -e "${f}" ] && ! grep -q 'ASN1_STRING_get0_data(const ASN1_STRING' ${f} && ! grep -q 'define ASN1_STRING_get0_data' ${f}; then
        sed -i '1i #include <openssl/opensslv.h>\n#if OPENSSL_VERSION_NUMBER < 0x10100000L && !defined(LIBRESSL_VERSION_NUMBER)\n#define ASN1_STRING_get0_data ASN1_STRING_data\n#endif' ${f}
      fi
    done
    if [ -e ext/openssl/xp_ssl.c ]; then
      sed -i 's/san->d.iPAddress->length/ASN1_STRING_length(san->d.iPAddress)/g' ext/openssl/xp_ssl.c
      sed -i 's/san->d.iPAddress->data/ASN1_STRING_get0_data(san->d.iPAddress)/g' ext/openssl/xp_ssl.c
    fi
    if [ -e ext/openssl/openssl.c ]; then
      sed -i 's/(char \*)str->data, str->length/(char *)ASN1_STRING_get0_data(str), ASN1_STRING_length(str)/g' ext/openssl/openssl.c
      sed -i 's/timestr->data/ASN1_STRING_get0_data(timestr)/g' ext/openssl/openssl.c
      sed -i 's/extension_data->data/ASN1_STRING_get0_data(extension_data)/g' ext/openssl/openssl.c
      sed -i 's/extension_data->length/ASN1_STRING_length(extension_data)/g' ext/openssl/openssl.c
    fi
    [ -e ext/dom/lexbor/lexbor/selectors-adapted/selectors.c ] && sed -i 's@#include <libxml/dict.h>@#include <libxml/tree.h>\n#include <libxml/dict.h>@' ext/dom/lexbor/lexbor/selectors-adapted/selectors.c
    [ -e ext/hash/php_hash_sha.h ] && sed -i 's@^#  define PHP_HASH_INTRIN_SHA_RESOLVER 1@#if !defined(__GNUC__) || __GNUC__ >= 5 || (__GNUC__ == 4 \&\& __GNUC_MINOR__ >= 9)\n#  define PHP_HASH_INTRIN_SHA_RESOLVER 1\n#endif@' ext/hash/php_hash_sha.h
    [ -e Zend/zend_portability.h ] && sed -i 's@typedef std::max_align_t zend_max_align_t;@typedef max_align_t zend_max_align_t;@' Zend/zend_portability.h
    [ -e ext/pdo_sqlite/pdo_sqlite.c ] && sed -i 's@sqlite3_db_config(sqlite_handle, SQLITE_DBCONFIG_ENABLE_LOAD_EXTENSION, \([01]\), NULL)@sqlite3_enable_load_extension(sqlite_handle, \1)@g' ext/pdo_sqlite/pdo_sqlite.c
    [ -f configure ] && sed -i 's@libxml-2.0 >= 2.9.4@libxml-2.0 >= 2.9.0@g; s@zlib >= 1.2.11@zlib >= 1.2.7@g' configure
    export PKG_CONFIG_PATH=${openssl_install_dir}/lib/pkgconfig:${curl_install_dir}/lib/pkgconfig:${freetype_install_dir}/lib/pkgconfig:/usr/local/lib/pkgconfig:$PKG_CONFIG_PATH
    local make_cmd=make install_status=0
    if [[ "${NEW_php_ver}" == 5.6.* ]]; then
      local PHP_ISOLATED_ICU_DIR="" PHP_ICU_PREPARED_FOR="" PHP_ICU_PKG_CONFIG_PATH=""
      . "${oneinstack_dir}/include/php_icu.sh" || return 1
      . "${oneinstack_dir}/include/php56_build.sh" || return 1
      make_cmd=PHP56_Make
    fi
    if ! PHP_Upgrade_Configure "${configure_options}" || [ ! -s Makefile ]; then
      echo "PHP configure failed or did not generate Makefile" >&2
      return 1
    fi
    sed -i 's@-Wl,-z,max-page-size=[0-9]\+@@g; s@-Wl,-zmax-page-size=[0-9]\+@@g; s@-Wl,-zcommon-page-size=[0-9]\+@@g; s@-z,max-page-size=[0-9]\+@@g' Makefile || return 1
    if [[ "${NEW_php_ver}" =~ ^8\.[3-6]\. ]] && [ "${php_service}" == "php-fpm" ]; then
      sed -i 's@^EXTRA_LDFLAGS_PROGRAM =@EXTRA_LDFLAGS_PROGRAM = -XCClinker -pie @g' Makefile || return 1
      make EXTRA_CFLAGS="${compat_cflags} -fPIE" EXTRA_CXXFLAGS="${compat_cflags} -fPIE" ZEND_EXTRA_LIBS='-liconv' -j ${THREAD}
    else
      "${make_cmd}" EXTRA_CFLAGS="${compat_cflags}" ZEND_EXTRA_LIBS='-liconv' -j ${THREAD}
    fi || return 1
    local built_version installed_version
    if ! built_version=$(./sapi/cli/php -n -r 'echo PHP_VERSION;') ||
       [ "${built_version}" != "${NEW_php_ver}" ]; then
      echo "PHP build verification failed: expected ${NEW_php_ver}, got ${built_version:-no version}" >&2
      return 1
    fi
    if [ "${php_service}" == "none" ]; then
      "${make_cmd}" install || install_status=$?
    else
      echo "Stopping ${php_service}..."
      if PHP_Upgrade_Service "${php_service}" stop; then
        "${make_cmd}" install || install_status=$?
        echo "Starting ${php_service}..."
        if ! PHP_Upgrade_Service "${php_service}" start; then
          echo "Failed to start ${php_service} or verify it is running" >&2
          [ "${install_status}" -ne 0 ] || install_status=1
        fi
      else
        echo "Failed to stop ${php_service}, skipping installation" >&2
        install_status=1
      fi
    fi
    [ "${install_status}" -eq 0 ] || return "${install_status}"
    if ! installed_version=$("${php_install_dir}/bin/php" -n -r 'echo PHP_VERSION;') ||
       [ "${installed_version}" != "${NEW_php_ver}" ]; then
      echo "Installed PHP version does not match ${NEW_php_ver}" >&2
      return 1
    fi
    echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}${OLD_php_ver}${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
  else
    return 1
  fi
)
