#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

export PATH=/sbin:/bin:/usr/sbin:/usr/bin:/usr/local/sbin:/usr/local/bin
clear
printf "
#######################################################################
#       OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+      #
#                    Install/Uninstall Extensions                     #
#       For more information please visit https://oneinstack.com      #
#######################################################################
"
# Check if user is root
# shellcheck disable=SC2046
[ $(id -u) != '0' ] && { echo "${CFAILURE}Error: You must be root to run this script${CEND}"; exit 1; }

oneinstack_dir=$(dirname "`readlink -f $0`")
# shellcheck disable=SC2164
pushd ${oneinstack_dir} > /dev/null

. ./versions.txt
. ./options.conf
. ./include/color.sh
. ./include/check_os.sh
. ./include/download.sh
. ./include/get_char.sh

. ./include/composer.sh
. ./include/fail2ban.sh
. ./include/ngx_lua_waf.sh
. ./include/pecl_xlswriter.sh
. ./include/pecl_grpc.sh
. ./include/supervisor.sh
. ./include/pecl_igbinary.sh
. ./include/pecl_msgpack.sh
. ./include/pecl_zstd.sh

# get the out ip country
OUTIP_STATE=$(./include/ois.${ARCH} ip_state)

# shellcheck disable=SC2154
Show_Help() {
  echo
  echo "Usage: $0  command ...
  --help, -h                  Show this help message
  --install, -i               Install
  --uninstall, -u             Uninstall
  --composer                  Composer
  --fail2ban                  Fail2ban
  --ngx_lua_waf               Ngx_lua_waf
  --xlswriter                 PHP xlswriter
  --grpc                      PHP gRPC
  --supervisor                Supervisor
  --igbinary                  PHP igbinary
  --msgpack                   PHP msgpack
  --zstd                      PHP zstd
  "
}

ARG_NUM=$#
TEMP=`getopt -o hiu --long help,install,uninstall,composer,fail2ban,ngx_lua_waf,xlswriter,grpc,supervisor,igbinary,msgpack,zstd -- "$@" 2>/dev/null`
[ $? != 0 ] && echo "${CWARNING}ERROR: unknown argument! ${CEND}" && Show_Help && exit 1
eval set -- "${TEMP}"
while :; do
  [ -z "$1" ] && break;
  case "$1" in
    -h|--help)
      Show_Help; exit 0
      ;;
    -i|--install)
      install_flag=y; shift 1
      ;;
    -u|--uninstall)
      uninstall_flag=y; shift 1
      ;;
    --composer)
      composer_flag=y; shift 1
      ;;
    --fail2ban)
      fail2ban_flag=y; shift 1
      ;;
    --ngx_lua_waf)
      ngx_lua_waf_flag=y; shift 1
      ;;
    --xlswriter)
      xlswriter_flag=y; shift 1
      ;;
    --grpc)
      grpc_flag=y; shift 1
      ;;
    --supervisor)
      supervisor_flag=y; shift 1
      ;;
    --igbinary)
      igbinary_flag=y; shift 1
      ;;
    --msgpack)
      msgpack_flag=y; shift 1
      ;;
    --zstd)
      zstd_flag=y; shift 1
      ;;
    --)
      shift
      ;;
    *)
      echo "${CWARNING}ERROR: unknown argument! ${CEND}" && Show_Help && exit 1
      ;;
  esac
done

ACTION_FUN() {
  while :; do
    echo
    echo "Please select an action:"
    echo -e "\t${CMSG}1${CEND}. install"
    echo -e "\t${CMSG}2${CEND}. uninstall"
    read -e -p "Please input a number:(Default 1 press Enter) " ACTION
    ACTION=${ACTION:-1}
    if [[ ! "${ACTION}" =~ ^[1,2]$ ]]; then
      echo "${CWARNING}input error! Please only input number 1~2${CEND}"
    else
      [ "${ACTION}" == '1' ] && install_flag=y
      [ "${ACTION}" == '2' ] && uninstall_flag=y
      break
    fi
  done
}

