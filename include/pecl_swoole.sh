#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_pecl_swoole() (
  if [ -x "${php_install_dir}/bin/phpize" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/php_extension.sh" || return 1
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    phpExtensionDir=$("${php_install_dir}/bin/php-config" --extension-dir) || return 1
    PHP_detail_ver=$("${php_install_dir}/bin/php-config" --version) || return 1
    PHP_main_ver=${PHP_detail_ver%.*}
    if [[ "${PHP_main_ver}" =~ ^5.[3-6]$ ]]; then
      src_url=https://pecl.php.net/get/swoole-1.10.5.tgz && Download_src no_kill || return 1
      tar xzf swoole-1.10.5.tgz || return 1
      pushd swoole-1.10.5 > /dev/null || return 1
      "${php_install_dir}/bin/phpize" || return 1
      ./configure --with-php-config="${php_install_dir}/bin/php-config" --enable-openssl --with-openssl-dir="${openssl_install_dir}" || return 1
    elif [[ "${PHP_main_ver}" =~ ^7.[0-1]$ ]]; then
      src_url=https://pecl.php.net/get/swoole-4.5.2.tgz && Download_src no_kill || return 1
      tar xzf swoole-4.5.2.tgz || return 1
      pushd swoole-4.5.2 > /dev/null || return 1
      "${php_install_dir}/bin/phpize" || return 1
      ./configure --with-php-config="${php_install_dir}/bin/php-config" --enable-openssl --with-openssl-dir="${openssl_install_dir}" || return 1
    elif [[ "${PHP_main_ver}" =~ ^7.[2-4]$|^8.[0-1]$ ]]; then
      [[ "${PHP_main_ver}" =~ ^7 ]] && swoole_src_ver=${swoole_php7_ver} || swoole_src_ver=${swoole_oldver}
      src_url=https://pecl.php.net/get/swoole-${swoole_src_ver}.tgz && Download_src no_kill || return 1
      tar xzf swoole-${swoole_src_ver}.tgz || return 1
      pushd swoole-${swoole_src_ver} > /dev/null || return 1
      "${php_install_dir}/bin/phpize" || return 1
      ./configure --with-php-config="${php_install_dir}/bin/php-config" --enable-openssl --with-openssl-dir="${openssl_install_dir}" --enable-http2 --enable-swoole-json --enable-swoole-curl || return 1
    else
      if [ "${Platform}" == centos ] && [ "${RHEL_ver}" == 7 ]; then
        . "${oneinstack_dir}/include/php_devtoolset.sh" || return 1
        PHP_Enable_Devtoolset11 || return 1
        export PKG_CONFIG_PATH="${curl_install_dir}/lib/pkgconfig:${openssl_install_dir}/lib/pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}"
      fi
      src_url=https://pecl.php.net/get/swoole-${swoole_ver}.tgz && Download_src no_kill || return 1
      tar xzf swoole-${swoole_ver}.tgz || return 1
      pushd swoole-${swoole_ver} > /dev/null || return 1
      "${php_install_dir}/bin/phpize" || return 1
      ./configure --with-php-config="${php_install_dir}/bin/php-config" --enable-openssl --with-openssl-dir="${openssl_install_dir}" --enable-http2 --enable-swoole-json --enable-swoole-curl || return 1
    fi
    make -j ${THREAD} && make install
    local swoole_build_status=$?
    popd > /dev/null
    if [ "${swoole_build_status}" -eq 0 ] && [ -f "${phpExtensionDir}/swoole.so" ]; then
      PHP_Enable_Extension swoole 06-swoole || return 1
      echo "${CSUCCESS}PHP swoole module installed successfully! ${CEND}"
      rm -rf swoole-${swoole_ver} swoole-${swoole_oldver} swoole-${swoole_php7_ver} swoole-1.10.5 swoole-4.5.2
    else
      echo "${CFAILURE}PHP swoole module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
      [ "${swoole_build_status}" -ne 0 ] || swoole_build_status=1
      popd > /dev/null
      return "${swoole_build_status}"
    fi
    popd > /dev/null
  else
    echo "Missing PHP build tool: ${php_install_dir}/bin/phpize" >&2
    return 1
  fi
)

Uninstall_pecl_swoole() {
  if [ -e "${php_install_dir}/etc/php.d/06-swoole.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/06-swoole.ini
    echo; echo "${CMSG}PHP swoole module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP swoole module does not exist! ${CEND}"
  fi
}
