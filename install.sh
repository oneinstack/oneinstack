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
set -o pipefail
clear
printf "
#######################################################################
#       OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+      #
#       For more information please visit https://oneinstack.com      #
#######################################################################
"
# Check if user is root
[ $(id -u) != "0" ] && { echo "${CFAILURE}Error: You must be root to run this script${CEND}"; exit 1; }

oneinstack_dir=$(dirname "`readlink -f $0`")
pushd ${oneinstack_dir} > /dev/null
. ./versions.txt
. ./options.conf
. ./include/color.sh
. ./include/check_os.sh
. ./include/php_dnf.sh
. ./include/php_icu.sh
. ./include/check_dir.sh
. ./include/download.sh
. ./include/get_char.sh

dbrootpwd=`< /dev/urandom tr -dc A-Za-z0-9 | head -c8`
dbpostgrespwd=`< /dev/urandom tr -dc A-Za-z0-9 | head -c8`
dbmongopwd=`< /dev/urandom tr -dc A-Za-z0-9 | head -c8`
dbclickhousepwd=`< /dev/urandom tr -dc A-Za-z0-9 | head -c8`
xcachepwd=`< /dev/urandom tr -dc A-Za-z0-9 | head -c8`
dbinstallmethod=1

version() {
  echo "version: 2.8"
  echo "updated date: 2026-09-17"
}


Show_Help() {
  version
  echo "Usage: $0  command ...[parameters]....
  --help, -h                  Show this help message, more information see install.log
  --version, -v, -V           Show version
  --nginx_option [1-4]        Install Nginx server version
  --apache                    Install Apache server
  --apache_mode_option [1-2]  Apache2.4 mode, 1(default): php-fpm, 2: mod_php
  --apache_mpm_option [1-3]   Apache2.4 MPM, 1(default): event, 2: prefork, 3: worker
  --php_option [1-16]         Install PHP version
  --php_install_method [auto|dnf|apt|source]
                              PHP install method (default: auto, prefers DNF/APT with auto-fallback to source)
  --mphp_ver [53~86]          Install another PHP version (PATH: ${php_install_dir}\${mphp_ver})
  --mphp_addons               Only install another PHP addons
  --phpcache_option [1-4]     Install PHP opcode cache, default: 1 opcache
  --php_extensions [ext name] Install PHP extensions, include zendguardloader,ioncube,
                              sourceguardian,imagick,gmagick,fileinfo,imap,ldap,calendar,phalcon,
                              yaf,yar,redis,memcached,memcache,mongodb,swoole,xdebug,xlswriter,grpc,
                              igbinary,msgpack,zstd
  --nodejs                    Install Nodejs (default: Node.js 26 LTS)
  --nodejs_option [1-3|26|24|16] Install Nodejs version (1/26: Node.js 26 LTS, 2/24: Node.js 24 LTS, 3/16: Node.js 16)
  --tomcat_option [1-5]       Install Tomcat version
  --jdk_option [1-4]          Install JDK version (1: JDK8, 2: JDK11, 3: JDK17, 4: JDK21)
  --db_option [0-22]          Install DB version (13: PostgreSQL 18, 15: MySQL 9.7 LTS, 16: Percona 8.4 LTS, 17: MariaDB 12.3 LTS, 18-21: PostgreSQL 17-14, 22: PostgreSQL 19)
  --dbinstallmethod [1-2]     DB install method, default: 1 binary install
  --dbrootpwd [password]      DB super password
  --dbclickhousepwd [password] ClickHouse password
  --pureftpd                  Install Pure-Ftpd
  --redis                     Install Redis
  --valkey                    Install Valkey
  --memcached                 Install Memcached
  --clickhouse                Install ClickHouse
  --phpmyadmin                Install phpMyAdmin
  --skip-unsupported          Skip selected components unsupported on this OS and continue
  --ssh_port [No.]            SSH port
  --firewall                  Enable firewall
  --md5sum                    Check md5sum
  --reboot                    Restart the server after installation
  "
}
skipped_components=""

Record_Skipped_Component() {
  skipped_components="${skipped_components:+${skipped_components}; }$1"
}

Skip_Unsupported_Component() {
  local component="$1"
  local reason="$2"
  local answer=""

  echo "${CWARNING}${component} cannot be installed with the selected OS/options: ${reason}${CEND}"
  if [ "${skip_unsupported_flag:-n}" == 'y' ]; then
    answer=y
  elif [ -t 0 ]; then
    read -r -p "Skip ${component}, install it manually later, and continue with the remaining components? [y/N]: " answer
  else
    echo "${CWARNING}Non-interactive run: add --skip-unsupported to skip this component and continue.${CEND}"
    return 1
  fi

  [[ "${answer}" =~ ^[Yy]$ ]] || {
    echo "${CWARNING}Installation stopped because ${component} was not skipped.${CEND}"
    return 1
  }

  Record_Skipped_Component "${component}"
  echo "${CMSG}${component} skipped; the remaining selected components will continue installing.${CEND}"
  return 0
}

Skip_PHP_Component() {
  local kind="$1"
  local php_code="$2"
  local reason="$3"
  local php_version="${php_code:0:1}.${php_code:1:1}"
  local component="PHP ${php_version}"

  [ "${kind}" == 'mphp' ] && component="${component} (MPHP)"
  Skip_Unsupported_Component "${component}" "${reason}" || return 1

  if [ "${kind}" == 'mphp' ]; then
    mphp_ver=""
    mphp_flag=n
  else
    php_option=""
    php_flag=n
  fi
  return 0
}

Normalize_Skipped_PHP_Dependencies() {
  if [ -z "${php_option}" ] && [ ! -e "${php_install_dir}/bin/phpize" ] && [ "${phpmyadmin_flag}" == 'y' ]; then
    echo "${CWARNING}Skipping phpMyAdmin: no primary PHP selected and ${php_install_dir}/bin/phpize not found.${CEND}"
    Record_Skipped_Component "phpMyAdmin"
    phpmyadmin_flag=n
  fi
  # Never redirect add-ons requested only for MPHP to the primary installation.
  [ -n "${mphp_ver}" ] && return 0
  if [ "${mphp_addons_flag}" != 'y' ] && { [ -n "${php_option}" ] || [ -e "${php_install_dir}/bin/phpize" ]; }; then
    return 0
  fi
  if [ -n "${phpcache_option}" ] || [ -n "${php_extensions}" ] || [ -n "${phpext_option}" ]; then
    if [ "${mphp_addons_flag}" == 'y' ]; then
      echo "${CWARNING}Skipping MPHP add-ons: no additional PHP version selected.${CEND}"
      Record_Skipped_Component "MPHP add-ons"
    else
      echo "${CWARNING}Skipping PHP add-ons: no PHP selected and ${php_install_dir}/bin/phpize not found.${CEND}"
      Record_Skipped_Component "selected PHP add-ons"
    fi
    phpcache_option=""
    php_extensions=""
    phpext_option=""
    pecl_zendguardloader=0 pecl_ioncube=0 pecl_sourceguardian=0 pecl_imagick=0 pecl_gmagick=0
    pecl_fileinfo=0 pecl_imap=0 pecl_ldap=0 pecl_calendar=0 pecl_phalcon=0 pecl_yaf=0 pecl_yar=0
    pecl_redis=0 pecl_memcached=0 pecl_memcache=0 pecl_mongodb=0 pecl_swoole=0
    pecl_xdebug=0 pecl_xlswriter=0 pecl_grpc=0 pecl_igbinary=0 pecl_msgpack=0 pecl_zstd=0
  fi
}

