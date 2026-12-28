#!/bin/bash
# Author:  OneinStack
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_pecl_zstd() (
  if [ -x "${php_install_dir}/bin/phpize" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/php_extension.sh" || return 1
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    phpExtensionDir=$("${php_install_dir}/bin/php-config" --extension-dir) || return 1
    PHP_detail_ver=$("${php_install_dir}/bin/php-config" --version) || return 1
    PHP_main_ver=${PHP_detail_ver%.*}
    if [[ "${PHP_main_ver}" =~ ^7\.[0-4]$|^8\.[0-6]$ ]]; then
      src_url=https://pecl.php.net/get/zstd-${zstd_ver}.tgz && Download_src no_kill || return 1
      tar xzf zstd-${zstd_ver}.tgz || return 1
      pushd zstd-${zstd_ver} > /dev/null || return 1
      "${php_install_dir}/bin/phpize" || return 1
      # GCC 4.8 defaults to GNU89, which cannot parse PHP 8.4 hash headers.
      if [ "${Platform}" = centos ] && [ "${RHEL_ver}" = 7 ] && [ "${PHP_main_ver}" = 8.4 ]; then
        local -x CFLAGS="${CFLAGS:--O2} -std=gnu11"
      fi
      ./configure --with-php-config="${php_install_dir}/bin/php-config" || return 1
      make -j "${THREAD}" && make install || return $?
      popd > /dev/null
      if [ -f "${phpExtensionDir}/zstd.so" ]; then
        PHP_Enable_Extension zstd 04-zstd || return 1
        echo "${CSUCCESS}PHP zstd module installed successfully! ${CEND}"
        rm -rf zstd-${zstd_ver}
      else
        echo "${CFAILURE}PHP zstd module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
        return 1
      fi
    else
      echo; echo "${CWARNING}Your php ${PHP_detail_ver} does not support zstd! ${CEND}"
      return 1
    fi
    popd > /dev/null
  else
    echo "Missing PHP build tool: ${php_install_dir}/bin/phpize" >&2
    return 1
  fi
)

Uninstall_pecl_zstd() {
  if [ -e "${php_install_dir}/etc/php.d/04-zstd.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/04-zstd.ini
    echo; echo "${CMSG}PHP zstd module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP zstd module does not exist! ${CEND}"
  fi
}
