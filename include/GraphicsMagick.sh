#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_GraphicsMagick() (
  if "${gmagick_install_dir}/bin/gm" version >/dev/null 2>&1; then
    echo "${CWARNING}GraphicsMagick already installed! ${CEND}"
    return 0
  fi
  local src="${oneinstack_dir}/src" build
  build=$(mktemp -d "$src/.GraphicsMagick.XXXXXX") || return 1
  export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}
  if ! tar xzf "$src/GraphicsMagick-${graphicsmagick_ver}.tar.gz" -C "$build" ||
     ! cd "$build/GraphicsMagick-${graphicsmagick_ver}" ||
     ! ./configure --prefix="${gmagick_install_dir}" --enable-shared --enable-static --enable-symbol-prefix ||
     ! make -j "${THREAD}" || ! make install ||
     ! "${gmagick_install_dir}/bin/gm" version; then
    echo "${CFAILURE}GraphicsMagick install failed. Build directory: $build${CEND}" >&2
    return 1
  fi
  cd "$src" && rm -rf -- "$build"
)

Uninstall_GraphicsMagick() {
  if [ -d "${gmagick_install_dir}" ]; then
    rm -rf ${gmagick_install_dir}
    echo; echo "${CMSG}GraphicsMagick uninstall completed${CEND}"
  fi
}

Install_pecl_gmagick() (
  local src="${oneinstack_dir}/src" build version php_version extension_dir
  local bin="${php_install_dir}/bin"
  php_version=$("$bin/php-config" --version) || return 1
  extension_dir=$("$bin/php-config" --extension-dir) || return 1
  [ -n "$extension_dir" ] && [ -n "$php_version" ] || return 1
  version=${gmagick_ver}
  [[ "$php_version" == 5.* ]] && version=${gmagick_oldver}
  build=$(mktemp -d "$src/.gmagick.XXXXXX") || return 1
  export PKG_CONFIG_PATH=/usr/local/lib/pkgconfig${PKG_CONFIG_PATH:+:${PKG_CONFIG_PATH}}
  if ! tar xzf "$src/gmagick-$version.tgz" -C "$build" ||
     ! cd "$build/gmagick-$version" || ! "$bin/phpize" ||
     ! ./configure --with-php-config="$bin/php-config" --with-gmagick="${gmagick_install_dir}" ||
     ! make -j "${THREAD}" || ! make install ||
     ! "$bin/php" -n -d "extension=$extension_dir/gmagick.so" -r 'exit(extension_loaded("gmagick") ? 0 : 1);' ||
     ! echo 'extension=gmagick.so' > "${php_install_dir}/etc/php.d/03-gmagick.ini"; then
    echo "${CFAILURE}PHP gmagick install failed. Build directory: $build${CEND}" >&2
    return 1
  fi
  echo "${CSUCCESS}PHP gmagick module installed successfully! ${CEND}"
  cd "$src" && rm -rf -- "$build"
)

Uninstall_pecl_gmagick() {
  if [ -e "${php_install_dir}/etc/php.d/03-gmagick.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/03-gmagick.ini
    echo; echo "${CMSG}PHP gmagick module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP gmagick module does not exist! ${CEND}"
  fi
}
