#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

PHP_IMAP_Loaded() {
  local modules
  modules=$("${php_install_dir}/bin/php" -m) || return 1
  grep -Fxiq imap <<< "${modules}"
}

PHP_Enable_IMAP() {
  local ini="${php_install_dir}/etc/php.d/04-imap.ini" tmp
  if [ -L "${ini}" ] || { [ -e "${ini}" ] && [ ! -f "${ini}" ]; }; then
    echo "Refusing to replace non-regular IMAP configuration: ${ini}" >&2
    return 1
  fi
  # Keep the previous file outside PHP's scan path until the CLI confirms loading.
  tmp=$(mktemp -d "${ini}.XXXXXX") || return 1
  if [ -f "${ini}" ] && ! ln "${ini}" "${tmp}/previous"; then
    rmdir "${tmp}"
    return 1
  fi
  if ! (echo 'extension=imap.so' > "${tmp}/new" && mv -f "${tmp}/new" "${ini}"); then
    rm -rf "${tmp}"
    return 1
  fi
  if ! PHP_IMAP_Loaded; then
    echo "PHP failed to load IMAP after enabling ${ini}" >&2
    if [ -f "${tmp}/previous" ]; then
      mv -f "${tmp}/previous" "${ini}" || return 1
    else
      rm -f "${ini}" || return 1
    fi
    rmdir "${tmp}"
    return 1
  fi
  rm -rf "${tmp}"
}

