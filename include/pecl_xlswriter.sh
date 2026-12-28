#!/bin/bash
# Author:  OneinStack
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_pecl_xlswriter() (
  if [ -x "${php_install_dir}/bin/phpize" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/php_extension.sh" || return 1
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    phpExtensionDir=$("${php_install_dir}/bin/php-config" --extension-dir) || return 1
    PHP_detail_ver=$("${php_install_dir}/bin/php-config" --version) || return 1
    PHP_main_ver=${PHP_detail_ver%.*}
    src_url=https://pecl.php.net/get/xlswriter-${xlswriter_ver}.tgz && Download_src no_kill || return 1
    tar xzf xlswriter-${xlswriter_ver}.tgz || return 1
    pushd xlswriter-${xlswriter_ver} > /dev/null || return 1
    "${php_install_dir}/bin/phpize" || return 1
    # xlswriter uses loop declarations unsupported in GCC 4.8 default mode.
    if [ "${Platform}" = centos ] && [ "${RHEL_ver}" = 7 ]; then
      local -x CFLAGS="${CFLAGS:--O2} -std=gnu11"
    fi
    ./configure --with-php-config="${php_install_dir}/bin/php-config" --enable-reader || return 1
    make -j "${THREAD}" && make install || return $?
    popd > /dev/null
    if [ -f "${phpExtensionDir}/xlswriter.so" ]; then
      PHP_Enable_Extension xlswriter 06-xlswriter || return 1
      echo "${CSUCCESS}PHP xlswriter module installed successfully! ${CEND}"
      rm -rf xlswriter-${xlswriter_ver}
    else
      echo "${CFAILURE}PHP xlswriter module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
      return 1
    fi
    popd > /dev/null
  else
    echo "Missing PHP build tool: ${php_install_dir}/bin/phpize" >&2
    return 1
  fi
)

Uninstall_pecl_xlswriter() {
  if [ -e "${php_install_dir}/etc/php.d/06-xlswriter.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/06-xlswriter.ini
    echo; echo "${CMSG}PHP xlswriter module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP xlswriter module does not exist! ${CEND}"
  fi
}