ARG_NUM=$#
TEMP=`getopt -o hvV --long help,version,nginx_option:,apache,apache_mode_option:,apache_mpm_option:,php_option:,php_install_method:,mphp_ver:,mphp_addons,phpcache_option:,php_extensions:,nodejs,nodejs_option:,tomcat_option:,jdk_option:,db_option:,dbrootpwd:,dbclickhousepwd:,dbinstallmethod:,pureftpd,redis,valkey,memcached,clickhouse,phpmyadmin,skip-unsupported,ssh_port:,firewall,md5sum,reboot -- "$@" 2>/dev/null`
[ $? != 0 ] && echo "${CWARNING}ERROR: unknown argument! ${CEND}" && Show_Help && exit 1
eval set -- "${TEMP}"
while :; do
  [ -z "$1" ] && break;
  case "$1" in
  -h | --help)
    Show_Help
    exit 0
    ;;
  -v | -V | --version)
    version
    exit 0
    ;;
  --nginx_option)
    nginx_option=$2
    shift 2
    [[ ! ${nginx_option} =~ ^[1-4]$ ]] && {
      echo "${CWARNING}nginx_option input error! Please only input number 1~4${CEND}"
      exit 1
    }
    [ -e "${nginx_install_dir}/sbin/nginx" ] && {
      echo "${CWARNING}Nginx already installed! ${CEND}"
      unset nginx_option
    }
    [ -e "${tengine_install_dir}/sbin/nginx" ] && {
      echo "${CWARNING}Tengine already installed! ${CEND}"
      unset nginx_option
    }
    [ -e "${openresty_install_dir}/nginx/sbin/nginx" ] && {
      echo "${CWARNING}OpenResty already installed! ${CEND}"
      unset nginx_option
    }
    [ -e "${caddy_install_dir}/bin/caddy" ] && {
      echo "${CWARNING}Caddy already installed! ${CEND}"
      unset nginx_option
    }
    ;;
  --apache)
    apache_flag=y
    shift 1
    [ -e "${apache_install_dir}/bin/httpd" ] && {
      echo "${CWARNING}Aapche already installed! ${CEND}"
      unset apache_flag
    }
    ;;
  --apache_mode_option)
    apache_mode_option=$2
    shift 2
    [[ ! ${apache_mode_option} =~ ^[1-2]$ ]] && {
      echo "${CWARNING}apache_mode_option input error! Please only input number 1~2${CEND}"
      exit 1
    }
    ;;
  --apache_mpm_option)
    apache_mpm_option=$2
    shift 2
    [[ ! ${apache_mpm_option} =~ ^[1-3]$ ]] && {
      echo "${CWARNING}apache_mpm_option input error! Please only input number 1~3${CEND}"
      exit 1
    }
    ;;
  --php_option)
    php_option=$2
    shift 2
    [[ ! ${php_option} =~ ^[1-9]$|^1[0-6]$ ]] && {
      echo "${CWARNING}php_option input error! Please only input number 1~16${CEND}"
      exit 1
    }
    [ -e "${php_install_dir}/bin/phpize" ] && {
      echo "${CWARNING}PHP already installed! ${CEND}"
      unset php_option
    }
    ;;
  --php_install_method)
    php_install_method=$2
    shift 2
    [[ ! "${php_install_method}" =~ ^(auto|dnf|apt|source)$ ]] && {
      echo "${CWARNING}php_install_method input error! Please only input 'auto', 'dnf', 'apt' or 'source'${CEND}"
      exit 1
    }
    ;;
  --mphp_ver)
    mphp_ver=$2
    mphp_flag=y
    shift 2
    [[ ! "${mphp_ver}" =~ ^5[3-6]$|^7[0-4]$|^8[0-6]$ ]] && {
      echo "${CWARNING}mphp_ver input error! Please only input number 53~86${CEND}"
      exit 1
    }
    ;;
  --mphp_addons)
    mphp_addons_flag=y
    shift 1
    ;;
  --phpcache_option)
    phpcache_option=$2
    shift 2
    ;;
  --php_extensions)
    php_extensions=$2
    shift 2
    [ -n "$(echo ${php_extensions} | grep -w zendguardloader)" ] && pecl_zendguardloader=1
    [ -n "$(echo ${php_extensions} | grep -w ioncube)" ] && pecl_ioncube=1
    [ -n "$(echo ${php_extensions} | grep -w sourceguardian)" ] && pecl_sourceguardian=1
    [ -n "$(echo ${php_extensions} | grep -w imagick)" ] && pecl_imagick=1
    [ -n "$(echo ${php_extensions} | grep -w gmagick)" ] && pecl_gmagick=1
    [ -n "$(echo ${php_extensions} | grep -w fileinfo)" ] && pecl_fileinfo=1
    [ -n "$(echo ${php_extensions} | grep -w imap)" ] && pecl_imap=1
    [ -n "$(echo ${php_extensions} | grep -w ldap)" ] && pecl_ldap=1
    [ -n "$(echo ${php_extensions} | grep -w calendar)" ] && pecl_calendar=1
    [ -n "$(echo ${php_extensions} | grep -w phalcon)" ] && pecl_phalcon=1
    [ -n "$(echo ${php_extensions} | grep -w yaf)" ] && pecl_yaf=1
    [ -n "$(echo ${php_extensions} | grep -w yar)" ] && pecl_yar=1
    [ -n "$(echo ${php_extensions} | grep -w redis)" ] && pecl_redis=1
    [ -n "$(echo ${php_extensions} | grep -w memcached)" ] && pecl_memcached=1
    [ -n "$(echo ${php_extensions} | grep -w memcache)" ] && pecl_memcache=1
    [ -n "$(echo ${php_extensions} | grep -w mongodb)" ] && pecl_mongodb=1
    [ -n "$(echo ${php_extensions} | grep -w swoole)" ] && pecl_swoole=1
    [ -n "$(echo ${php_extensions} | grep -w xdebug)" ] && pecl_xdebug=1
    [ -n "$(echo ${php_extensions} | grep -w xlswriter)" ] && pecl_xlswriter=1
    [ -n "$(echo ${php_extensions} | grep -w grpc)" ] && pecl_grpc=1
    [ -n "$(echo ${php_extensions} | grep -w igbinary)" ] && pecl_igbinary=1
    [ -n "$(echo ${php_extensions} | grep -w msgpack)" ] && pecl_msgpack=1
    [ -n "$(echo ${php_extensions} | grep -w zstd)" ] && pecl_zstd=1
    ;;
  --nodejs)
    nodejs_flag=y
    shift 1
    [ -e "${nodejs_install_dir}/bin/node" ] && {
      [ -z "${nodejs_installed_warned}" ] && echo "${CWARNING}Nodejs already installed! ${CEND}"
      nodejs_installed_warned=1
      unset nodejs_flag nodejs_option
    }
    ;;
  --nodejs_option)
    nodejs_option=$2
    nodejs_flag=y
    shift 2
    [[ ! ${nodejs_option} =~ ^(1|2|3|16|24|26)$ ]] && {
      echo "${CWARNING}nodejs_option input error! Please only input 1(26), 2(24) or 3(16)${CEND}"
      exit 1
    }
    [ -e "${nodejs_install_dir}/bin/node" ] && {
      [ -z "${nodejs_installed_warned}" ] && echo "${CWARNING}Nodejs already installed! ${CEND}"
      nodejs_installed_warned=1
      unset nodejs_flag nodejs_option
    }
    ;;
  --tomcat_option)
    tomcat_option=$2
    shift 2
    [[ ! ${tomcat_option} =~ ^[1-5]$ ]] && {
      echo "${CWARNING}tomcat_option input error! Please only input number 1~5${CEND}"
      exit 1
    }
    [ -e "$tomcat_install_dir/conf/server.xml" ] && {
      echo "${CWARNING}Tomcat already installed! ${CEND}"
      unset tomcat_option
    }
    ;;
  --jdk_option)
    jdk_option=$2
    shift 2
    [[ ! ${jdk_option} =~ ^[1-4]$ ]] && {
      echo "${CWARNING}jdk_option input error! Please only input number 1~4${CEND}"
      exit 1
    }
    ;;
  --db_option)
    db_option=$2
    shift 2
    if [[ "${db_option}" =~ ^[0-9]$|^1[0-9]$|^2[0-2]$ ]]; then
      if [[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]]; then
        [ -e "${pgsql_install_dir}/bin/psql" ] && {
          echo "${CWARNING}PostgreSQL already installed! ${CEND}"
          unset db_option
        }
      elif [ "${db_option}" == '14' ]; then
        [ -e "${mongo_install_dir}/bin/mongod" ] && {
          echo "${CWARNING}MongoDB already installed! ${CEND}"
          unset db_option
        }
      else
        [ -d "${db_install_dir}/support-files" ] && {
          echo "${CWARNING}MySQL already installed! ${CEND}"
          unset db_option
        }
      fi
    else
      echo "${CWARNING}db_option input error! Please only input number 0~22${CEND}"
      exit 1
    fi
    ;;
  --dbrootpwd)
    dbrootpwd=$2
    shift 2
    dbpostgrespwd="${dbrootpwd}"
    dbmongopwd="${dbrootpwd}"
    ;;
  --dbclickhousepwd)
    dbclickhousepwd=$2
    shift 2
    ;;
  --dbinstallmethod)
    dbinstallmethod=$2
    shift 2
    [[ ! ${dbinstallmethod} =~ ^[1-2]$ ]] && {
      echo "${CWARNING}dbinstallmethod input error! Please only input number 1~2${CEND}"
      exit 1
    }
    ;;
  --pureftpd)
    pureftpd_flag=y
    shift 1
    [ -e "${pureftpd_install_dir}/sbin/pure-ftpwho" ] && {
      echo "${CWARNING}Pure-FTPd already installed! ${CEND}"
      unset pureftpd_flag
    }
    ;;
  --redis)
    redis_flag=y
    shift 1
    [ -e "${redis_install_dir}/bin/redis-server" ] && {
      echo "${CWARNING}redis-server already installed! ${CEND}"
      unset redis_flag
    }
    ;;
  --valkey)
    valkey_flag=y
    shift 1
    [ -e "${valkey_install_dir}/bin/valkey-server" ] && {
      echo "${CWARNING}valkey-server already installed! ${CEND}"
      unset valkey_flag
    }
    ;;
  --memcached)
    memcached_flag=y
    shift 1
    [ -e "${memcached_install_dir}/bin/memcached" ] && {
      echo "${CWARNING}memcached-server already installed! ${CEND}"
      unset memcached_flag
    }
    ;;
  --clickhouse)
    clickhouse_flag=y
    shift 1
    [ -e "${clickhouse_install_dir}/bin/clickhouse-server" ] && {
      echo "${CWARNING}clickhouse-server already installed! ${CEND}"
      unset clickhouse_flag
    }
    ;;
  --phpmyadmin)
    phpmyadmin_flag=y
    shift 1
    [ -d "${wwwroot_dir}/default/phpMyAdmin" ] && {
      echo "${CWARNING}phpMyAdmin already installed! ${CEND}"
      unset phpmyadmin_flag
    }
    ;;
  --skip-unsupported)
    skip_unsupported_flag=y
    shift 1
    ;;
  --ssh_port)
    ssh_port=$2
    shift 2
    ;;
  --firewall)
    firewall_flag=y
    shift 1
    ;;
    --md5sum)
      md5sum_flag=y; shift 1
	;;
  --reboot)
    reboot_flag=y
    shift 1
    ;;
  --)
    shift
    ;;
  *)
    echo "${CWARNING}ERROR: unknown argument! ${CEND}" && Show_Help && exit 1
    ;;
  esac
done

