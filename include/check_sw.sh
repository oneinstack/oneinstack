#!/bin/bash
# Author:  Alpha Eva <kaneawk AT gmail.com>
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

fixDebian10ArchiveSources() {
  [ "${Debian_ver}" == "10" ] || return 1
  local apt_source changed=0
  for apt_source in /etc/apt/sources.list /etc/apt/sources.list.d/*.list; do
    [ -f "${apt_source}" ] || continue
    if grep -Eq '^[[:space:]]*deb(-src)?[[:space:]]+.*debian\.org/.*[[:space:]]buster' "${apt_source}"; then
      sed -E -i '/^[[:space:]]*deb(-src)?[[:space:]].*[[:space:]]buster/ {
        s@https?://deb\.debian\.org/debian-security/?@http://archive.debian.org/debian-security@g
        s@https?://security\.debian\.org/debian-security/?@http://archive.debian.org/debian-security@g
        s@https?://deb\.debian\.org/debian/?@http://archive.debian.org/debian@g
      }' "${apt_source}"
      changed=1
    fi
  done
  [ "${changed}" -eq 1 ]
}

installDepsDebian() {
  echo "${CMSG}Removing the conflicting packages...${CEND}"
  if [ "${apache_flag}" == 'y' ]; then
    killall apache2
    pkgList="apache2 apache2-doc libsodium-dev apache2-utils apache2.2-common apache2.2-bin apache2-mpm-prefork apache2-doc apache2-mpm-worker php5 php5-common php5-cgi php5-cli php5-mysql php5-curl php5-gd"
    for Package in ${pkgList};do
      apt-get -y purge ${Package}
    done
    dpkg -l | grep ^rc | awk '{print $2}' | xargs dpkg -P
  fi

  if [[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]]; then
    pkgList="mysql-client mysql-server mysql-common libsodium-dev mysql-server-core-5.5 mysql-client-5.5 mariadb-client mariadb-server mariadb-common"
    for Package in ${pkgList};do
      apt-get -y purge ${Package}
    done
    dpkg -l | grep ^rc | awk '{print $2}' | xargs dpkg -P
  fi

  echo "${CMSG}Installing dependencies packages...${CEND}"
  apt-get -y update
  apt-get -y autoremove
  apt-get -yf install
  export DEBIAN_FRONTEND=noninteractive

  # critical security updates
  grep security /etc/apt/sources.list > /tmp/security.sources.list
  apt-get -y upgrade -o Dir::Etc::SourceList=/tmp/security.sources.list

  # Install needed packages
  case "${Debian_ver}" in
    9|10|11|12)
      pkgCompatList="libncurses5 libncurses5-dev libaio1 libidn11 libidn11-dev"
      ;;
    13)
      # Debian 13 (trixie): libncurses5/libaio1/libidn11 no longer exist (ncurses6 and 64-bit time_t transition)
      pkgCompatList="libncurses6 libtinfo6 libncurses-dev libaio1t64 libidn2-dev"
      ;;
    *)
      echo "${CFAILURE}Your system Debian ${Debian_ver} are not supported!${CEND}"
      kill -9 $$; exit 1;
      ;;
  esac
  pkgList="debian-keyring libsodium-dev debian-archive-keyring libxpm-dev build-essential gcc g++ make cmake autoconf libbz2-dev libjpeg62-turbo-dev libjpeg-dev libpng-dev libgd-dev libxml2 libxml2-dev zlib1g zlib1g-dev libc6 libc6-dev libc-client2007e-dev libglib2.0-0 libglib2.0-dev bzip2 libzip-dev libbz2-1.0 ${pkgCompatList} libaio-dev numactl libreadline-dev curl libcurl3-gnutls libcurl4-openssl-dev e2fsprogs libkrb5-3 libkrb5-dev libltdl-dev openssl net-tools libssl-dev libtool libevent-dev bison flex re2c libsasl2-dev libxslt1-dev libicu-dev locales patch vim zip unzip tmux htop bc dc expect libexpat1-dev libonig-dev libtirpc-dev rsync git lsof lrzsz rsyslog cron logrotate chrony libsqlite3-dev psmisc wget sysv-rc apt-transport-https ca-certificates software-properties-common gnupg ufw"
  for Package in ${pkgList}; do
    apt-get --no-install-recommends -y install ${Package}
  done
}

# MySQL/MariaDB/Percona binary tarballs still link libaio.so.1/libncurses.so.5/libtinfo.so.5,
# which no longer exist on Debian 13+ and Ubuntu 24.04+ (ncurses6 and 64-bit time_t transition);
# install the renamed packages and point the old SONAMEs at the new libraries.
# Every step is guarded, so it is safe to run on every install.sh invocation.
fixDebianCompatLibs() {
  if [ ${Debian_ver} -ge 13 >/dev/null 2>&1 ] || [ ${Ubuntu_ver} -ge 24 >/dev/null 2>&1 ]; then
    for Package in libncurses6 libtinfo6 libncurses-dev libaio1t64 libaio-dev libnuma1 xz-utils; do
      dpkg -s ${Package} > /dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get --no-install-recommends -y install ${Package}
    done
  fi
  Deb_Multiarch=$(dpkg-architecture -qDEB_HOST_MULTIARCH 2>/dev/null || echo "$(uname -m)-linux-gnu")
  Deb_LibDir=/usr/lib/${Deb_Multiarch}
  [ -e "${Deb_LibDir}/libncurses.so.6" -a ! -e "${Deb_LibDir}/libncurses.so.5" ] && ln -s libncurses.so.6 ${Deb_LibDir}/libncurses.so.5
  [ -e "${Deb_LibDir}/libtinfo.so.6" -a ! -e "${Deb_LibDir}/libtinfo.so.5" ] && ln -s libtinfo.so.6 ${Deb_LibDir}/libtinfo.so.5
  [ -e "${Deb_LibDir}/libaio.so.1t64" -a ! -e "${Deb_LibDir}/libaio.so.1" ] && ln -s libaio.so.1t64 ${Deb_LibDir}/libaio.so.1
  ldconfig
}

installDepsRHEL() {
  [ -e '/etc/yum.conf' ] && sed -i 's@^exclude@#exclude@' /etc/yum.conf
  if [ "${RHEL_ver}" -ge 9 >/dev/null 2>&1 ] || [ "${RHEL_ver}" == '9' ] || [ "${RHEL_ver}" == '10' ]; then
    if [[ "${Platform}" =~ "rhel" ]]; then
      subscription-manager repos --enable codeready-builder-for-rhel-${RHEL_ver}-${ARCH}-rpms
      dnf -y install chrony oniguruma-devel rpcgen
    elif [[ "${Platform}" =~ "ol" ]]; then
      dnf config-manager --set-enabled ol${RHEL_ver}_codeready_builder
      dnf -y install chrony oniguruma-devel rpcgen
    else
      dnf -y --enablerepo=crb install chrony oniguruma-devel rpcgen 2>/dev/null || dnf -y install chrony oniguruma-devel rpcgen
    fi
    [ -z "`grep -w epel /etc/yum.repos.d/*.repo 2>/dev/null`" ] && dnf -y install epel-release
    systemctl enable chronyd
  elif [ "${RHEL_ver}" == '8' ]; then
    if [[ "${Platform}" =~ "rhel" ]]; then
      subscription-manager repos --enable codeready-builder-for-rhel-8-${ARCH}-rpms
      dnf -y install chrony oniguruma-devel rpcgen
    elif [[ "${Platform}" =~ "ol" ]]; then
      dnf config-manager --set-enabled ol8_codeready_builder
      dnf -y install chrony oniguruma-devel rpcgen
    else
      [ -z "`grep -w epel /etc/yum.repos.d/*.repo 2>/dev/null`" ] && yum -y install epel-release
      if grep -qw "^\[PowerTools\]" /etc/yum.repos.d/*.repo 2>/dev/null; then
        dnf -y --enablerepo=PowerTools install chrony oniguruma-devel rpcgen
      elif grep -qw "^\[powertools\]" /etc/yum.repos.d/*.repo 2>/dev/null; then
        dnf -y --enablerepo=powertools install chrony oniguruma-devel rpcgen
      fi
    fi
    systemctl enable chronyd
  elif [ "${RHEL_ver}" == '7' ]; then
    [ -z "`grep -w epel /etc/yum.repos.d/*.repo 2>/dev/null`" ] && yum -y install epel-release
    yum -y groupremove "Basic Web Server" "MySQL Database server" "MySQL Database client"
  fi

  # Ensure EPEL repository reachability (fallback to Aliyun baseurl if mirrors.fedoraproject.org is unreachable or in China)
  if [ -e /etc/yum.repos.d/epel.repo ]; then
    local epel_switch=0
    if [ "${OUTIP_STATE}"x == "China"x ]; then
      epel_switch=1
    elif ! curl --connect-timeout 3 -m 5 -sI https://mirrors.fedoraproject.org >/dev/null 2>&1; then
      epel_switch=1
    fi
    if [ ${epel_switch} -eq 1 ]; then
      # EPEL 7-11 uses download.fedoraproject.org; newer epel-release uses download.example.
      # Activate either commented baseurl before disabling the metalink.
      sed -e 's|^metalink=|#metalink=|g' \
          -e 's|^#baseurl=https\?://[^/]*/pub/epel/|baseurl=https://mirrors.aliyun.com/epel/|g' \
          -i /etc/yum.repos.d/epel*.repo 2>/dev/null
    fi
  fi

  echo "${CMSG}Installing dependencies packages...${CEND}"
  # Install needed packages
  pkgList="tar perl perl-core perl-IPC-Cmd perl-FindBin deltarpm libsodium libsodium-devel drpm gcc gcc-c++ make cmake autoconf libjpeg libjpeg-dev libjpeg-devel libbz2-dev libjpeg-turbo libjpeg-turbo-devel libpng libpng-devel libxml2 libxml2-devel zlib zlib-devel libzip libzip-devel glibc glibc-devel glibc-langpack-en libxcrypt-compat krb5-devel libcurl4-openssl-dev libc-client libc-client-devel glib2 glib2-devel bzip2 bzip2-devel ncurses ncurses-devel ncurses-compat-libs libaio numactl numactl-libs readline-devel curl-devel libcurl-devel e2fsprogs e2fsprogs-devel krb5-devel libidn libidn-devel openssl openssl-devel net-tools libxslt-devel libssl-dev libicu-devel libevent-devel libtool libtool-ltdl bison flex gd-devel vim-enhanced pcre-devel libmcrypt libsqlite3-dev libmcrypt-devel mhash mhash-devel mcrypt zip unzip chrony oniguruma-devel rpcgen sqlite-devel sysstat patch bc expect expat-devel perl-devel oniguruma oniguruma-devel libtirpc-devel nss libnsl rsync rsyslog git lsof lrzsz psmisc wget which util-linux procps-ng diffutils initscripts-service initscripts libselinux-utils kmod libatomic libquadmath-devel tmux chkconfig firewalld"
  if [ "${pecl_swoole}" == '1' ] && [ "${RHEL_ver}" == '8' ]; then
    pkgList="${pkgList} brotli-devel"
  fi
  if [ "${pecl_grpc}" == '1' ] && [ "${Platform}" == 'centos' ] && [ "${RHEL_ver}" == '8' ]; then
    local grpc_gcc_major=$(gcc -dumpversion 2>/dev/null | awk -F. '{print $1}')
    if [ -n "${grpc_gcc_major}" ] && [ "${grpc_gcc_major}" -lt 10 ]; then
      pkgList="${pkgList} gcc-toolset-10-gcc gcc-toolset-10-gcc-c++"
    fi
  fi
  command -v curl >/dev/null 2>&1 || pkgList="${pkgList} curl"
  if command -v dnf >/dev/null 2>&1; then
    dnf -y --setopt=strict=0 install ${pkgList} || {
      for Package in ${pkgList}; do
        yum -y install ${Package}
      done
    }
  else
    for Package in ${pkgList}; do
      yum -y install ${Package}
    done
  fi
  if [ "${RHEL_ver}" -ge 9 >/dev/null 2>&1 ] || [ "${RHEL_ver}" == '9' ] || [ "${RHEL_ver}" == '10' ]; then
    [ ! -e "/usr/lib64/libtinfo.so.5" ] && [ -e "/usr/lib64/libtinfo.so.6" ] && ln -s /usr/lib64/libtinfo.so.6 /usr/lib64/libtinfo.so.5
    [ ! -e "/usr/lib64/libncurses.so.5" ] && [ -e "/usr/lib64/libncurses.so.6" ] && ln -s /usr/lib64/libncurses.so.6 /usr/lib64/libncurses.so.5
    [ ! -e "/usr/lib64/libcrypt.so.1" ] && [ -e "/usr/lib64/libcrypt.so.2" ] && ln -s /usr/lib64/libcrypt.so.2 /usr/lib64/libcrypt.so.1
  fi
  [ ${RHEL_ver} -lt 8 >/dev/null 2>&1 ] && yum -y install cmake3

  yum -y update bash openssl glibc
}

