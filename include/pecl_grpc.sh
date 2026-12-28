#!/bin/bash
# Author:  OneinStack
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_pecl_grpc() (
  if [ -x "${php_install_dir}/bin/phpize" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/php_extension.sh" || return 1
    local grpc_use_gcc_toolset10=0
    if [ "${Platform}" == 'centos' ] && [ "${RHEL_ver}" == '8' ]; then
      local grpc_gcc_major=$(g++ -dumpversion 2>/dev/null | awk -F. '{print $1}')
      if [ -n "${grpc_gcc_major}" ] && [ "${grpc_gcc_major}" -lt 10 ]; then
        if [ -f /opt/rh/gcc-toolset-10/enable ]; then
          grpc_use_gcc_toolset10=1
        else
          echo "${CFAILURE}PHP grpc module requires GCC 10 or newer on CentOS 8; gcc-toolset-10 is not installed.${CEND}"
          return 1
        fi
      fi
    fi
    if [ "${Platform}" == centos ] && [ "${RHEL_ver}" == 7 ]; then
      . "${oneinstack_dir}/include/php_devtoolset.sh" || return 1
      PHP_Enable_Devtoolset11 || return 1
    fi
    pushd "${oneinstack_dir}/src" > /dev/null || return 1
    phpExtensionDir=$("${php_install_dir}/bin/php-config" --extension-dir) || return 1
    src_url=https://pecl.php.net/get/grpc-${grpc_ver}.tgz && Download_src no_kill || return 1
    tar xzf grpc-${grpc_ver}.tgz || return 1
    pushd grpc-${grpc_ver} > /dev/null || return 1
    "${php_install_dir}/bin/phpize" || return 1
    # gRPC C++ sources need ~1.5GB RAM per cc1plus job; cap parallelism by memory to avoid OOM kills
    local grpc_mem=$(awk '/MemTotal:/{t=$2} /SwapTotal:/{s=$2} END{printf "%d", (t+s)/1024}' /proc/meminfo 2>/dev/null)
    local grpc_jobs=$(( ${grpc_mem:-1536} / 1536 ))
    [ ${grpc_jobs} -lt 1 ] && grpc_jobs=1
    [ ${grpc_jobs} -gt ${THREAD} ] && grpc_jobs=${THREAD}
    (
      if [ "${grpc_use_gcc_toolset10}" == '1' ]; then
        . /opt/rh/gcc-toolset-10/enable
        export LDFLAGS="${LDFLAGS:+${LDFLAGS} }-Wl,-rpath,/opt/rh/gcc-toolset-10/root/usr/lib64"
      fi
      ./configure --with-php-config="${php_install_dir}/bin/php-config" || exit $?
      make -j ${grpc_jobs} || exit $?
      make install
    )
    local grpc_build_status=$?
    popd > /dev/null
    if [ "${grpc_build_status}" -eq 0 ] && [ -f "${phpExtensionDir}/grpc.so" ]; then
      PHP_Enable_Extension grpc 06-grpc || return 1
      echo "${CSUCCESS}PHP grpc module installed successfully! ${CEND}"
      rm -rf grpc-${grpc_ver}
    else
      echo "${CFAILURE}PHP grpc module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
      [ "${grpc_build_status}" -ne 0 ] || grpc_build_status=1
      popd > /dev/null
      return "${grpc_build_status}"
    fi
    popd > /dev/null
  else
    echo "Missing PHP build tool: ${php_install_dir}/bin/phpize" >&2
    return 1
  fi
)

Uninstall_pecl_grpc() {
  if [ -e "${php_install_dir}/etc/php.d/06-grpc.ini" ]; then
    rm -f ${php_install_dir}/etc/php.d/06-grpc.ini
    echo; echo "${CMSG}PHP grpc module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP grpc module does not exist! ${CEND}"
  fi
}