Menu() {
  while :;do
    printf "
What Are You Doing?
\t${CMSG}1${CEND}. Install/Uninstall PHP Composer
\t${CMSG}2${CEND}. Install/Uninstall fail2ban
\t${CMSG}3${CEND}. Install/Uninstall ngx_lua_waf
\t${CMSG}4${CEND}. Install/Uninstall PHP xlswriter
\t${CMSG}5${CEND}. Install/Uninstall PHP gRPC
\t${CMSG}6${CEND}. Install/Uninstall Supervisor
\t${CMSG}7${CEND}. Install/Uninstall PHP igbinary
\t${CMSG}8${CEND}. Install/Uninstall PHP msgpack
\t${CMSG}9${CEND}. Install/Uninstall PHP zstd
\t${CMSG}q${CEND}. Exit
"
    read -e -p "Please input the correct option: " Number
    if [[ ! "${Number}" =~ ^[1-9,q]$ ]]; then
      echo "${CFAILURE}input error! Please only input 1~9 and q${CEND}"
    else
      case "${Number}" in
        1)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_composer
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_composer
          fi
          ;;
        2)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_fail2ban
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_fail2ban
          fi
          ;;
        3)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            # shellcheck disable=SC2154
            [ -e "${nginx_install_dir}/sbin/nginx" ] && Nginx_lua_waf
            # shellcheck disable=SC2154
            [ -e "${tengine_install_dir}/sbin/nginx" ] && Tengine_lua_waf
            enable_lua_waf
          elif [ "${uninstall_flag}" = 'y' ]; then
            disable_lua_waf
          fi
          ;;
        4)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_pecl_xlswriter || exit $?
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_pecl_xlswriter
          fi
          ;;
        5)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_pecl_grpc || exit $?
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_pecl_grpc
          fi
          ;;
        6)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_supervisor
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_supervisor
          fi
          ;;
        7)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_pecl_igbinary
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_pecl_igbinary
          fi
          ;;
        8)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_pecl_msgpack
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_pecl_msgpack
          fi
          ;;
        9)
          ACTION_FUN
          if [ "${install_flag}" = 'y' ]; then
            Install_pecl_zstd || exit $?
          elif [ "${uninstall_flag}" = 'y' ]; then
            Uninstall_pecl_zstd
          fi
          ;;
        q)
          type check_os_eol >/dev/null 2>&1 && check_os_eol
          exit
          ;;
      esac
    fi
  done
}

if [ ${ARG_NUM} == 0 ]; then
  Menu
else
  if [ "${composer_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_composer
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_composer
    fi
  fi
  if [ "${fail2ban_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_fail2ban
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_fail2ban
    fi
  fi
  if [ "${ngx_lua_waf_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      [ -e "${nginx_install_dir}/sbin/nginx" ] && Nginx_lua_waf
      [ -e "${tengine_install_dir}/sbin/nginx" ] && Tengine_lua_waf
      enable_lua_waf
    elif [ "${uninstall_flag}" = 'y' ]; then
      disable_lua_waf
    fi
  fi
  if [ "${xlswriter_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_pecl_xlswriter || exit $?
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_pecl_xlswriter
    fi
  fi
  if [ "${grpc_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_pecl_grpc || exit $?
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_pecl_grpc
    fi
  fi
  if [ "${supervisor_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_supervisor
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_supervisor
    fi
  fi
  if [ "${igbinary_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_pecl_igbinary
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_pecl_igbinary
    fi
  fi
  if [ "${msgpack_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_pecl_msgpack
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_pecl_msgpack
    fi
  fi
  if [ "${zstd_flag}" == 'y' ]; then
    if [ "${install_flag}" = 'y' ]; then
      Install_pecl_zstd || exit $?
    elif [ "${uninstall_flag}" = 'y' ]; then
      Uninstall_pecl_zstd
    fi
  fi
  type check_os_eol >/dev/null 2>&1 && check_os_eol
fi