installDepsUbuntu() {
  # Uninstall the conflicting software
  echo "${CMSG}Removing the conflicting packages...${CEND}"
  if [ "${apache_flag}" == 'y' ]; then
    killall apache2
    pkgList="apache2 apache2-doc apache2-utils apache2.2-common apache2.2-bin apache2-mpm-prefork apache2-doc apache2-mpm-worker php5 php5-common php5-cgi php5-cli php5-mysql php5-curl php5-gd libncurses5"
    for Package in ${pkgList};do
      apt-get -y purge ${Package}
    done
    dpkg -l | grep ^rc | awk '{print $2}' | xargs dpkg -P
  fi

  if [[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]]; then
    pkgList="mysql-client mysql-server mysql-common mysql-server-core-5.5 mysql-client-5.5 mariadb-client mariadb-server mariadb-common"
    for Package in ${pkgList};do
      apt-get -y purge ${Package}
    done
    dpkg -l | grep ^rc | awk '{print $2}' | xargs dpkg -P
  fi

  echo "${CMSG}Installing dependencies packages...${CEND}"
  apt-get -y update
  apt-get -y autoremove
  apt-get -yf install
  export DEBIAN_FRONTEND=noninteractive
  if [[ "${Ubuntu_ver}" =~ ^22$ ]]; then
    # Keep ICU, GLib and libxml2 development packages aligned with Jammy updates.
    apt-get -y install libicu70 libglib2.0-0 libxml2-dev
  fi

  # critical security updates
  grep security /etc/apt/sources.list > /tmp/security.sources.list
  apt-get -y upgrade -o Dir::Etc::SourceList=/tmp/security.sources.list

  # Install needed packages
  case "${Ubuntu_ver}" in
    16|17|18|19|20|21|22|23)
      pkgCompatList="libncurses5 libncurses5-dev libaio1 libidn11 libidn11-dev libpng12-0 libpng12-dev libpng3 libcloog-ppl1"
      ;;
    24|25|26)
      # Ubuntu 24.04+ (noble): libncurses5/libaio1/libidn11/libpng12/libcloog-ppl1 no longer exist (ncurses6 and 64-bit time_t transition, as in Debian 13)
      pkgCompatList="libncurses6 libtinfo6 libncurses-dev libaio1t64 libidn2-dev"
      ;;
    *)
      echo "${CFAILURE}Your system Ubuntu ${Ubuntu_ver} are not supported!${CEND}"
      kill -9 $$; exit 1;
      ;;
  esac
  pkgList="libperl-dev pkg-config libsodium-dev libbz2-dev libxslt-dev libjpeg-dev libxml2-dev libxpm-dev libfreetype-dev debian-keyring debian-archive-keyring build-essential gcc g++ make cmake autoconf libjpeg8 libjpeg8-dev libpng-dev libxml2 libxml2-dev zlib1g zlib1g-dev libc6 libc6-dev libc-client2007e-dev libglib2.0-0 libglib2.0-dev bzip2 libzip-dev libbz2-1.0 ${pkgCompatList} libaio-dev numactl libreadline-dev curl libcurl3-gnutls libcurl4-gnutls-dev libcurl4-openssl-dev e2fsprogs libkrb5-3 libkrb5-dev libltdl-dev openssl net-tools libssl-dev libtool libevent-dev re2c libsasl2-dev libxslt1-dev libicu-dev libsqlite3-dev bison flex patch vim zip unzip tmux htop bc dc expect libexpat1-dev rsyslog libonig-dev libtirpc-dev libnss3 rsync git lsof lrzsz chrony psmisc wget sysv-rc apt-transport-https ca-certificates software-properties-common gnupg ufw libiconv-dev libfreetype6-dev libexif-dev gettext-dev libgmp-dev"
  export DEBIAN_FRONTEND=noninteractive
  for Package in ${pkgList}; do
    apt-get --no-install-recommends -y install ${Package}
  done
}

installDepsBySrc() {
  [ ! -d "${oneinstack_dir}/src" ] && mkdir -p ${oneinstack_dir}/src
  pushd ${oneinstack_dir}/src > /dev/null
  if command -v lsof >/dev/null 2>&1; then
    echo 'already initialize' > ~/.oneinstack
  else
    echo "${CFAILURE}${PM} config error parsing file failed${CEND}"
    kill -9 $$; exit 1;
  fi

  popd > /dev/null
}