# Check md5sum
if [ ${ARG_NUM} == 0 ] && [ ! -e ~/.oneinstack ]; then
  # Check md5sum
  while :; do echo
    read -e -p "Do you want to check md5sum? [y/n]: " md5sum_flag
    if [[ ! ${md5sum_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      break
    fi
  done
fi
if [ "${md5sum_flag}" == 'y' ]; then
  [ -e "${oneinstack_dir}.tar.gz" ] && oneinstack_file=${oneinstack_dir}.tar.gz
  [ -e "${oneinstack_dir}-full.tar.gz" ] && oneinstack_file=${oneinstack_dir}-full.tar.gz
  oneinstack_tgz=${oneinstack_file##*/}
  if [ -e "${oneinstack_file}" ]; then
    now_oneinstack_md5=$(md5sum ${oneinstack_file} | awk '{print $1}')
    latest_oneinStack_md5=$(curl --connect-timeout 3 -m 5 -s ${mirror_link}/md5sum.txt | grep ${oneinstack_tgz} | awk '{print $1}')
    if [ "${now_oneinstack_md5}" != "${latest_oneinStack_md5}" ]; then
      echo "${CFAILURE}Error: The md5 value of the installation package does not match the official website, please download again, url: ${mirror_link}/${oneinstack_tgz}${CEND}"
      exit 1
    fi
  else
    echo "${CFAILURE}Error: ${oneinstack_file} does not exist${CEND}"
    exit 1
  fi
fi

# Use default SSH port 22. If you use another SSH port on your server
if [ -e "/etc/ssh/sshd_config" ]; then
  [ -z "`grep ^Port /etc/ssh/sshd_config`" ] && now_ssh_port=22 || now_ssh_port=`grep ^Port /etc/ssh/sshd_config | awk '{print $2}' | head -1`
  while :; do echo
    [ ${ARG_NUM} == 0 ] && read -e -p "Please input SSH port(Default: ${now_ssh_port}): " ssh_port
    ssh_port=${ssh_port:-${now_ssh_port}}
    if [ ${ssh_port} -eq 22 >/dev/null 2>&1 -o ${ssh_port} -gt 1024 >/dev/null 2>&1 -a ${ssh_port} -lt 65535 >/dev/null 2>&1 ]; then
      break
    else
      echo "${CWARNING}input error! Input range: 22,1025~65534${CEND}"
      exit 1
    fi
  done

  if [ -z "`grep ^Port /etc/ssh/sshd_config`" -a "${ssh_port}" != '22' ]; then
    sed -i "s@^#Port.*@&\nPort ${ssh_port}@" /etc/ssh/sshd_config
  elif [ -n "`grep ^Port /etc/ssh/sshd_config`" ]; then
    sed -i "s@^Port.*@Port ${ssh_port}@" /etc/ssh/sshd_config
  fi
fi

if [ ${ARG_NUM} == 0 ]; then
  if [ ! -e ~/.oneinstack ]; then
    # check firewall
    while :; do echo
      read -e -p "Do you want to enable firewall? [y/n]: " firewall_flag
      if [[ ! ${firewall_flag} =~ ^[y,n]$ ]]; then
        echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
      else
        break
      fi
    done
  fi

  # check Web server
  while :; do echo
    read -e -p "Do you want to install Web server? [y/n]: " web_flag
    if [[ ! ${web_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      if [ "${web_flag}" == 'y' ]; then
        # Nginx/Tegine/OpenResty
        while :; do
          echo
          echo 'Please select Web server type:'
          echo -e "\t${CMSG}1${CEND}. Install Nginx"
          echo -e "\t${CMSG}2${CEND}. Install Tengine"
          echo -e "\t${CMSG}3${CEND}. Install OpenResty"
          echo -e "\t${CMSG}4${CEND}. Install Caddy"
          echo -e "\t${CMSG}5${CEND}. Do not install"
          read -e -p "Please input a number:(Default 1 press Enter) " nginx_option
          nginx_option=${nginx_option:-1}
          if [[ ! ${nginx_option} =~ ^[1-5]$ ]]; then
            echo "${CWARNING}input error! Please only input number 1~5${CEND}"
          else
            [ "${nginx_option}" != '5' -a -e "${nginx_install_dir}/sbin/nginx" ] && {
              echo "${CWARNING}Nginx already installed! ${CEND}"
              unset nginx_option
            }
            [ "${nginx_option}" != '5' -a -e "${tengine_install_dir}/sbin/nginx" ] && {
              echo "${CWARNING}Tengine already installed! ${CEND}"
              unset nginx_option
            }
            [ "${nginx_option}" != '5' -a -e "${openresty_install_dir}/nginx/sbin/nginx" ] && {
              echo "${CWARNING}OpenResty already installed! ${CEND}"
              unset nginx_option
            }
            [ "${nginx_option}" != '5' -a -e "${caddy_install_dir}/bin/caddy" ] && {
              echo "${CWARNING}Caddy already installed! ${CEND}"
              unset nginx_option
            }
            break
          fi
        done
        if [[ ${nginx_option} =~ ^[1-3]$ ]]; then
          # Apache
          while :; do
            echo
            read -e -p "Do you want to install Apache? [y/n]: " apache_flag
            if [[ ! ${apache_flag} =~ ^[y,n]$ ]]; then
              echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
            else
              [ "${apache_flag}" == 'y' -a -e "${apache_install_dir}/bin/httpd" ] && {
                echo "${CWARNING}Aapche already installed! ${CEND}"
                unset apache_flag
              }
              break
            fi
          done
          # Apache2.4 mode and Apache2.4 MPM
          if [ "${apache_flag}" == 'y' -o -e "${apache_install_dir}/bin/httpd" ]; then
            while :; do
              echo
              echo 'Please select Apache mode:'
              echo -e "\t${CMSG}1${CEND}. php-fpm"
              echo -e "\t${CMSG}2${CEND}. mod_php"
              read -e -p "Please input a number:(Default 1 press Enter) " apache_mode_option
              apache_mode_option=${apache_mode_option:-1}
              if [[ ! ${apache_mode_option} =~ ^[1-2]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~2${CEND}"
              else
                break
              fi
            done
            while :; do
              echo
              echo 'Please select Apache MPM:'
              echo -e "\t${CMSG}1${CEND}. event"
              echo -e "\t${CMSG}2${CEND}. prefork"
              echo -e "\t${CMSG}3${CEND}. worker"
              read -e -p "Please input a number:(Default 1 press Enter) " apache_mpm_option
              apache_mpm_option=${apache_mpm_option:-1}
              if [[ ! ${apache_mpm_option} =~ ^[1-3]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~3${CEND}"
              else
                break
              fi
            done
          fi
          # Tomcat
          while :; do
            echo
            echo 'Please select tomcat server:'
            echo -e "\t${CMSG}1${CEND}. Install Tomcat-11"
            echo -e "\t${CMSG}2${CEND}. Install Tomcat-10"
            echo -e "\t${CMSG}3${CEND}. Install Tomcat-9"
            echo -e "\t${CMSG}4${CEND}. Install Tomcat-8"
            echo -e "\t${CMSG}5${CEND}. Install Tomcat-7"
            echo -e "\t${CMSG}6${CEND}. Do not install"
            read -e -p "Please input a number:(Default 6 press Enter) " tomcat_option
            tomcat_option=${tomcat_option:-6}
            if [[ ! ${tomcat_option} =~ ^[1-6]$ ]]; then
              echo "${CWARNING}input error! Please only input number 1~6${CEND}"
            else
              [ "${tomcat_option}" != '6' -a -e "$tomcat_install_dir/conf/server.xml" ] && {
                echo "${CWARNING}Tomcat already installed! ${CEND}"
                unset tomcat_option
              }
              if [ "${tomcat_option}" == '1' ]; then
                while :; do
                  echo
                  echo 'Please select JDK version:'
                  echo -e "\t${CMSG}3${CEND}. Install openjdk-17-jdk"
                  echo -e "\t${CMSG}4${CEND}. Install openjdk-21-jdk"
                  read -e -p "Please input a number:(Default 4 press Enter) " jdk_option
                  jdk_option=${jdk_option:-4}
                  if [[ ! ${jdk_option} =~ ^[3-4]$ ]]; then
                    echo "${CWARNING}input error! Please only input number 3~4${CEND}"
                  else
                    break
                  fi
                done
              elif [ "${tomcat_option}" == '2' ]; then
                while :; do
                  echo
                  echo 'Please select JDK version:'
                  echo -e "\t${CMSG}2${CEND}. Install openjdk-11-jdk"
                  echo -e "\t${CMSG}3${CEND}. Install openjdk-17-jdk"
                  echo -e "\t${CMSG}4${CEND}. Install openjdk-21-jdk"
                  read -e -p "Please input a number:(Default 3 press Enter) " jdk_option
                  jdk_option=${jdk_option:-3}
                  if [[ ! ${jdk_option} =~ ^[2-4]$ ]]; then
                    echo "${CWARNING}input error! Please only input number 2~4${CEND}"
                  else
                    break
                  fi
                done
              elif [ "${tomcat_option}" == '3' ]; then
                while :; do
                  echo
                  echo 'Please select JDK version:'
                  echo -e "\t${CMSG}1${CEND}. Install openjdk-8-jdk"
                  echo -e "\t${CMSG}2${CEND}. Install openjdk-11-jdk"
                  echo -e "\t${CMSG}3${CEND}. Install openjdk-17-jdk"
                  echo -e "\t${CMSG}4${CEND}. Install openjdk-21-jdk"
                  read -e -p "Please input a number:(Default 1 press Enter) " jdk_option
                  jdk_option=${jdk_option:-1}
                  if [[ ! ${jdk_option} =~ ^[1-4]$ ]]; then
                    echo "${CWARNING}input error! Please only input number 1~4${CEND}"
                  else
                    break
                  fi
                done
              elif [[ "${tomcat_option}" =~ ^[4-5]$ ]]; then
                while :; do
                  echo
                  echo 'Please select JDK version:'
                  echo -e "\t${CMSG}1${CEND}. Install openjdk-8-jdk"
                  read -e -p "Please input a number:(Default 1 press Enter) " jdk_option
                  jdk_option=${jdk_option:-1}
                  if [[ ! ${jdk_option} =~ ^1$ ]]; then
                    echo "${CWARNING}input error! Please only input number 1${CEND}"
                  else
                    break
                  fi
                done
              fi
              break
            fi
          done
        elif [ "${nginx_option}" == '4' ]; then
          # Caddy
          while :; do
            echo
            read -e -p "Do you want to install Caddy? [y/n]: " caddy_flag
            if [[ ! ${caddy_flag} =~ ^[y,n]$ ]]; then
              echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
            else
              [ "${caddy_flag}" == 'y' -a -e "${caddy_install_dir}/bin/caddy" ] && {
                echo "${CWARNING}Caddy already installed! ${CEND}"
                unset caddy_flag
              }
              break
            fi
          done
        fi
      fi
      break
    fi
  done

  # choice database
  while :; do
    echo
    read -e -p "Do you want to install Database? [y/n]: " db_flag
    if [[ ! ${db_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      if [ "${db_flag}" == 'y' ]; then
        while :; do
          echo
          echo 'Please select a version of the Database:'
          echo -e "\t${CMSG}15${CEND}. Install MySQL-9.7 (LTS, modern OS only)"
          echo -e "\t${CMSG} 0${CEND}. Install MySQL-8.4 (LTS)"
          echo -e "\t${CMSG} 1${CEND}. Install MySQL-8.0"
          echo -e "\t${CMSG} 2${CEND}. Install MySQL-5.7"
          echo -e "\t${CMSG} 3${CEND}. Install MySQL-5.6"
          echo -e "\t${CMSG} 4${CEND}. Install MySQL-5.5"
          echo -e "\t${CMSG}17${CEND}. Install MariaDB-12.3 (LTS)"
          echo -e "\t${CMSG} 5${CEND}. Install MariaDB-10.11"
          echo -e "\t${CMSG} 6${CEND}. Install MariaDB-11.8 (LTS)"
          echo -e "\t${CMSG} 7${CEND}. Install MariaDB-11.4 (LTS)"
          echo -e "\t${CMSG} 8${CEND}. Install MariaDB-5.5"
          echo -e "\t${CMSG}16${CEND}. Install Percona-8.4 (LTS)"
          echo -e "\t${CMSG} 9${CEND}. Install Percona-8.0"
          echo -e "\t${CMSG}10${CEND}. Install Percona-5.7"
          echo -e "\t${CMSG}11${CEND}. Install Percona-5.6"
          echo -e "\t${CMSG}12${CEND}. Install Percona-5.5"
          echo -e "\t${CMSG}22${CEND}. Install PostgreSQL-19"
          echo -e "\t${CMSG}13${CEND}. Install PostgreSQL-18"
          echo -e "\t${CMSG}18${CEND}. Install PostgreSQL-17"
          echo -e "\t${CMSG}19${CEND}. Install PostgreSQL-16"
          echo -e "\t${CMSG}20${CEND}. Install PostgreSQL-15"
          echo -e "\t${CMSG}21${CEND}. Install PostgreSQL-14"
          echo -e "\t${CMSG}14${CEND}. Install MongoDB"
          read -e -p "Please input a number:(Default 0 press Enter) " db_option
          db_option=${db_option:-0}
          if [[ "${db_option}" =~ ^[0-9]$|^1[0-9]$|^2[0-2]$ ]]; then
            if [[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]]; then
              [ -e "${pgsql_install_dir}/bin/psql" ] && { echo "${CWARNING}PostgreSQL already installed! ${CEND}"; unset db_option; break; }
            elif [ "${db_option}" == '14' ]; then
              [ -e "${mongo_install_dir}/bin/mongod" ] && { echo "${CWARNING}MongoDB already installed! ${CEND}"; unset db_option; break; }
            else
              [ -d "${db_install_dir}/support-files" ] && { echo "${CWARNING}MySQL already installed! ${CEND}"; unset db_option; break; }
            fi
            while :; do
              if [[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]]; then
                read -e -p "Please input the postgres password of PostgreSQL(default: ${dbpostgrespwd}): " dbpwd
                dbpwd=${dbpwd:-${dbpostgrespwd}}
              elif [ "${db_option}" == '14' ]; then
                read -e -p "Please input the root password of MongoDB(default: ${dbmongopwd}): " dbpwd
                dbpwd=${dbpwd:-${dbmongopwd}}
              else
                read -e -p "Please input the root password of MySQL(default: ${dbrootpwd}): " dbpwd
                dbpwd=${dbpwd:-${dbrootpwd}}
              fi
              [ -n "`echo ${dbpwd} | grep '[+|&]'`" ] && { echo "${CWARNING}input error,not contain a plus sign (+) and & ${CEND}"; continue; }
              if (( ${#dbpwd} >= 5 )); then
                if [[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]]; then
                  dbpostgrespwd=${dbpwd}
                elif [ "${db_option}" == '14' ]; then
                  dbmongopwd=${dbpwd}
                else
                  dbrootpwd=${dbpwd}
                fi
                break
              else
                echo "${CWARNING}password least 5 characters! ${CEND}"
              fi
            done
            # choose install methods
            if [ "${db_option}" == '15' ]; then
              MySQL97_OS_Supported || {
                echo "${CWARNING}MySQL 9.7 requires x86_64 or aarch64 with RHEL 8+, Debian 12+, or Ubuntu 22+.${CEND}"
                unset db_option
                break
              }
              dbinstallmethod=1
              echo "MySQL 9.7 will be installed from the official binary package."
            elif [[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]]; then
              dbinstallmethod=2
              echo "PostgreSQL will be installed from source."
            elif [[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^14$|^1[6-7]$ ]]; then
              while :; do echo
                echo "Please choose installation of the database:"
                echo -e "\t${CMSG}1${CEND}. Install database from binary package."
                echo -e "\t${CMSG}2${CEND}. Install database from source package."
                read -e -p "Please input a number:(Default 1 press Enter) " dbinstallmethod
                dbinstallmethod=${dbinstallmethod:-1}
                if [[ ! ${dbinstallmethod} =~ ^[1-2]$ ]]; then
                  echo "${CWARNING}input error! Please only input number 1~2${CEND}"
                else
                  break
                fi
              done
            fi
            break
          else
            echo "${CWARNING}input error! Please only input number 0~22${CEND}"
          fi
        done
      fi
      break
    fi
  done

  # choice php
  while :; do echo
    read -e -p "Do you want to install PHP? [y/n]: " php_flag
    if [[ ! ${php_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      if [ "${php_flag}" == 'y' ]; then
        [ -e "${php_install_dir}/bin/phpize" ] && { echo "${CWARNING}PHP already installed! ${CEND}"; unset php_option; break; }
        while :; do echo
          echo 'Please select a version of the PHP:'
          php_icu_version=$(PHP_System_ICU_Version)
          php_default_option=$(PHP_Default_Compatible_Option "${php_icu_version}" 2>/dev/null)
          if [ -z "${php_icu_version}" ]; then
            if PHP_OS_ICU_Fallback_Version >/dev/null 2>&1; then
              echo "${CWARNING}System ICU is not detected; source-build PHP/ICU compatibility is unverified until dependencies are installed.${CEND}"
            else
              echo "${CWARNING}No tested ICU fallback is mapped for ${Platform} ${VERSION_ID:-${VERSION_MAIN_ID}}, and no installed ICU version was detected.${CEND}"
            fi
            PHP_ICU_Manual_Test_Advice
          else
            php_os_icu_mapped=1
            PHP_ICU_OS_Compatibility_Notice "${php_icu_version}" || php_os_icu_mapped=0
            if [ -z "${php_default_option}" ]; then
              echo "${CWARNING}No listed PHP version is compatible with system ICU ${php_icu_version}.${CEND}"
              PHP_ICU_Manual_Test_Advice
              Skip_Unsupported_Component "PHP" "no listed PHP version is compatible with system ICU ${php_icu_version}" || exit 1
              php_flag=n
              unset php_option
              break
            fi
            if [ "${php_os_icu_mapped}" -eq 0 ]; then
              PHP_ICU_Manual_Test_Advice
            fi
          fi
          php_default_option=${php_default_option:-15}
          php_version_labels=(5.3 5.4 5.5 5.6 7.0 7.1 7.2 7.3 7.4 8.0 8.1 8.2 8.3 8.4 8.5 8.6)
          for php_menu_option in {1..16}; do
            php_code=$(PHP_Option_To_Code "${php_menu_option}")
            if PHP_Option_Is_Available "${php_code}" "${php_icu_version}"; then
              if PHP_Pkg_Eligible "${php_code}"; then
                [ "${Family}" == "rhel" ] && php_pkg_tag="DNF/Remi" || php_pkg_tag="APT/Sury"
                printf '\t%s%2s%s. Install php-%s (%s)\n' "${CMSG}" "${php_menu_option}" "${CEND}" "${php_version_labels[$((php_menu_option - 1))]}" "${php_pkg_tag}"
              else
                php_icu_range=$(PHP_ICU_Range "${php_code}")
                printf '\t%s%2s%s. Install php-%s (ICU %s)\n' "${CMSG}" "${php_menu_option}" "${CEND}" "${php_version_labels[$((php_menu_option - 1))]}" "${php_icu_range}"
              fi
            fi
          done
          if [ -n "${php_icu_version}" ]; then
            echo "Source-compiled PHP choices are filtered to tested ICU ranges containing system ICU ${php_icu_version}."
          else
            echo "System ICU is not detected; source-build compatibility will be checked again before compilation."
          fi
          read -e -p "Please input a number:(Default ${php_default_option} press Enter) " php_option
          php_option=${php_option:-${php_default_option}}
          if [[ ! ${php_option} =~ ^[1-9]$|^1[0-6]$ ]]; then
            echo "${CWARNING}input error! Please only input number 1~16${CEND}"
          else
            php_code=$(PHP_Option_To_Code "${php_option}")
            if ! PHP_Option_Is_Available "${php_code}" "${php_icu_version}"; then
              echo "${CWARNING}PHP ${php_version_labels[$((php_option - 1))]} source build is incompatible with system ICU ${php_icu_version}; choose a listed version.${CEND}"
            else
              break
            fi
          fi
        done
      fi
      break
    fi
  done

  # check php ver
  if [ -e "${php_install_dir}/bin/phpize" ]; then
    PHP_detail_ver=$(${php_install_dir}/bin/php-config --version)
    PHP_main_ver=${PHP_detail_ver%.*}
  fi

  # PHP opcode cache and extensions
  if [[ ${php_option} =~ ^[1-9]$|^1[0-6]$ ]] || [ -e "${php_install_dir}/bin/phpize" ]; then
    while :; do echo
      read -e -p "Do you want to install opcode cache of the PHP? [y/n]: " phpcache_flag
      if [[ ! ${phpcache_flag} =~ ^[y,n]$ ]]; then
        echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
      else
        if [ "${phpcache_flag}" == 'y' ]; then
          if [ "${php_option}" == '1' -o "${PHP_main_ver}" == '5.3' ]; then
            while :; do
              echo 'Please select a opcode cache of the PHP:'
              echo -e "\t${CMSG}1${CEND}. Install Zend OPcache"
              echo -e "\t${CMSG}2${CEND}. Install APCU"
              echo -e "\t${CMSG}3${CEND}. Install XCache"
              echo -e "\t${CMSG}4${CEND}. Install eAccelerator-0.9"
              read -e -p "Please input a number:(Default 1 press Enter) " phpcache_option
              phpcache_option=${phpcache_option:-1}
              if [[ ! ${phpcache_option} =~ ^[1-4]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~4${CEND}"
              else
                break
              fi
            done
          fi
          if [ "${php_option}" == '2' -o "${PHP_main_ver}" == '5.4' ]; then
            while :; do
              echo 'Please select a opcode cache of the PHP:'
              echo -e "\t${CMSG}1${CEND}. Install Zend OPcache"
              echo -e "\t${CMSG}2${CEND}. Install APCU"
              echo -e "\t${CMSG}3${CEND}. Install XCache"
              echo -e "\t${CMSG}4${CEND}. Install eAccelerator-1.0-dev"
              read -e -p "Please input a number:(Default 1 press Enter) " phpcache_option
              phpcache_option=${phpcache_option:-1}
              if [[ ! ${phpcache_option} =~ ^[1-4]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~4${CEND}"
              else
                break
              fi
            done
          fi
          if [ "${php_option}" == '3' -o "${PHP_main_ver}" == '5.5' ]; then
            while :; do
              echo 'Please select a opcode cache of the PHP:'
              echo -e "\t${CMSG}1${CEND}. Install Zend OPcache"
              echo -e "\t${CMSG}2${CEND}. Install APCU"
              echo -e "\t${CMSG}3${CEND}. Install XCache"
              read -e -p "Please input a number:(Default 1 press Enter) " phpcache_option
              phpcache_option=${phpcache_option:-1}
              if [[ ! ${phpcache_option} =~ ^[1-3]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~3${CEND}"
              else
                break
              fi
            done
          fi
          if [ "${php_option}" == '4' -o "${PHP_main_ver}" == '5.6' ]; then
            while :; do
              echo 'Please select a opcode cache of the PHP:'
              echo -e "\t${CMSG}1${CEND}. Install Zend OPcache"
              echo -e "\t${CMSG}2${CEND}. Install APCU"
              echo -e "\t${CMSG}3${CEND}. Install XCache"
              read -e -p "Please input a number:(Default 1 press Enter) " phpcache_option
              phpcache_option=${phpcache_option:-1}
              if [[ ! ${phpcache_option} =~ ^[1-3]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~3${CEND}"
              else
                break
              fi
            done
          fi
          if [[ ${php_option} =~ ^[5-9]$|^1[0-6]$ ]] || [[ "${PHP_main_ver}" =~ ^7.[0-4]$|^8.[0-6]$ ]]; then
            while :; do
              echo 'Please select a opcode cache of the PHP:'
              echo -e "\t${CMSG}1${CEND}. Install Zend OPcache"
              echo -e "\t${CMSG}2${CEND}. Install APCU"
              read -e -p "Please input a number:(Default 1 press Enter) " phpcache_option
              phpcache_option=${phpcache_option:-1}
              if [[ ! ${phpcache_option} =~ ^[1-2]$ ]]; then
                echo "${CWARNING}input error! Please only input number 1~2${CEND}"
              else
                break
              fi
            done
          fi
        fi
        break
      fi
    done
    # set xcache passwd
    if [ "${phpcache_option}" == '3' ]; then
      while :; do
        read -e -p "Please input xcache admin password: " xcachepwd
        (( ${#xcachepwd} >= 5 )) && { xcachepwd_md5=$(echo -n "${xcachepwd}" | md5sum | awk '{print $1}') ; break ; } || echo "${CFAILURE}xcache admin password least 5 characters! ${CEND}"
      done
    fi
    # PHP extension
    while :; do
      echo
      echo 'Please select PHP extensions:'
      echo -e "\t${CMSG} 0${CEND}. Do not install"
      echo -e "\t${CMSG} 1${CEND}. Install zendguardloader(PHP<=5.6)"
      echo -e "\t${CMSG} 2${CEND}. Install ioncube"
      echo -e "\t${CMSG} 3${CEND}. Install sourceguardian"
      echo -e "\t${CMSG} 4${CEND}. Install imagick"
      echo -e "\t${CMSG} 5${CEND}. Install gmagick"
      echo -e "\t${CMSG} 6${CEND}. Install fileinfo"
      echo -e "\t${CMSG} 7${CEND}. Install imap"
      echo -e "\t${CMSG} 8${CEND}. Install ldap"
      echo -e "\t${CMSG} 9${CEND}. Install phalcon(PHP>=5.5)"
      echo -e "\t${CMSG}10${CEND}. Install yaf(PHP>=7.0)"
      echo -e "\t${CMSG}11${CEND}. Install redis"
      echo -e "\t${CMSG}12${CEND}. Install memcached"
      echo -e "\t${CMSG}13${CEND}. Install memcache"
      echo -e "\t${CMSG}14${CEND}. Install mongodb"
      echo -e "\t${CMSG}15${CEND}. Install swoole"
      echo -e "\t${CMSG}16${CEND}. Install xdebug(PHP>=5.5)"
      echo -e "\t${CMSG}17${CEND}. Install xlswriter(PHP>=7.0)"
      echo -e "\t${CMSG}18${CEND}. Install grpc(PHP>=7.0)"
      echo -e "\t${CMSG}19${CEND}. Install igbinary"
      echo -e "\t${CMSG}20${CEND}. Install msgpack"
      echo -e "\t${CMSG}21${CEND}. Install zstd(PHP>=7.0)"
      read -e -p "Please input numbers:(Default '4 11 12' press Enter) " phpext_option
      phpext_option=${phpext_option:-'4 11 12'}
      [ "${phpext_option}" == '0' ] && break
      array_phpext=(${phpext_option})
      array_all=(1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21)
      for v in ${array_phpext[@]}
      do
        [ -z "`echo ${array_all[@]} | grep -w ${v}`" ] && phpext_flag=1
      done
      if [ "${phpext_flag}" == '1' ]; then
        unset phpext_flag
        echo; echo "${CWARNING}input error! Please only input number 4 11 12 and so on${CEND}"; echo
        continue
      else
        [ -n "`echo ${array_phpext[@]} | grep -w 1`" ] && pecl_zendguardloader=1
        [ -n "`echo ${array_phpext[@]} | grep -w 2`" ] && pecl_ioncube=1
        [ -n "`echo ${array_phpext[@]} | grep -w 3`" ] && pecl_sourceguardian=1
        [ -n "`echo ${array_phpext[@]} | grep -w 4`" ] && pecl_imagick=1
        [ -n "`echo ${array_phpext[@]} | grep -w 5`" ] && pecl_gmagick=1
        [ -n "`echo ${array_phpext[@]} | grep -w 6`" ] && pecl_fileinfo=1
        [ -n "`echo ${array_phpext[@]} | grep -w 7`" ] && pecl_imap=1
        [ -n "`echo ${array_phpext[@]} | grep -w 8`" ] && pecl_ldap=1
        [ -n "`echo ${array_phpext[@]} | grep -w 9`" ] && pecl_phalcon=1
        [ -n "`echo ${array_phpext[@]} | grep -w 10`" ] && pecl_yaf=1
        [ -n "`echo ${array_phpext[@]} | grep -w 11`" ] && pecl_redis=1
        [ -n "`echo ${array_phpext[@]} | grep -w 12`" ] && pecl_memcached=1
        [ -n "`echo ${array_phpext[@]} | grep -w 13`" ] && pecl_memcache=1
        [ -n "`echo ${array_phpext[@]} | grep -w 14`" ] && pecl_mongodb=1
        [ -n "`echo ${array_phpext[@]} | grep -w 15`" ] && pecl_swoole=1
        [ -n "`echo ${array_phpext[@]} | grep -w 16`" ] && pecl_xdebug=1
        [ -n "`echo ${array_phpext[@]} | grep -w 17`" ] && pecl_xlswriter=1
        [ -n "`echo ${array_phpext[@]} | grep -w 18`" ] && pecl_grpc=1
        [ -n "`echo ${array_phpext[@]} | grep -w 19`" ] && pecl_igbinary=1
        [ -n "`echo ${array_phpext[@]} | grep -w 20`" ] && pecl_msgpack=1
        [ -n "`echo ${array_phpext[@]} | grep -w 21`" ] && pecl_zstd=1
        break
      fi
    done
  fi

  # check Nodejs
  while :; do echo
    read -e -p "Do you want to install Nodejs? [y/n]: " nodejs_flag
    if [[ ! ${nodejs_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      if [ "${nodejs_flag}" == 'y' ]; then
        if [ -e "${nodejs_install_dir}/bin/node" ]; then
          echo "${CWARNING}Nodejs already installed! ${CEND}"
          unset nodejs_flag
        else
          while :; do echo
            echo 'Please select a version of the Nodejs:'
            echo -e "\t${CMSG}1${CEND}. Install Node.js 26 LTS (${nodejs26_ver})"
            echo -e "\t${CMSG}2${CEND}. Install Node.js 24 LTS (${nodejs24_ver})"
            echo -e "\t${CMSG}3${CEND}. Install Node.js 16 (${nodejs_oldver}, CentOS 7 / glibc < 2.28)"
            read -e -p "Please input a number:(Default 1 press Enter) " nodejs_option
            nodejs_option=${nodejs_option:-1}
            if [[ ! "${nodejs_option}" =~ ^(1|2|3|16|24|26)$ ]]; then
              echo "${CWARNING}input error! Please only input number 1~3${CEND}"
            else
              break
            fi
          done
        fi
      fi
      break
    fi
  done

  # check Pureftpd
  while :; do echo
    read -e -p "Do you want to install Pure-FTPd? [y/n]: " pureftpd_flag
    if [[ ! ${pureftpd_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      [ "${pureftpd_flag}" == 'y' -a -e "${pureftpd_install_dir}/sbin/pure-ftpwho" ] && { echo "${CWARNING}Pure-FTPd already installed! ${CEND}"; unset pureftpd_flag; }
      break
    fi
  done

  # check phpMyAdmin
  if [[ ${php_option} =~ ^[1-9]$|^1[0-6]$ ]] || [ -e "${php_install_dir}/bin/phpize" ]; then
    while :; do echo
      read -e -p "Do you want to install phpMyAdmin? [y/n]: " phpmyadmin_flag
      if [[ ! ${phpmyadmin_flag} =~ ^[y,n]$ ]]; then
        echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
      else
        [ "${phpmyadmin_flag}" == 'y' -a -d "${wwwroot_dir}/default/phpMyAdmin" ] && { echo "${CWARNING}phpMyAdmin already installed! ${CEND}"; unset phpmyadmin_flag; }
        break
      fi
    done
  fi

  # check redis
  while :; do echo
    read -e -p "Do you want to install redis-server? [y/n]: " redis_flag
    if [[ ! ${redis_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      [ "${redis_flag}" == 'y' -a -e "${redis_install_dir}/bin/redis-server" ] && { echo "${CWARNING}redis-server already installed! ${CEND}"; unset redis_flag; }
      break
    fi
  done

  # check valkey
  while :; do echo
    read -e -p "Do you want to install valkey-server? [y/n]: " valkey_flag
    if [[ ! ${valkey_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      [ "${valkey_flag}" == 'y' -a -e "${valkey_install_dir}/bin/valkey-server" ] && { echo "${CWARNING}valkey-server already installed! ${CEND}"; unset valkey_flag; }
      break
    fi
  done

  # check memcached
  while :; do echo
    read -e -p "Do you want to install memcached-server? [y/n]: " memcached_flag
    if [[ ! ${memcached_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      [ "${memcached_flag}" == 'y' -a -e "${memcached_install_dir}/bin/memcached" ] && { echo "${CWARNING}memcached-server already installed! ${CEND}"; unset memcached_flag; }
      break
    fi
  done

  # check clickhouse
  while :; do echo
    read -e -p "Do you want to install clickhouse-server? [y/n]: " clickhouse_flag
    if [[ ! ${clickhouse_flag} =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      [ "${clickhouse_flag}" == 'y' -a -e "${clickhouse_install_dir}/bin/clickhouse-server" ] && { echo "${CWARNING}clickhouse-server already installed! ${CEND}"; unset clickhouse_flag; }
      break
    fi
  done
fi

# Normalize architecture-specific database install methods before compatibility checks.
[ "${armplatform}" == 'y' ] && [ "${db_option}" != '15' ] && dbinstallmethod=2

# Resolve known per-component incompatibilities before package download or installation.
if [ "${Family}" == 'rhel' ] && [ "${RHEL_ver:-0}" -lt 8 ]; then
  case "${php_option}" in
    15) Skip_PHP_Component primary 85 "PHP 8.5 requires RHEL/CentOS 8+" || exit 1 ;;
    16) Skip_PHP_Component primary 86 "PHP 8.6 requires RHEL/CentOS 8+" || exit 1 ;;
  esac
  case "${mphp_ver}" in
    85) Skip_PHP_Component mphp 85 "PHP 8.5 requires RHEL/CentOS 8+" || exit 1 ;;
    86) Skip_PHP_Component mphp 86 "PHP 8.6 requires RHEL/CentOS 8+" || exit 1 ;;
  esac
fi

if [[ ${php_option} =~ ^[1-9]$|^1[0-6]$ ]] && [ ! -e "${php_install_dir}/bin/phpize" ]; then
  php_code=$(PHP_Option_To_Code "${php_option}")
  if ! PHP_Pkg_Eligible "${php_code}"; then
    PHP_Check_ICU_Compatibility "${php_code}"
    php_icu_check_status=$?
    if [ "${php_icu_check_status}" -eq 1 ]; then
      Skip_PHP_Component primary "${php_code}" "the system ICU version is outside the tested range for a source build" || exit 1
    fi
  fi
fi
if [ "${mphp_flag}" == 'y' ] && [ "${mphp_addons_flag}" != 'y' ] && [ ! -e "${php_install_dir}${mphp_ver}/bin/phpize" ]; then
  if ! PHP_Pkg_Eligible "${mphp_ver}"; then
    PHP_Check_ICU_Compatibility "${mphp_ver}"
    php_icu_check_status=$?
    if [ "${php_icu_check_status}" -eq 1 ]; then
      Skip_PHP_Component mphp "${mphp_ver}" "the system ICU version is outside the tested range for a source build" || exit 1
    fi
  fi
fi

Normalize_Skipped_PHP_Dependencies

# Swoole 6.3.0 only supports PHP through 8.5.99. PHP 8.6 removed internal
# Zend APIs used by this release, so let users explicitly skip the extension
# before the installer starts downloading or building it.
swoole_php86_selected=n
if [ "${pecl_swoole:-0}" == '1' ]; then
  if [ "${php_option:-}" == '16' ] || [ "${mphp_ver:-}" == '86' ]; then
    swoole_php86_selected=y
  elif [ -z "${php_option:-}" ] && [ "${mphp_addons_flag:-n}" != 'y' ] && [ -x "${php_install_dir}/bin/php-config" ]; then
    configured_php_version=$(${php_install_dir}/bin/php-config --version 2>/dev/null || true)
    [ "${configured_php_version%.*}" == '8.6' ] && swoole_php86_selected=y
  fi
fi
if [ "${swoole_php86_selected}" == 'y' ]; then
  Skip_Unsupported_Component "Swoole PHP extension" "Swoole 6.3.0 supports PHP 8.2 through 8.5.99; PHP 8.6 is unsupported" || exit 1
  pecl_swoole=0
fi

if [ "${db_option}" == '15' ]; then
  mysql97_skip_reason=""
  if [ "${dbinstallmethod}" != '1' ]; then
    mysql97_skip_reason="MySQL 9.7 supports binary installation only"
  elif ! MySQL97_OS_Supported; then
    mysql97_skip_reason="MySQL 9.7 requires x86_64 or aarch64 with RHEL 8+, Debian 12+, or Ubuntu 22+"
  fi
  if [ -n "${mysql97_skip_reason}" ]; then
    Skip_Unsupported_Component "MySQL 9.7" "${mysql97_skip_reason}" || exit 1
    db_option=""
    dbinstallmethod=""
  fi
fi

if [[ "${db_option}" =~ ^[6-7]$|^17$ ]] && [ "${dbinstallmethod}" == '1' ] && [ "${mysql_glibc}" != '2.28' ]; then
  case "${db_option}" in
    6) unsupported_db_name="MariaDB ${mariadb118_ver}" ;;
    7) unsupported_db_name="MariaDB ${mariadb114_ver}" ;;
    17) unsupported_db_name="MariaDB ${mariadb123_ver}" ;;
  esac
  Skip_Unsupported_Component "${unsupported_db_name}" "the binary package requires glibc 2.28+ (current: ${glibc_ver:-unknown}); choose MariaDB 10.11 or the source install method" || exit 1
  db_option=""
  dbinstallmethod=""
fi

if [ "${db_option}" == '14' ] && [ -z "${mongodb_pkg}" ]; then
  Skip_Unsupported_Component "MongoDB ${mongodb_ver}" "no binary package is available for this OS (supported: RHEL/Rocky/Alma 8+, Debian 12+, Ubuntu 20.04+)" || exit 1
  db_option=""
  dbinstallmethod=""
fi

if [[ ${nginx_option} =~ ^[1-4]$ ]] || [ "${apache_flag}" == 'y' ] || [ "${caddy_flag}" == 'y' ] || [[ ${tomcat_option} =~ ^[1-5]$ ]] || [ "${phpmyadmin_flag}" == 'y' ]; then
  [ ! -d ${wwwroot_dir}/default ] && mkdir -p ${wwwroot_dir}/default
  [ ! -d ${wwwlogs_dir} ] && mkdir -p ${wwwlogs_dir}
fi
[ -d /data ] && chmod 755 /data

# install wget gcc curl openssl
if [ ! -e ~/.oneinstack ]; then
  downloadDepsSrc=1
  [ "${PM}" == 'apt-get' ] && apt-get -y update > /dev/null
  [ "${PM}" == 'yum' ] && yum clean all > /dev/null
  xz_package=xz
  [ "${PM}" == 'apt-get' ] && xz_package=xz-utils
  ${PM} -y install wget gcc openssl tar bzip2 ${xz_package} > /dev/null || {
    for Package in wget gcc openssl tar bzip2 ${xz_package}; do
      ${PM} -y install ${Package} > /dev/null
    done
  }
  command -v curl > /dev/null 2>&1 || ${PM} -y install curl > /dev/null
fi

# get the IP information
IPADDR=$(./include/ois.${ARCH} ip_local)
OUTIP_STATE=$(./include/ois.${ARCH} ip_state)

# openSSL
. ./include/openssl.sh

# Check download source packages
. ./include/check_download.sh

[ "${armplatform}" == "y" ] && [ "${db_option}" != '15' ] && dbinstallmethod=2
checkDownload 2>&1 | tee -a ${oneinstack_dir}/install.log
[ "${PIPESTATUS[0]}" -ne 0 ] && exit 1

# get OS Memory
. ./include/memory.sh

if [ ! -e ~/.oneinstack ]; then
  # Check binary dependencies packages
  . ./include/check_sw.sh
  case "${Family}" in
    "rhel")
      installDepsRHEL 2>&1 | tee ${oneinstack_dir}/install.log
      if [ "${Platform}" == 'centos' ] && [ "${RHEL_ver}" == '7' ] && [ "${valkey_flag}" == 'y' ]; then
        rpm -q devtoolset-11-gcc devtoolset-11-gcc-c++ >/dev/null 2>&1 || {
          echo "${CFAILURE}Devtoolset 11 is required to build Valkey on CentOS 7.${CEND}"
          exit 1
        }
      fi
      . include/init_RHEL.sh 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
    "debian")
      installDepsDebian 2>&1 | tee ${oneinstack_dir}/install.log
      . include/init_Debian.sh 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
    "ubuntu")
      installDepsUbuntu 2>&1 | tee ${oneinstack_dir}/install.log
      . include/init_Ubuntu.sh 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
  esac
  # Install dependencies from source package
  installDepsBySrc 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# Debian 13+ / Ubuntu 24.04+ renamed/removed libaio1 and libncurses5; ensure the compat libraries
# exist for prebuilt DB binaries even when the dependency stage above was skipped (~/.oneinstack exists)
if [[ "${Family}" =~ ^debian$|^ubuntu$ ]]; then
  . ./include/check_sw.sh
  fixDebianCompatLibs 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# Final source-build compatibility checks run after OS dependencies are installed.
if [[ ${php_option} =~ ^[1-9]$|^1[0-6]$ ]] && [ ! -e "${php_install_dir}/bin/phpize" ]; then
  php_code=$(PHP_Option_To_Code "${php_option}")
  if ! PHP_Pkg_Eligible "${php_code}"; then
    PHP_Check_ICU_Compatibility "${php_code}"
    php_icu_check_status=$?
    if [ "${php_icu_check_status}" -ne 0 ]; then
      Skip_PHP_Component primary "${php_code}" "the system ICU version is unavailable or outside the tested range for a source build" || exit 1
    fi
  fi
fi
if [ "${mphp_flag}" == 'y' ] && [ "${mphp_addons_flag}" != 'y' ] && [ ! -e "${php_install_dir}${mphp_ver}/bin/phpize" ]; then
  if ! PHP_Pkg_Eligible "${mphp_ver}"; then
    PHP_Check_ICU_Compatibility "${mphp_ver}"
    php_icu_check_status=$?
    if [ "${php_icu_check_status}" -ne 0 ]; then
      Skip_PHP_Component mphp "${mphp_ver}" "the system ICU version is unavailable or outside the tested range for a source build" || exit 1
    fi
  fi
fi
Normalize_Skipped_PHP_Dependencies

# CentOS 8's grpc build requires GCC 10 when the system compiler is older.
if [ "${pecl_grpc}" == '1' ] && [ "${Platform}" == 'centos' ] && [ "${RHEL_ver}" == '8' ]; then
  grpc_gcc_major=$(g++ -dumpversion 2>/dev/null | awk -F. '{print $1}')
  if [[ "${grpc_gcc_major}" =~ ^[0-9]+$ ]] && [ "${grpc_gcc_major}" -lt 10 ] && [ ! -f /opt/rh/gcc-toolset-10/enable ]; then
    Skip_Unsupported_Component "PHP gRPC extension" "GCC 10 or newer is required on CentOS 8 and gcc-toolset-10 is not installed" || exit 1
    pecl_grpc=0
  fi
fi

# start Time
startTime=`date +%s`
install_stat_id=$(cat /proc/sys/kernel/random/uuid 2>/dev/null || echo "$$-${startTime}")
send_install_stat() {
  local ev="$1"
  local dur="${2:-0}"
  (curl -fsS --connect-timeout 2 -m 3 -X POST -H "Content-Type: application/json" \
    -d "{\"event\":\"${ev}\",\"install_id\":\"${install_stat_id}\",\"os\":\"${Platform}-${VERSION_ID:-${VERSION_MAIN_ID}}\",\"arch\":\"${ARCH}\",\"region\":\"${OUTIP_STATE}\",\"nginx\":\"${nginx_option:-0}\",\"apache\":\"${apache_flag:-n}\",\"caddy\":\"${caddy_flag:-n}\",\"php\":\"${php_option:-0}\",\"mphp\":\"${mphp_ver:-}\",\"phpcache\":\"${phpcache_option:-0}\",\"php_exts\":\"${php_extensions:-}\",\"db\":\"${db_option:-}\",\"db_method\":\"${dbinstallmethod:-0}\",\"tomcat\":\"${tomcat_option:-0}\",\"jdk\":\"${jdk_option:-0}\",\"redis\":\"${redis_flag:-n}\",\"valkey\":\"${valkey_flag:-n}\",\"memcached\":\"${memcached_flag:-n}\",\"clickhouse\":\"${clickhouse_flag:-n}\",\"nodejs\":\"${nodejs_flag:-n}\",\"pureftpd\":\"${pureftpd_flag:-n}\",\"phpmyadmin\":\"${phpmyadmin_flag:-n}\",\"duration_min\":${dur}}" \
    "${mirror_link}/api/stat" >/dev/null 2>&1 || true) &
}
send_install_stat "start" 0

# openSSL
Install_openSSL | tee -a ${oneinstack_dir}/install.log

# Jemalloc
if [[ ${nginx_option} =~ ^[1-3]$ ]] || [[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]]; then
  . include/jemalloc.sh
  Install_Jemalloc | tee -a ${oneinstack_dir}/install.log
fi

# Database
case "${db_option}" in
  15)
    . include/mysql-9.7.sh
    Install_MySQL97 2>&1 | tee -a ${oneinstack_dir}/install.log
    [ "${PIPESTATUS[0]}" -ne 0 ] && exit 1
    ;;
  0)
    . include/mysql-8.4.sh
    Install_MySQL84 2>&1 | tee -a ${oneinstack_dir}/install.log
    mysql84_status=${PIPESTATUS[0]}
    [ "${mysql84_status}" -ne 0 ] && exit "${mysql84_status}"
    ;;
  1)
    . include/mysql-8.0.sh
    Install_MySQL80 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  2)
    . include/mysql-5.7.sh
    Install_MySQL57 2>&1 | tee -a ${oneinstack_dir}/install.log
    mysql57_status=${PIPESTATUS[0]}
    [ "${mysql57_status}" -ne 0 ] && exit "${mysql57_status}"
    ;;
  3)
    . include/mysql-5.6.sh
    Install_MySQL56 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  4)
    . include/mysql-5.5.sh
    Install_MySQL55 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  5)
    . include/mariadb-10.11.sh
    Install_MariaDB1011 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  6)
    . include/mariadb-11.8.sh
    Install_MariaDB118 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  17)
    . include/mariadb-12.3.sh
    Install_MariaDB123 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  7)
    . include/mariadb-11.4.sh
    Install_MariaDB114 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  8)
    . include/mariadb-5.5.sh
    Install_MariaDB55 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  16)
    . include/percona-8.4.sh
    Install_Percona84 2>&1 | tee -a ${oneinstack_dir}/install.log
    percona84_status=${PIPESTATUS[0]}
    [ "${percona84_status}" -ne 0 ] && exit "${percona84_status}"
    ;;
  9)
    . include/percona-8.0.sh
    Install_Percona80 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  10)
    . include/percona-5.7.sh
    Install_Percona57 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  11)
    . include/percona-5.6.sh
    Install_Percona56 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  12)
    . include/percona-5.5.sh
    Install_Percona55 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  13|18|19|20|21|22)
    case "${db_option}" in
      13) pgsql_ver=${pgsql18_ver:-${pgsql_ver}} ;;
      18) pgsql_ver=${pgsql17_ver} ;;
      19) pgsql_ver=${pgsql16_ver} ;;
      20) pgsql_ver=${pgsql15_ver} ;;
      21) pgsql_ver=${pgsql14_ver} ;;
      22) pgsql_ver=${pgsql19_ver} ;;
    esac
    . include/postgresql.sh
    Install_PostgreSQL 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  14)
    . include/mongodb.sh
    Install_MongoDB 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
esac

# Nginx server
case "${nginx_option}" in
1)
  . include/nginx.sh
  Install_Nginx 2>&1 | tee -a ${oneinstack_dir}/install.log
  [ ${PIPESTATUS[0]} -ne 0 ] && { echo "${CFAILURE}Nginx install failed!${CEND}"; exit 1; }
  ;;
2)
  . include/tengine.sh
  Install_Tengine 2>&1 | tee -a ${oneinstack_dir}/install.log
  [ ${PIPESTATUS[0]} -ne 0 ] && { echo "${CFAILURE}Tengine install failed!${CEND}"; exit 1; }
  ;;
3)
  . include/openresty.sh
  Install_OpenResty 2>&1 | tee -a ${oneinstack_dir}/install.log
  [ ${PIPESTATUS[0]} -ne 0 ] && { echo "${CFAILURE}OpenResty install failed!${CEND}"; exit 1; }
  ;;
4)
  . include/caddy.sh
  Install_Caddy 2>&1 | tee -a ${oneinstack_dir}/install.log
  [ ${PIPESTATUS[0]} -ne 0 ] && { echo "${CFAILURE}Caddy install failed!${CEND}"; exit 1; }
  caddy_flag='y'
  ;;
esac

# Apache
if [ "${apache_flag}" == 'y' ]; then
  apache_mode_option=${apache_mode_option:-1}
  apache_mpm_option=${apache_mpm_option:-1}
  . include/apache.sh
  Install_Apache 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# PHP
php_install_status=0
case "${php_option}" in
  1)
    Install_PHP_With_Fallback 53 include/php-5.3.sh Install_PHP53 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  2)
    Install_PHP_With_Fallback 54 include/php-5.4.sh Install_PHP54 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  3)
    Install_PHP_With_Fallback 55 include/php-5.5.sh Install_PHP55 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  4)
    Install_PHP_With_Fallback 56 include/php-5.6.sh Install_PHP56 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  5)
    Install_PHP_With_Fallback 70 include/php-7.0.sh Install_PHP70 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  6)
    Install_PHP_With_Fallback 71 include/php-7.1.sh Install_PHP71 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  7)
    Install_PHP_With_Fallback 72 include/php-7.2.sh Install_PHP72 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  8)
    Install_PHP_With_Fallback 73 include/php-7.3.sh Install_PHP73 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  9)
    Install_PHP_With_Fallback 74 include/php-7.4.sh Install_PHP74 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  10)
    Install_PHP_With_Fallback 80 include/php-8.0.sh Install_PHP80 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  11)
    Install_PHP_With_Fallback 81 include/php-8.1.sh Install_PHP81 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  12)
    Install_PHP_With_Fallback 82 include/php-8.2.sh Install_PHP82 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  13)
    Install_PHP_With_Fallback 83 include/php-8.3.sh Install_PHP83 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  14)
    Install_PHP_With_Fallback 84 include/php-8.4.sh Install_PHP84 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  15)
    Install_PHP_With_Fallback 85 include/php-8.5.sh Install_PHP85 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
  16)
    Install_PHP_With_Fallback 86 include/php-8.6.sh Install_PHP86 2>&1 | tee -a ${oneinstack_dir}/install.log
    php_install_status=${PIPESTATUS[0]}
    ;;
