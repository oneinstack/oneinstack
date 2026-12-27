#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

PHP_Is_ZTS() {
  local ext_dir="$1"
  local php_bin="${php_install_dir}/bin/php"
  local zts_val=""
  local php_info=""
  local php_ver_out=""
  if [ -x "${php_bin}" ]; then
    zts_val=$("${php_bin}" -n -r 'echo (defined("ZEND_THREAD_SAFE") && ZEND_THREAD_SAFE) ? "1" : "0";' 2>/dev/null || true)
    if [ "${zts_val}" == "1" ]; then
      return 0
    elif [ "${zts_val}" == "0" ]; then
      return 1
    fi
    php_info=$("${php_bin}" -n -i 2>/dev/null || true)
    if echo "${php_info}" | grep -Eqi '^Thread Safety[[:space:]]*=>[[:space:]]*enabled'; then
      return 0
    elif echo "${php_info}" | grep -Eqi '^Thread Safety[[:space:]]*=>[[:space:]]*disabled'; then
      return 1
    fi
    php_ver_out=$("${php_bin}" -n -v 2>/dev/null || true)
    if echo "${php_ver_out}" | grep -Eq '\(ZTS\)'; then
      return 0
    elif echo "${php_ver_out}" | grep -Eq '\(NTS\)'; then
      return 1
    fi
  fi
  [[ "${ext_dir}" == *-zts-* ]] && [[ "${ext_dir}" != *non-zts* ]]
}

Install_ionCube() {
  if [ -e "${php_install_dir}/bin/phpize" ]; then
    pushd "${oneinstack_dir}/src" > /dev/null
    PHP_detail_ver=$("${php_install_dir}/bin/php-config" --version)
    PHP_main_ver=${PHP_detail_ver%.*}
    phpExtensionDir=$("${php_install_dir}/bin/php-config" --extension-dir)
    [ ! -d "${phpExtensionDir}" ] && mkdir -p "${phpExtensionDir}"
    [ ! -d "${php_install_dir}/etc/php.d" ] && mkdir -p "${php_install_dir}/etc/php.d"
    rm -rf ioncube
    if [ -e "ioncube_loaders_lin_${SYS_ARCH_i}.tar.gz" ]; then
      tar xzf "ioncube_loaders_lin_${SYS_ARCH_i}.tar.gz"
    fi

    local loader_so=""
    if PHP_Is_ZTS "${phpExtensionDir}"; then
      loader_so="ioncube_loader_lin_${PHP_main_ver}_ts.so"
    else
      loader_so="ioncube_loader_lin_${PHP_main_ver}.so"
    fi

    if [ ! -f "ioncube/${loader_so}" ]; then
      echo "${CWARNING}Your php ${PHP_detail_ver} or platform ${TARGET_ARCH} does not support ionCube (${loader_so} not found)! ${CEND}"
      rm -rf ioncube
      popd > /dev/null
      return 1
    fi

    zend_extension="${phpExtensionDir}/${loader_so}"
    /bin/mv "ioncube/${loader_so}" "${zend_extension}"
    chmod 644 "${zend_extension}"
    rm -rf ioncube

    if [ -x "${php_install_dir}/bin/php" ]; then
      local load_check=""
      local load_rc=0
      load_check=$("${php_install_dir}/bin/php" -n -d "zend_extension=${zend_extension}" -m 2>&1) || load_rc=$?
      if [ ${load_rc} -ne 0 ] || echo "${load_check}" | grep -Eqi 'Failed loading|Unable to load|undefined symbol|cannot open shared object|wrong ELF class|not compatible|is not a valid' || ! echo "${load_check}" | grep -qi 'ionCube'; then
        echo "${CFAILURE}PHP ionCube module load verification failed! ${CEND}"
        echo "${load_check}"
        rm -f "${zend_extension}"
        popd > /dev/null
        return 1
      fi
    fi

    if [ -f "${zend_extension}" ]; then
      echo "zend_extension=${zend_extension}" > "${php_install_dir}/etc/php.d/00-ioncube.ini"
      echo "${CSUCCESS}PHP ionCube module installed successfully! ${CEND}"
    fi
    popd > /dev/null
  fi
}

Uninstall_ionCube() {
  if [ -e "${php_install_dir}/etc/php.d/00-ioncube.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/00-ioncube.ini
    echo; echo "${CMSG}PHP ionCube module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP ionCube module does not exist! ${CEND}"
  fi
}
