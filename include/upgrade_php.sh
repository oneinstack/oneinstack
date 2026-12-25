#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

# Apache can proxy to FPM or load mod_php. Use the installed PHP build,
# even when an unrelated httpd binary is present.
PHP_Source_Service() {
  local options arg fpm=no apxs=no
  local -a args
  options=$("${php_install_dir}/bin/php-config" --configure-options) || return 1
  read -r -a args <<< "$options"
  for arg in "${args[@]}"; do
    arg=${arg#\'}
    arg=${arg%\'}
    case "$arg" in
      --enable-fpm|--enable-fpm=yes) fpm=yes ;;
      --disable-fpm|--enable-fpm=no) fpm=no ;;
      --without-apxs2|--with-apxs2=no) apxs=no ;;
      --with-apxs2|--with-apxs2=?*) apxs=yes ;;
    esac
  done
  case "$fpm:$apxs" in
    yes:no) echo php-fpm ;;
    no:yes) echo httpd ;;
    *) return 1 ;;
  esac
}

PHP_Upgrade_Service() {
  local name="$1" action="$2"
  if systemctl "$action" "$name" 2>/dev/null; then
    [ "$action" = stop ] || systemctl is-active --quiet "$name"
  elif service "$name" "$action"; then
    [ "$action" = stop ] || service "$name" status >/dev/null
  else
    return 1
  fi
}