esac
if [ "${php_install_status}" -ne 0 ]; then
  echo "${CFAILURE}PHP installation failed with exit code ${php_install_status}; aborting remaining installation steps.${CEND}"
  exit "${php_install_status}"
fi

PHP_addons() {
  # PHP opcode cache
  case "${phpcache_option}" in
    1)
      . include/zendopcache.sh
      Install_ZendOPcache 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
    2)
      . include/apcu.sh
      Install_APCU 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
    3)
      . include/xcache.sh
      Install_XCache 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
    4)
      . include/eaccelerator.sh
      Install_eAccelerator 2>&1 | tee -a ${oneinstack_dir}/install.log
      ;;
  esac

  # ZendGuardLoader
  if [ "${pecl_zendguardloader}" == '1' ]; then
    . include/ZendGuardLoader.sh
    Install_ZendGuardLoader 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # ioncube
  if [ "${pecl_ioncube}" == '1' ]; then
    . include/ioncube.sh
    Install_ionCube 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # SourceGuardian
  if [ "${pecl_sourceguardian}" == '1' ]; then
    . include/sourceguardian.sh
    Install_SourceGuardian 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # imagick
  if [ "${pecl_imagick}" == '1' ]; then
    . include/ImageMagick.sh
    Install_ImageMagick 2>&1 | tee -a ${oneinstack_dir}/install.log
    Install_pecl_imagick 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # gmagick
  if [ "${pecl_gmagick}" == '1' ]; then
    . include/GraphicsMagick.sh
    Install_GraphicsMagick 2>&1 | tee -a "${oneinstack_dir}/install.log"
    if [ "${PIPESTATUS[0]}" -eq 0 ]; then
      Install_pecl_gmagick 2>&1 | tee -a "${oneinstack_dir}/install.log"
    fi
  fi

  # fileinfo
  if [ "${pecl_fileinfo}" == '1' ]; then
    . include/pecl_fileinfo.sh
    Install_pecl_fileinfo 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # imap
  if [ "${pecl_imap}" == '1' ]; then
    . include/pecl_imap.sh
    Install_pecl_imap 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # ldap
  if [ "${pecl_ldap}" == '1' ]; then
    . include/pecl_ldap.sh
    Install_pecl_ldap 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # calendar
  if [ "${pecl_calendar}" == '1' ]; then
    . include/pecl_calendar.sh
    Install_pecl_calendar 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # phalcon
  if [ "${pecl_phalcon}" == '1' ]; then
    . include/pecl_phalcon.sh
    Install_pecl_phalcon 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # yaf
  if [ "${pecl_yaf}" == '1' ]; then
    . include/pecl_yaf.sh
    Install_pecl_yaf 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # yar
  if [ "${pecl_yar}" == '1' ]; then
    . include/pecl_yar.sh
    Install_pecl_yar 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # igbinary (installed before redis/memcached so they can enable igbinary serializer)
  if [ "${pecl_igbinary}" == '1' ]; then
    . include/pecl_igbinary.sh
    Install_pecl_igbinary 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # msgpack (installed before redis/memcached so they can enable msgpack serializer)
  if [ "${pecl_msgpack}" == '1' ]; then
    . include/pecl_msgpack.sh
    Install_pecl_msgpack 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # zstd (installed before redis so it can enable zstd compression)
  if [ "${pecl_zstd}" == '1' ]; then
    . include/pecl_zstd.sh
    Install_pecl_zstd 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # pecl_memcached
  if [ "${pecl_memcached}" == '1' ]; then
    . include/memcached.sh
    Install_pecl_memcached 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # pecl_memcache
  if [ "${pecl_memcache}" == '1' ]; then
    . include/memcached.sh
    Install_pecl_memcache 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # pecl_redis
  if [ "${pecl_redis}" == '1' ]; then
    . include/redis.sh
    Install_pecl_redis 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # pecl_mongodb
  if [ "${pecl_mongodb}" == '1' ]; then
    . include/pecl_mongodb.sh
    Install_pecl_mongodb 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # swoole
  if [ "${pecl_swoole}" == '1' ]; then
    . include/pecl_swoole.sh
    Install_pecl_swoole 2>&1 | tee -a ${oneinstack_dir}/install.log
    swoole_install_status=${PIPESTATUS[0]}
    if [ "${swoole_install_status}" -ne 0 ]; then
      echo "${CFAILURE}PHP Swoole installation failed with exit code ${swoole_install_status}; aborting remaining installation steps.${CEND}"
      exit "${swoole_install_status}"
    fi
  fi

  # xdebug
  if [ "${pecl_xdebug}" == '1' ]; then
    . include/pecl_xdebug.sh
    Install_pecl_xdebug 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # xlswriter
  if [ "${pecl_xlswriter}" == '1' ]; then
    . include/pecl_xlswriter.sh
    Install_pecl_xlswriter 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi

  # grpc
  if [ "${pecl_grpc}" == '1' ]; then
    . include/pecl_grpc.sh
    Install_pecl_grpc 2>&1 | tee -a ${oneinstack_dir}/install.log
    grpc_install_status=${PIPESTATUS[0]}
    if [ "${grpc_install_status}" -ne 0 ]; then
      echo "${CFAILURE}PHP gRPC installation failed with exit code ${grpc_install_status}; aborting remaining installation steps.${CEND}"
      exit "${grpc_install_status}"
    fi
  fi

  # pecl_pgsql
  if [ -e "${pgsql_install_dir}/bin/psql" ]; then
    . include/pecl_pgsql.sh
    Install_pecl_pgsql 2>&1 | tee -a ${oneinstack_dir}/install.log
  fi
}

