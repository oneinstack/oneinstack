#!/bin/bash

# CentOS 7's GCC 4.8 lacks C++14 (Swoole) and C++17 (gRPC).
# Run inside the extension build subshell to keep the system compiler unchanged.
PHP_Enable_Devtoolset11() {
  local enable=/opt/rh/devtoolset-11/enable
  local repo=/etc/yum.repos.d/CentOS-SCLo-scl-rh.repo
  local url='https://vault.centos.org/7.9.2009/sclo/$basearch/rh/'
  if ! rpm -q devtoolset-11-gcc-c++ >/dev/null 2>&1; then
    [ -f "${repo}" ] || yum -y install centos-release-scl-rh || return 1
    [ "${OUTIP_STATE}" = China ] && url='https://mirrors.aliyun.com/centos-vault/7.9.2009/sclo/$basearch/rh/'
    sed -i '/^\[centos-sclo-rh\]$/,/^\[/ {
      s|^#baseurl=http://mirror\.centos\.org/centos/7/sclo/.*|baseurl='"${url}"'|
      s|^mirrorlist=http://mirrorlist\.centos\.org|#&|
    }' "${repo}" || return 1
    yum -y install devtoolset-11-gcc-c++ || return 1
  fi
  . "${enable}" || return 1
  export CC=/opt/rh/devtoolset-11/root/usr/bin/gcc
  export CXX=/opt/rh/devtoolset-11/root/usr/bin/g++
  [ -x "${CC}" ] && [ -x "${CXX}" ]
}