Install_pecl_imap() (
  if [ -e "${php_install_dir}/bin/phpize" ]; then
    if PHP_IMAP_Loaded 2>/dev/null; then
      echo "${CSUCCESS}PHP imap module is already enabled! ${CEND}"
      return 0
    fi
    if [ -f "${php_install_dir}/.install_method" ]; then
      local _php_method _remi_pkg _apt_pkg
      _php_method=$(awk -F= '/^method=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
      _remi_pkg=$(awk -F= '/^remi_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
      _apt_pkg=$(awk -F= '/^apt_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
      if [ "${_php_method}" == "dnf" ] && [ -n "${_remi_pkg}" ] && command -v dnf >/dev/null 2>&1; then
        type PHP_DNF_Build_Repo_Args >/dev/null 2>&1 || . "${oneinstack_dir}/include/php_dnf.sh"
        PHP_DNF_Build_Repo_Args
        dnf -y ${PHP_DNF_REPO_ARGS} install "${_remi_pkg}-php-imap" >/dev/null 2>&1 || \
          dnf -y ${PHP_DNF_REPO_ARGS} install "${_remi_pkg}-php-pecl-imap" >/dev/null 2>&1 || true
        if PHP_IMAP_Loaded 2>/dev/null; then
          echo "${CSUCCESS}PHP imap module installed successfully via DNF! ${CEND}"
          return 0
        fi
      elif [ "${_php_method}" == "apt" ] && [ -n "${_apt_pkg}" ] && command -v apt-get >/dev/null 2>&1; then
        DEBIAN_FRONTEND=noninteractive apt-get --no-install-recommends -y install "${_apt_pkg}-imap" >/dev/null 2>&1 || true
        if PHP_IMAP_Loaded 2>/dev/null; then
          echo "${CSUCCESS}PHP imap module installed successfully via APT! ${CEND}"
          return 0
        fi
      fi
    fi
    pushd ${oneinstack_dir}/src > /dev/null
    if [ "${PM}" == 'yum' ]; then
      if [ "${RHEL_ver}" == '9' ]; then
        [ ! -e /etc/yum.repos.d/remi.repo ] && cat > /etc/yum.repos.d/remi.repo << EOF
[remi]
name=Remi's RPM repository for Enterprise Linux 9 - \$basearch
mirrorlist=http://cdn.remirepo.net/enterprise/9/remi/\$basearch/mirror
enabled=0
gpgcheck=0
EOF
        dnf -y --enablerepo=remi install uw-imap-devel
      else
        yum -y install libc-client-devel
        [ ! -e /usr/lib/libc-client.so ] && ln -s /usr/lib64/libc-client.so /usr/lib/libc-client.so
      fi
    else
      apt-get -y install libc-client2007e-dev
    fi
    phpExtensionDir=$(${php_install_dir}/bin/php-config --extension-dir)
    PHP_detail_ver=$(${php_install_dir}/bin/php-config --version)
    local imap_src imap_root imap_archive url
    if [ "$("${php_install_dir}/bin/php-config" --vernum)" -ge 80400 ]; then
      # PHP 8.4 moved IMAP to PECL. The bundled ext/imap may contain only tests.
      imap_root=imap-1.0.3
      if [ "${Platform}" = centos ] && [ "${RHEL_ver}" = 7 ]; then
        export CFLAGS="${CFLAGS:--O2} -std=gnu11"
      fi
      if [ -f "${openssl_install_dir}/lib/pkgconfig/openssl.pc" ]; then
        export PKG_CONFIG_PATH="${openssl_install_dir}/lib/pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}"
      fi
      imap_archive="${imap_root}.tgz"
      local expected=0c2c0b1f94f299004be996b85a424e3d11ff65ac0a3c980db3213289a4a3faaf
      if ! echo "${expected}  ${imap_archive}" | sha256sum -c - >/dev/null 2>&1; then
        for url in https://cdn.oneinstack.com/oneinstack/src https://mirrors.oneinstack.com/oneinstack/src https://pecl.php.net/get; do
          curl -fsSL --connect-timeout 15 --retry 2 -o "${imap_archive}.part" "${url}/${imap_archive}" &&
            echo "${expected}  ${imap_archive}.part" | sha256sum -c - &&
            mv -f "${imap_archive}.part" "${imap_archive}" && break
        done
        rm -f "${imap_archive}.part"
      fi
      echo "${expected}  ${imap_archive}" | sha256sum -c - || return 1
      imap_src="${imap_root}"
    else
      imap_root="php-${PHP_detail_ver}"
      imap_archive="${imap_root}.tar.gz"
      src_url=https://www.php.net/distributions/${imap_archive} && Download_src
      imap_src="${imap_root}/ext/imap"
    fi
    if tar xzf "${imap_archive}" "${imap_src}" && (
      cd "${imap_src}" && "${php_install_dir}/bin/phpize" &&
      ./configure --with-php-config="${php_install_dir}/bin/php-config" --with-kerberos --with-imap --with-imap-ssl &&
      make -j "${THREAD}" && make install
    ) && [ -f "${phpExtensionDir}/imap.so" ]; then
      PHP_Enable_IMAP || return 1
      echo "${CSUCCESS}PHP imap module installed successfully! ${CEND}"
      rm -rf "${imap_root}"
    else
      echo "${CFAILURE}PHP imap module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
      return 1
    fi
    popd > /dev/null
  fi
)

Uninstall_pecl_imap() {
  if [ -e "${php_install_dir}/etc/php.d/04-imap.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/04-imap.ini
    echo; echo "${CMSG}PHP imap module uninstall completed${CEND}"
  elif [ -f "${php_install_dir}/.install_method" ]; then
    local _php_method _remi_pkg _apt_pkg
    _php_method=$(awk -F= '/^method=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    _remi_pkg=$(awk -F= '/^remi_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    _apt_pkg=$(awk -F= '/^apt_pkg=/{print $2}' "${php_install_dir}/.install_method" 2>/dev/null)
    if [ "${_php_method}" == "dnf" ] && [ -n "${_remi_pkg}" ] && command -v dnf >/dev/null 2>&1 && (rpm -q "${_remi_pkg}-php-imap" >/dev/null 2>&1 || rpm -q "${_remi_pkg}-php-pecl-imap" >/dev/null 2>&1); then
      dnf -y remove "${_remi_pkg}-php-imap" "${_remi_pkg}-php-pecl-imap"
      echo; echo "${CMSG}PHP imap module uninstall completed${CEND}"
    elif [ "${_php_method}" == "apt" ] && [ -n "${_apt_pkg}" ] && command -v apt-get >/dev/null 2>&1 && dpkg -s "${_apt_pkg}-imap" >/dev/null 2>&1; then
      DEBIAN_FRONTEND=noninteractive apt-get -y purge "${_apt_pkg}-imap"
      echo; echo "${CMSG}PHP imap module uninstall completed${CEND}"
    else
      echo; echo "${CWARNING}PHP imap module does not exist! ${CEND}"
    fi
  else
    echo; echo "${CWARNING}PHP imap module does not exist! ${CEND}"
  fi
}