[ "${mphp_addons_flag}" != 'y' ] && [ -e "${php_install_dir}/bin/phpize" ] && PHP_addons

if [ "${mphp_flag}" == 'y' ]; then
  . include/mphp.sh
  Install_MPHP 2>&1 | tee -a "${oneinstack_dir}/install.log"
  mphp_status=${PIPESTATUS[0]}
  if [ "${mphp_status}" -ne 0 ]; then
    echo "${CFAILURE}Additional PHP installation failed with exit code ${mphp_status}.${CEND}" >&2
    exit "${mphp_status}"
  fi
  if [ ! -e "${php_install_dir}${mphp_ver}/bin/phpize" ]; then
    echo "${CFAILURE}Additional PHP ${mphp_ver} is unavailable. Cannot install its add-ons.${CEND}" >&2
    exit 1
  fi
  orig_php_install_dir=${php_install_dir}
  php_install_dir=${php_install_dir}${mphp_ver}
  PHP_addons
  php_install_dir=${orig_php_install_dir}
fi

# JDK
case "${jdk_option}" in
  1)
    . include/openjdk-8.sh
    Install_OpenJDK8 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  2)
    . include/openjdk-11.sh
    Install_OpenJDK11 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  3)
    . include/openjdk-17.sh
    Install_OpenJDK17 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  4)
    . include/openjdk-21.sh
    Install_OpenJDK21 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