Upgrade_PHP() {
  pushd ${oneinstack_dir}/src > /dev/null
  [ ! -e "${php_install_dir}" ] && echo "${CWARNING}PHP is not installed on your system! ${CEND}" && exit 1
  OLD_php_ver=`${php_install_dir}/bin/php-config --version`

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
      dnf -y ${PHP_DNF_REPO_ARGS} upgrade "${_remi_pkg}-php-*" || { popd > /dev/null; return 1; }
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
        popd > /dev/null
        return 1
      }
      NEW_php_ver=`${php_install_dir}/bin/php-config --version`
      echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}${OLD_php_ver}${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
      popd > /dev/null
      return 0
    elif [ "${_php_method}" == "apt" ] && [ -n "${_apt_pkg}" ] && command -v apt-get >/dev/null 2>&1; then
      echo
      echo "Current PHP Version: ${CMSG}${OLD_php_ver}${CEND} (APT package: ${_apt_pkg})"
      if [ "${php_flag}" != 'y' ]; then
        echo "Press Ctrl+c to cancel or Press any key to upgrade via APT..."
        char=`get_char`
      fi
      DEBIAN_FRONTEND=noninteractive apt-get -y update || { popd > /dev/null; return 1; }
      local _installed_apt_pkgs
      _installed_apt_pkgs=$(dpkg-query -W -f='${Package}\n' "${_apt_pkg}" "${_apt_pkg}-*" 2>/dev/null | tr '\n' ' ')
      if [ -n "${_installed_apt_pkgs}" ]; then
        DEBIAN_FRONTEND=noninteractive apt-get --no-install-recommends -y install --only-upgrade ${_installed_apt_pkgs} || { popd > /dev/null; return 1; }
      else
        echo "No installed PHP packages found for ${_apt_pkg}" >&2
        popd > /dev/null
        return 1
      fi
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
        popd > /dev/null
        return 1
      }
      NEW_php_ver=`${php_install_dir}/bin/php-config --version`
      echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}${OLD_php_ver}${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
      popd > /dev/null
      return 0
    fi
  fi

  local php_service
  if ! php_service=$(PHP_Source_Service); then
    echo "Cannot determine PHP-FPM or mod_php from php-config --configure-options. Upgrade cancelled." >&2
    popd > /dev/null
    return 1
  fi

  php_branch_ver=$(echo ${OLD_php_ver%.*} | tr -d '.')
  eval default_php_ver="\${php${php_branch_ver}_ver}"
  pythonCtl=python
  command -v python3 > /dev/null 2>&1 && pythonCtl=python3
  Latest_php_ver=`curl --connect-timeout 2 -m 3 -s "https://www.php.net/releases/index.php?json&version=${OLD_php_ver%.*}" | ${pythonCtl} -mjson.tool 2>/dev/null | awk '/"version"/{print $2}' | head -n 1 | sed 's/[",]//g'`
  Latest_php_ver=${Latest_php_ver:-${default_php_ver:-5.5.38}}
  echo
  echo "Current PHP Version: ${CMSG}$OLD_php_ver${CEND}"
  while :; do echo
    [ "${php_flag}" != 'y' ] && read -e -p "Please input upgrade PHP Version(Default: $Latest_php_ver): " NEW_php_ver
    NEW_php_ver=${NEW_php_ver:-${Latest_php_ver}}
    if [ "${NEW_php_ver%.*}" == "${OLD_php_ver%.*}" ]; then
      [ ! -e "php-${NEW_php_ver}.tar.gz" ] && src_url=https://www.php.net/distributions/php-${NEW_php_ver}.tar.gz && Download_src
      if [ -e "php-${NEW_php_ver}.tar.gz" ]; then
        echo "Download [${CMSG}php-${NEW_php_ver}.tar.gz${CEND}] successfully! "
      else
        echo "${CWARNING}PHP version does not exist! ${CEND}"
        popd > /dev/null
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
    tar xzf php-${NEW_php_ver}.tar.gz || { popd > /dev/null; return 1; }
    command -v patch >/dev/null 2>&1 || ${PM} -y install patch
    if [[ "${NEW_php_ver}" =~ ^5\.[3-5]\. ]]; then
      src_url=${mirror_link}/oneinstack/src/fpm-race-condition.patch && Download_src
      patch -d php-${NEW_php_ver} -p0 < fpm-race-condition.patch
    elif [[ "${NEW_php_ver}" =~ ^7\.3\. ]]; then
      src_url=${mirror_link}/oneinstack/src/php-7.3-CVE-2026-1119.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-7.3-CVE-2026-1119.patch
      src_url=${mirror_link}/oneinstack/src/php-7.3-CVE-2026-1217.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-7.3-CVE-2026-1217.patch
    elif [[ "${NEW_php_ver}" =~ ^7\.4\. ]]; then
      src_url=${mirror_link}/oneinstack/src/php-7.4-CVE-2026-109618-109619.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-7.4-CVE-2026-109618-109619.patch
      src_url=${mirror_link}/oneinstack/src/php-7.4-CVE-2026-1119.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-7.4-CVE-2026-1119.patch
      src_url=${mirror_link}/oneinstack/src/php-7.4-CVE-2026-1217.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-7.4-CVE-2026-1217.patch
    elif [[ "${NEW_php_ver}" =~ ^8\.0\. ]]; then
      src_url=${mirror_link}/oneinstack/src/php-8.0-CVE-2026-1217.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-8.0-CVE-2026-1217.patch
    elif [[ "${NEW_php_ver}" =~ ^8\.1\. ]]; then
      src_url=${mirror_link}/oneinstack/src/php-8.1-CVE-2026-109618-109619.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-8.1-CVE-2026-109618-109619.patch
      src_url=${mirror_link}/oneinstack/src/php-8.1-CVE-2026-1217.patch && Download_src
      patch -d php-${NEW_php_ver} -p1 < php-8.1-CVE-2026-1217.patch
    fi
    pushd php-${NEW_php_ver} || { popd > /dev/null; return 1; }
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
    make clean
    export PKG_CONFIG_PATH=${openssl_install_dir}/lib/pkgconfig:${curl_install_dir}/lib/pkgconfig:${freetype_install_dir}/lib/pkgconfig:/usr/local/lib/pkgconfig:$PKG_CONFIG_PATH
    local make_cmd=make install_status=0
    if [[ "${NEW_php_ver}" == 5.6.* ]]; then
      local PHP_ISOLATED_ICU_DIR PHP_ICU_PREPARED_FOR PHP_ICU_PKG_CONFIG_PATH
      if ! . "${oneinstack_dir}/include/php_icu.sh" ||
         ! . "${oneinstack_dir}/include/php56_build.sh" ||
         ! PHP56_Upgrade_Configure; then
        popd > /dev/null
        popd > /dev/null
        return 1
      fi
      make_cmd=PHP56_Make
    else
      ${php_install_dir}/bin/php -i |grep 'Configure Command' | awk -F'=>' '{print $2}' | bash
    fi
    [ -f Makefile ] && sed -i 's@-Wl,-z,max-page-size=[0-9]\+@@g; s@-Wl,-zmax-page-size=[0-9]\+@@g; s@-Wl,-zcommon-page-size=[0-9]\+@@g; s@-z,max-page-size=[0-9]\+@@g' Makefile
    if [[ "${NEW_php_ver}" =~ ^8\.[3-6]\. ]] && [ "$php_service" = php-fpm ]; then
      [ -f Makefile ] && sed -i 's@^EXTRA_LDFLAGS_PROGRAM =@EXTRA_LDFLAGS_PROGRAM = -XCClinker -pie @g' Makefile
      make EXTRA_CFLAGS="${compat_cflags} -fPIE" EXTRA_CXXFLAGS="${compat_cflags} -fPIE" ZEND_EXTRA_LIBS='-liconv' -j ${THREAD}
    else
      "$make_cmd" EXTRA_CFLAGS="${compat_cflags}" ZEND_EXTRA_LIBS='-liconv' -j ${THREAD}
    fi || {
      popd > /dev/null
      popd > /dev/null
      return 1
    }
    echo "Stopping $php_service..."
    if PHP_Upgrade_Service "$php_service" stop; then
      "$make_cmd" install || install_status=$?
      # Try to restore service even when installation failed.
      echo "Starting $php_service..."
      if ! PHP_Upgrade_Service "$php_service" start; then
        echo "Failed to start $php_service or verify it is running" >&2
        [ "$install_status" -ne 0 ] || install_status=1
      fi
    else
      echo "Failed to stop $php_service, skipping installation" >&2
      install_status=1
    fi
    popd > /dev/null
    [ "$install_status" -eq 0 ] || { popd > /dev/null; return "$install_status"; }
    echo "You have ${CMSG}successfully${CEND} upgrade from ${CWARNING}$OLD_php_ver${CEND} to ${CWARNING}${NEW_php_ver}${CEND}"
    rm -rf php-${NEW_php_ver}
  fi
  popd > /dev/null
}