esac

case "${tomcat_option}" in
  1)
    . include/tomcat-11.sh
    Install_Tomcat11 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  2)
    . include/tomcat-10.sh
    Install_Tomcat10 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  3)
    . include/tomcat-9.sh
    Install_Tomcat9 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  4)
    . include/tomcat-8.sh
    Install_Tomcat8 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
  5)
    . include/tomcat-7.sh
    Install_Tomcat7 2>&1 | tee -a ${oneinstack_dir}/install.log
    ;;
esac

# Nodejs
if [ "${nodejs_flag}" == 'y' ]; then
  . include/nodejs.sh
  Install_Nodejs 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# Pure-FTPd
if [ "${pureftpd_flag}" == 'y' ]; then
  . include/pureftpd.sh
  Install_PureFTPd 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# phpMyAdmin
if [ "${phpmyadmin_flag}" == 'y' ]; then
  . include/phpmyadmin.sh
  Install_phpMyAdmin 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# redis
if [ "${redis_flag}" == 'y' ]; then
  . include/redis.sh
  Install_redis_server 2>&1 | tee -a ${oneinstack_dir}/install.log
  [ ${PIPESTATUS[0]} -ne 0 ] && { echo "${CFAILURE}Redis install failed!${CEND}"; exit 1; }
fi

# valkey
if [ "${valkey_flag}" == 'y' ]; then
  . include/valkey.sh
  Install_valkey_server 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# memcached
if [ "${memcached_flag}" == 'y' ]; then
  . include/memcached.sh
  Install_memcached_server 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# clickhouse
if [ "${clickhouse_flag}" == 'y' ]; then
  . include/clickhouse.sh
  Install_ClickHouse 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# index example
if [ -d "${wwwroot_dir}/default" ]; then
  . include/demo.sh
  DEMO 2>&1 | tee -a ${oneinstack_dir}/install.log
fi

# get web_install_dir and db_install_dir
. include/check_dir.sh

# Starting DB
[ -d "/etc/mysql" ] && /bin/mv /etc/mysql{,_bk}
[ -d "${db_install_dir}/support-files" ] && [ -z "`ps -ef 2>/dev/null | grep mysqld_safe | grep -v grep`" ] && { command -v service >/dev/null 2>&1 && service mysqld start || /etc/init.d/mysqld start; }
if [ "${db_option}" == "0" ] && ! Wait_MySQL84 "${dbrootpwd}"; then
  echo "${CFAILURE}MySQL did not become ready after startup. Check ${mysql_data_dir}/mysql-error.log. ${CEND}"
  exit 1
fi
if [ "${db_option}" == "16" ] && declare -F Wait_Percona84 >/dev/null 2>&1 && ! Wait_Percona84 "${dbrootpwd}"; then
  echo "${CFAILURE}Percona did not become ready after startup. Check ${percona_data_dir}/mysql-error.log. ${CEND}"
  exit 1
fi
if [ "${db_option}" == "2" ] && declare -F Wait_MySQL57 >/dev/null 2>&1 && ! Wait_MySQL57 "${dbrootpwd}"; then
  echo "${CFAILURE}MySQL did not become ready after startup. Check ${mysql_data_dir}/mysql-error.log. ${CEND}"
  exit 1
fi

# reload php
[ -e "${php_install_dir}/sbin/php-fpm" ] && { systemctl reload php-fpm 2>/dev/null || service php-fpm reload 2>/dev/null || kill -USR2 `cat ${php_install_dir}/var/run/php-fpm.pid 2>/dev/null` 2>/dev/null; }
[ -n "${mphp_ver}" -a -e "${php_install_dir}${mphp_ver}/sbin/php-fpm" ] && { systemctl reload php${mphp_ver}-fpm 2>/dev/null || service php${mphp_ver}-fpm reload 2>/dev/null || kill -USR2 `cat ${php_install_dir}${mphp_ver}/var/run/php-fpm.pid 2>/dev/null` 2>/dev/null; }
[ -e "${apache_install_dir}/bin/apachectl" ] && ${apache_install_dir}/bin/apachectl -k graceful

endTime=`date +%s`
((installTime=($endTime-$startTime)/60))
send_install_stat "done" "${installTime}"
if [ -n "${skipped_components}" ]; then
  echo "####################Installation completed########################"
  echo "The following components were skipped for manual installation: ${skipped_components}"
else
  echo "####################Congratulations########################"
fi
echo "Total OneinStack Install Time: ${CQUESTION}${installTime}${CEND} minutes"
[[ "${nginx_option}" =~ ^[1-3]$ ]] && echo -e "\n$(printf "%-32s" "Nginx install dir":)${CMSG}${web_install_dir}${CEND}"
[ "${apache_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "Apache install dir":)${CMSG}${apache_install_dir}${CEND}"
[ "${caddy_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "Caddy install dir":)${CMSG}${caddy_install_dir}${CEND}"
[[ "${tomcat_option}" =~ ^[1-5]$ ]] && echo -e "\n$(printf "%-32s" "Tomcat install dir":)${CMSG}${tomcat_install_dir}${CEND}"
[[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]] && echo -e "\n$(printf "%-32s" "Database install dir:")${CMSG}${db_install_dir}${CEND}"
[[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]] && echo "$(printf "%-32s" "Database data dir:")${CMSG}${db_data_dir}${CEND}"
[[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]] && echo "$(printf "%-32s" "Database user:")${CMSG}root${CEND}"
[[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]] && echo "$(printf "%-32s" "Database password:")${CMSG}${dbrootpwd}${CEND}"
[[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]] && echo -e "\n$(printf "%-32s" "PostgreSQL install dir:")${CMSG}${pgsql_install_dir}${CEND}"
[[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]] && echo "$(printf "%-32s" "PostgreSQL data dir:")${CMSG}${pgsql_data_dir}${CEND}"
[[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]] && echo "$(printf "%-32s" "PostgreSQL user:")${CMSG}postgres${CEND}"
[[ "${db_option}" =~ ^13$|^1[8-9]$|^2[0-2]$ ]] && echo "$(printf "%-32s" "postgres password:")${CMSG}${dbpostgrespwd}${CEND}"
[ "${db_option}" == '14' ] && echo -e "\n$(printf "%-32s" "MongoDB install dir:")${CMSG}${mongo_install_dir}${CEND}"
[ "${db_option}" == '14' ] && echo "$(printf "%-32s" "MongoDB data dir:")${CMSG}${mongo_data_dir}${CEND}"
[ "${db_option}" == '14' ] && echo "$(printf "%-32s" "MongoDB user:")${CMSG}root${CEND}"
[ "${db_option}" == '14' ] && echo "$(printf "%-32s" "MongoDB password:")${CMSG}${dbmongopwd}${CEND}"
[[ "${php_option}" =~ ^[1-9]$|^1[0-6]$ ]] && echo -e "\n$(printf "%-32s" "PHP install dir:")${CMSG}${php_install_dir}${CEND}"
[ "${phpcache_option}" == '1' ] && echo "$(printf "%-32s" "Opcache Control Panel URL:")${CMSG}http://${IPADDR}/ocp.php${CEND}"
[ "${phpcache_option}" == '2' ] && echo "$(printf "%-32s" "APC Control Panel URL:")${CMSG}http://${IPADDR}/apc.php${CEND}"
[ "${phpcache_option}" == '3' -a -e "${php_install_dir}/etc/php.d/04-xcache.ini" ] && echo "$(printf "%-32s" "xcache Control Panel URL:")${CMSG}http://${IPADDR}/xcache${CEND}"
[ "${phpcache_option}" == '3' -a -e "${php_install_dir}/etc/php.d/04-xcache.ini" ] && echo "$(printf "%-32s" "xcache user:")${CMSG}admin${CEND}"
[ "${phpcache_option}" == '3' -a -e "${php_install_dir}/etc/php.d/04-xcache.ini" ] && echo "$(printf "%-32s" "xcache password:")${CMSG}${xcachepwd}${CEND}"
[ "${phpcache_option}" == '4' -a -e "${php_install_dir}/etc/php.d/02-eaccelerator.ini" ] && echo "$(printf "%-32s" "eAccelerator Control Panel URL:")${CMSG}http://${IPADDR}/control.php${CEND}"
[ "${phpcache_option}" == '4' -a -e "${php_install_dir}/etc/php.d/02-eaccelerator.ini" ] && echo "$(printf "%-32s" "eAccelerator user:")${CMSG}admin${CEND}"
[ "${phpcache_option}" == '4' -a -e "${php_install_dir}/etc/php.d/02-eaccelerator.ini" ] && echo "$(printf "%-32s" "eAccelerator password:")${CMSG}eAccelerator${CEND}"
[ "${pureftpd_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "Pure-FTPd install dir:")${CMSG}${pureftpd_install_dir}${CEND}"
[ "${pureftpd_flag}" == 'y' ] && echo "$(printf "%-32s" "Create FTP virtual script:")${CMSG}./pureftpd_vhost.sh${CEND}"
[ "${phpmyadmin_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "phpMyAdmin dir:")${CMSG}${wwwroot_dir}/default/phpMyAdmin${CEND}"
[ "${phpmyadmin_flag}" == 'y' ] && echo "$(printf "%-32s" "phpMyAdmin Control Panel URL:")${CMSG}http://${IPADDR}/phpMyAdmin${CEND}"
[ "${redis_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "redis install dir:")${CMSG}${redis_install_dir}${CEND}"
[ "${valkey_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "valkey install dir:")${CMSG}${valkey_install_dir}${CEND}"
[ "${memcached_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "memcached install dir:")${CMSG}${memcached_install_dir}${CEND}"
[ "${clickhouse_flag}" == 'y' ] && echo -e "\n$(printf "%-32s" "ClickHouse install dir:")${CMSG}${clickhouse_install_dir}${CEND}"
[ "${clickhouse_flag}" == 'y' ] && echo "$(printf "%-32s" "ClickHouse data dir:")${CMSG}${clickhouse_data_dir}${CEND}"
[ "${clickhouse_flag}" == 'y' ] && echo "$(printf "%-32s" "ClickHouse user:")${CMSG}default${CEND}"
[ "${clickhouse_flag}" == 'y' ] && echo "$(printf "%-32s" "ClickHouse password:")${CMSG}${dbclickhousepwd}${CEND}"
[ "${clickhouse_flag}" == 'y' ] && echo "$(printf "%-32s" "ClickHouse client command:")${CMSG}clickhouse-client${CEND}"
if [[ ${nginx_option} =~ ^[1-4]$ ]] || [ "${apache_flag}" == 'y' ] || [[ ${tomcat_option} =~ ^[1-5]$ ]]; then
  echo -e "\n$(printf "%-32s" "Index URL:")${CMSG}http://${IPADDR}/${CEND}"
fi
type check_os_eol >/dev/null 2>&1 && check_os_eol
if [ ${ARG_NUM} == 0 ]; then
  while :; do echo
    echo "${CMSG}Please restart the server and see if the services start up fine.${CEND}"
    read -e -p "Do you want to restart OS ? [y/n]: " reboot_flag
    if [[ ! "${reboot_flag}" =~ ^[y,n]$ ]]; then
      echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
    else
      break
    fi
  done
fi
[ "${reboot_flag}" == 'y' ] && reboot || :
