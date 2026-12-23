#!/bin/bash
# Author:  Alpha Eva <kaneawk AT gmail.com>
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

checkDownload() {
  [ ! -d "${oneinstack_dir}/src" ] && mkdir -p ${oneinstack_dir}/src
  pushd ${oneinstack_dir}/src > /dev/null
  # General system utils
  if [ "${with_old_openssl_flag}" == 'y' ]; then
    echo "Download openSSL..."
    src_url=${mirror_link}/oneinstack/src/openssl-${openssl102_ver}.tar.gz && Download_src
    echo "Download cacert.pem..."
    src_url=https://curl.se/ca/cacert.pem && Download_src
  elif [ "${with_openssl11_flag}" == 'y' ]; then
    echo "Download openSSL ${openssl11_ver}..."
    src_url=${mirror_link}/oneinstack/src/openssl-${openssl11_ver}.tar.gz && Download_src
    echo "Download cacert.pem..."
    src_url=https://curl.se/ca/cacert.pem && Download_src
  fi

  # openssl
  if [ "${nginx_option}" == '1' ] || [ "${nginx_option}" == '3' ]; then
    echo "Download openSSL ${openssl_ver}..."
    src_url=https://github.com/openssl/openssl/releases/download/openssl-${openssl_ver}/openssl-${openssl_ver}.tar.gz && Download_src
  elif [ "${nginx_option}" == '2' ]; then
    echo "Download openSSL ${openssl11_ver}..."
    src_url=${mirror_link}/oneinstack/src/openssl-${openssl11_ver}.tar.gz && Download_src
  fi

  # jemalloc
  if [[ ${nginx_option} =~ ^[1-3]$ ]] || [[ "${db_option}" =~ ^[0-9]$|^1[0-2]$|^1[5-7]$ ]]; then
    echo "Download jemalloc..."
    src_url=https://github.com/jemalloc/jemalloc/releases/download/${jemalloc_ver}/jemalloc-${jemalloc_ver}.tar.bz2 && Download_src
  fi

  # pcre / pcre2
  if [ "${nginx_option}" == '1' ] || [ "${apache_flag}" == 'y' ]; then
    echo "Download pcre2..."
    src_url=${mirror_link}/oneinstack/src/pcre2-${pcre2_ver}.tar.gz && Download_src
  fi
  if [[ "${nginx_option}" =~ ^[2-3]$ ]]; then
    echo "Download pcre..."
    src_url=${mirror_link}/oneinstack/src/pcre-${pcre_ver}.tar.gz && Download_src
  fi

  # nginx/tengine/openresty
  case "${nginx_option}" in
    1)
      echo "Download nginx..."
      src_url=${mirror_link}/oneinstack/src/nginx-${nginx_ver}.tar.gz && Download_src
      src_url=${mirror_link}/oneinstack/src/ngx_brotli.tar.gz && Download_src no_kill
      ;;
    2)
      echo "Download tengine..."
      src_url=${mirror_link}/oneinstack/src/tengine-${tengine_ver}.tar.gz && Download_src
      ;;
    3)
      echo "Download openresty..."
      src_url=${mirror_link}/oneinstack/src/openresty-${openresty_ver}.tar.gz && Download_src
      ;;
  esac

  # if nginx_option=4 download caddy
  if [ "${nginx_option}" == '4' ]; then
    echo "Download caddy ${caddy_ver}"
    src_url=https://github.com/caddyserver/caddy/releases/download/v${caddy_ver}/caddy_${caddy_ver}_linux_${SYS_ARCH}.tar.gz && Download_src
  fi

  # caddy
  if [ "${caddy_flag}" == 'y' ]; then
    echo "Download caddy ${caddy_ver}"
    src_url=https://github.com/caddyserver/caddy/releases/download/v${caddy_ver}/caddy_${caddy_ver}_linux_${SYS_ARCH}.tar.gz && Download_src
  fi

  # apache
  if [ "${apache_flag}" == 'y' ]; then
    echo "Download apache 2.4..."
    src_url=https://archive.apache.org/dist/httpd/httpd-${apache_ver}.tar.gz && Download_src
    src_url=https://archive.apache.org/dist/apr/apr-${apr_ver}.tar.gz && Download_src
    src_url=https://archive.apache.org/dist/apr/apr-util-${apr_util_ver}.tar.gz && Download_src
    src_url=https://github.com/nghttp2/nghttp2/releases/download/v${nghttp2_ver}/nghttp2-${nghttp2_ver}.tar.gz && Download_src
  fi

  # tomcat
  case "${tomcat_option}" in
    1)
      echo "Download tomcat 11..."
      src_url=${mirror_link}/apache/tomcat/v${tomcat11_ver}/apache-tomcat-${tomcat11_ver}.tar.gz && Download_src
      ;;
    2)
      echo "Download tomcat 10..."
      src_url=${mirror_link}/apache/tomcat/v${tomcat10_ver}/apache-tomcat-${tomcat10_ver}.tar.gz && Download_src
      ;;
    3)
      echo "Download tomcat 9..."
      src_url=${mirror_link}/apache/tomcat/v${tomcat9_ver}/apache-tomcat-${tomcat9_ver}.tar.gz && Download_src
      ;;
    4)
      echo "Download tomcat 8..."
      src_url=${mirror_link}/apache/tomcat/v${tomcat8_ver}/apache-tomcat-${tomcat8_ver}.tar.gz && Download_src
      ;;
    5)
      echo "Download tomcat 7..."
      src_url=${mirror_link}/apache/tomcat/v${tomcat7_ver}/apache-tomcat-${tomcat7_ver}.tar.gz && Download_src
      src_url=${mirror_link}/apache/tomcat/v${tomcat7_ver}/catalina-jmx-remote.jar && Download_src
      ;;
  esac

  # jdk apr
  if [[ "${jdk_option}" =~ ^[1-4]$ ]]; then
    echo "Download apr..."
    src_url=https://archive.apache.org/dist/apr/apr-${apr_ver}.tar.gz && Download_src
  fi

  if [[ "${db_option}" =~ ^[0-9]$|^1[0-9]$|^2[0-2]$ ]]; then
    if [[ "${db_option}" =~ ^[0,1,2,9]$|^10$|^16$ ]] && [ "${dbinstallmethod}" == "2" ]; then
      [[ "${db_option}" =~ ^0$ ]] && boost_ver=${boost_mysql84_ver}
      [[ "${db_option}" =~ ^1$ ]] && boost_ver=${boost_mysql80_ver}
      [[ "${db_option}" =~ ^2$|^10$ ]] && boost_ver=${boost_oldver}
      [[ "${db_option}" =~ ^9$|^16$ ]] && boost_ver=${boost_percona_ver}
      echo "Download boost..."
      [ "${OUTIP_STATE}"x == "China"x ] && DOWN_ADDR_BOOST=${mirror_link}/oneinstack/src || DOWN_ADDR_BOOST=https://downloads.sourceforge.net/project/boost/boost/${boost_ver}
      boostVersion2=$(echo ${boost_ver} | awk -F. '{print $1"_"$2"_"$3}')
      src_url=${DOWN_ADDR_BOOST}/boost_${boostVersion2}.tar.gz && Download_src
    fi

    case "${db_option}" in
      16)
        # Percona 8.4 LTS
        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download Percona 8.4 binary package..."
          FILE_NAME=Percona-Server-${percona84_ver}-Linux.x86_64.glibc${percona84_glibc:-2.28}-minimal.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ] && [ "${percona84_glibc:-2.28}" == "2.28" ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-8.4/Percona-Server-${percona84_ver}/binary/tarball
          fi
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download Percona 8.4 source package..."
          FILE_NAME=percona-server-${percona84_ver}.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-8.4/Percona-Server-${percona84_ver}/source/tarball
          fi
        fi
        # start download
        src_url=${DOWN_ADDR_PERCONA}/${FILE_NAME} && Download_src
        # Percona official downloads publish .sha256sum files (not .md5sum),
        # while the OneinStack mirror hosts .md5sum files for legacy/source tarballs.
        if [[ "${DOWN_ADDR_PERCONA}" == *"downloads.percona.com"* ]]; then
          CHECKSUM_CMD=sha256sum
          CHECKSUM_FILE=${FILE_NAME}.sha256sum
          CHECKSUM_REGEX='^[0-9a-fA-F]{64}$'
        else
          CHECKSUM_CMD=md5sum
          CHECKSUM_FILE=${FILE_NAME}.md5sum
          CHECKSUM_REGEX='^[0-9a-fA-F]{32}$'
        fi
        src_url=${DOWN_ADDR_PERCONA}/${CHECKSUM_FILE} && Download_src
        # verifying download
        PERCONA_TAR_CHECKSUM=$(awk -v f="${FILE_NAME}" '$2 == f || $2 == "*" f {found=$1; exit} NR == 1 {first=$1} END {print (found ? found : first)}' "${CHECKSUM_FILE}" 2>/dev/null | tr 'A-F' 'a-f')
        [[ "${PERCONA_TAR_CHECKSUM}" =~ ${CHECKSUM_REGEX} ]] || PERCONA_TAR_CHECKSUM=""
        if [ -z "${PERCONA_TAR_CHECKSUM}" ]; then
          PERCONA_TAR_CHECKSUM=$(curl -fsSL "${DOWN_ADDR_PERCONA}/${CHECKSUM_FILE}" 2>/dev/null | awk -v f="${FILE_NAME}" '$2 == f || $2 == "*" f {found=$1; exit} NR == 1 {first=$1} END {print (found ? found : first)}' | tr 'A-F' 'a-f')
          [[ "${PERCONA_TAR_CHECKSUM}" =~ ${CHECKSUM_REGEX} ]] || PERCONA_TAR_CHECKSUM=""
        fi
        if [ "${md5sum_flag}" == 'y' ] && [ -z "${PERCONA_TAR_CHECKSUM}" ]; then
          echo "${CFAILURE}${FILE_NAME} checksum verification failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$("${CHECKSUM_CMD}" "${FILE_NAME}" | awk '{print $1}' | tr 'A-F' 'a-f')" != "${PERCONA_TAR_CHECKSUM}" ]; do
          wget -c --no-check-certificate "${DOWN_ADDR_PERCONA}/${FILE_NAME}"; sleep 1
          let "tryDlCount++"
          [ "$("${CHECKSUM_CMD}" "${FILE_NAME}" | awk '{print $1}' | tr 'A-F' 'a-f')" == "${PERCONA_TAR_CHECKSUM}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      15)
        DOWN_ADDR_MYSQL=${mirror_link}/oneinstack/src
        DOWN_ADDR_MYSQL_BK=https://cdn.mysql.com/Downloads/MySQL-9.7
        mysql97_arch=$(MySQL97_Arch) || {
          echo "${CFAILURE}MySQL 9.7 requires x86_64 or aarch64 architecture.${CEND}"
          return 1
        }
        FILE_NAME=mysql-${mysql97_ver}-linux-glibc2.28-${mysql97_arch}.tar.xz
        echo "Download MySQL 9.7 LTS binary package..."
        if [ "${DOWN_ADDR_MYSQL}" != "https://cdn.oneinstack.com/oneinstack/src" ]; then
          src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src no_kill
        fi
        src_url=${DOWN_ADDR_MYSQL_BK}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src no_kill

        MYSQL_TAR_MD5=$(awk '{print $1}' "${FILE_NAME}.md5" 2>/dev/null)
        [[ "${MYSQL_TAR_MD5}" =~ ^[0-9a-fA-F]{32}$ ]] || MYSQL_TAR_MD5=""
        if [ -z "${MYSQL_TAR_MD5}" ]; then
          if [ "${mysql97_arch}" == 'aarch64' ]; then
            MYSQL_TAR_MD5="${mysql97_aarch64_md5}"
          else
            MYSQL_TAR_MD5="${mysql97_md5}"
          fi
        fi
        if [ -n "${MYSQL_TAR_MD5}" ] && [ "$(md5sum "${FILE_NAME}" | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; then
          rm -f "${FILE_NAME}"
          wget --limit-rate=100M --tries=3 -c "${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}"
        fi
        if [ -n "${MYSQL_TAR_MD5}" ] && [ "$(md5sum "${FILE_NAME}" | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; then
          echo "${CFAILURE}${FILE_NAME} checksum verification failed.${CEND}"
          return 1
        fi
        ;;
      0)
        # MySQL 8.4
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MYSQL=https://cdn.oneinstack.com/oneinstack/src
          DOWN_ADDR_MYSQL_BK=https://cdn.oneinstack.com/oneinstack/src
        else
          DOWN_ADDR_MYSQL=https://cdn.oneinstack.com/oneinstack/src
          DOWN_ADDR_MYSQL_BK=https://cdn.oneinstack.com/oneinstack/src
        fi

        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download MySQL 8.4 binary package..."
          FILE_NAME=mysql-${mysql84_ver}-linux-glibc${mysql_glibc}-x86_64.tar.xz
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download MySQL 8.4 source package..."
          FILE_NAME=mysql-${mysql84_ver}.tar.gz
        fi
        # start download
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src
        # verifying download
        MYSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MYSQL_TAR_MD5}" ] && MYSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MYSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      1)
        # MySQL 8.0
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MYSQL=https://cdn.oneinstack.com/oneinstack/src
          DOWN_ADDR_MYSQL_BK=https://cdn.oneinstack.com/oneinstack/src
        else
          DOWN_ADDR_MYSQL=https://cdn.oneinstack.com/oneinstack/src
          DOWN_ADDR_MYSQL_BK=https://cdn.oneinstack.com/oneinstack/src
        fi

        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download MySQL 8.0 binary package..."
          FILE_NAME=mysql-${mysql80_ver}-linux-glibc${mysql_glibc}-x86_64.tar.xz
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download MySQL 8.0 source package..."
          FILE_NAME=mysql-${mysql80_ver}.tar.gz
        fi
        # start download
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src
        # verifying download
        MYSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MYSQL_TAR_MD5}" ] && MYSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MYSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        if [ "${dbinstallmethod}" == '1' ] && which xz >/dev/null 2>&1; then
          if ! xz -t ${FILE_NAME} >/dev/null 2>&1; then
            echo "${CFAILURE}${FILE_NAME} is corrupt or truncated! Removing bad package. Please manually place complete package into oneinstack/src.${CEND}"
            rm -f ${FILE_NAME} ${FILE_NAME}.md5
            kill -9 $$; exit 1;
          fi
        fi
        ;;
      2)
        # MySQL 5.7
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MYSQL=https://cdn.mysql.com/Downloads/MySQL-5.7
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
          DOWN_ADDR_MYSQL_BK2=https://mirrors.aliyun.com/mysql/MySQL-5.7
        else
          DOWN_ADDR_MYSQL=https://cdn.mysql.com/Downloads/MySQL-5.7
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
        fi

        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download MySQL 5.7 binary package..."
          FILE_NAME=mysql-${mysql57_ver}-linux-glibc2.12-x86_64.tar.gz
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download MySQL 5.7 source package..."
          FILE_NAME=mysql-${mysql57_ver}.tar.gz
          src_url=${mirror_link}/oneinstack/src/mysql-5.7-cmake4.patch && Download_src
        fi
        # start download
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src
        # verifying download
        MYSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MYSQL_TAR_MD5}" ] && MYSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MYSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      3)
        # MySQL 5.6
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MYSQL=http://mirrors.aliyun.com/mysql/MySQL-5.6
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
          DOWN_ADDR_MYSQL_BK2=https://mirrors.aliyun.com/mysql/MySQL-5.6
        else
          DOWN_ADDR_MYSQL=https://cdn.mysql.com/Downloads/MySQL-5.6
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
        fi

        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download MySQL 5.6 binary package..."
          FILE_NAME=mysql-${mysql56_ver}-linux-glibc2.12-x86_64.tar.gz
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download MySQL 5.6 source package..."
          FILE_NAME=mysql-${mysql56_ver}.tar.gz
        fi
        # start download
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src
        # verifying download
        MYSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MYSQL_TAR_MD5}" ] && MYSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MYSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      4)
        # MySQL 5.5
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MYSQL=http://mirrors.aliyun.com/mysql/MySQL-5.5
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
          DOWN_ADDR_MYSQL_BK2=https://mirrors.aliyun.com/mysql/MySQL-5.5
        else
          DOWN_ADDR_MYSQL=https://cdn.mysql.com/Downloads/MySQL-5.5
          DOWN_ADDR_MYSQL_BK=${mirror_link}/oneinstack/src
        fi

        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download MySQL 5.5 binary package..."
          FILE_NAME=mysql-${mysql55_ver}-linux-glibc2.12-x86_64.tar.gz
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download MySQL 5.5 source package..."
          FILE_NAME=mysql-${mysql55_ver}.tar.gz
          src_url=${mirror_link}/oneinstack/src/mysql-5.5-fix-arm-client_plugin.patch && Download_src
        fi
        # start download
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MYSQL}/${FILE_NAME}.md5 && Download_src
        # verifying download
        MYSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MYSQL_TAR_MD5}" ] && MYSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MYSQL_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MYSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MYSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      [5-8]|17)
	case "${db_option}" in
          5)
            mariadb_ver=${mariadb1011_ver}
	    ;;
          6)
            mariadb_ver=${mariadb118_ver}
	    ;;
          17)
            mariadb_ver=${mariadb123_ver}
	    ;;
          7)
            mariadb_ver=${mariadb114_ver}
	    ;;
          8)
            mariadb_ver=${mariadb55_ver}
	    ;;
        esac

        if [ "${dbinstallmethod}" == '1' ]; then
          FILE_NAME=mariadb-${mariadb_ver}-linux-systemd-x86_64.tar.gz
	  FILE_TYPE=bintar-linux-systemd-x86_64
        elif [ "${dbinstallmethod}" == '2' ]; then
          FILE_NAME=mariadb-${mariadb_ver}.tar.gz
	  FILE_TYPE=source
        fi

        DOWN_ADDR_MARIADB=${mirror_link}/oneinstack/src/mariadb/mariadb-${mariadb_ver}/${FILE_TYPE}
        DOWN_ADDR_MARIADB_BK=https://archive.mariadb.org/mariadb-${mariadb_ver}/${FILE_TYPE}

        echo "Download MariaDB ${FILE_NAME} package..."
        src_url=${DOWN_ADDR_MARIADB}/${FILE_NAME} && Download_src
        wget --tries=6 -c --no-check-certificate ${DOWN_ADDR_MARIADB}/md5sums.txt -O ${FILE_NAME}.md5
        MARAIDB_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MARAIDB_TAR_MD5}" ] && MARAIDB_TAR_MD5=$(curl -s ${DOWN_ADDR_MARIADB_BK}/md5sums.txt | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MARAIDB_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MARIADB_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MARAIDB_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      9)
        # Percona 8.0
        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download Percona 8.0 binary package..."
          FILE_NAME=Percona-Server-${percona80_ver}-Linux.x86_64.glibc2.28.tar.gz
          DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-8.0/Percona-Server-${percona80_ver}/binary/tarball
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download Percona 8.0 source package..."
          FILE_NAME=percona-server-${percona80_ver}.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-8.0/Percona-Server-${percona80_ver}/source/tarball
          fi
        fi
        # start download
        src_url=${DOWN_ADDR_PERCONA}/${FILE_NAME} && Download_src
        src_url=${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum && Download_src
        # verifying download
        PERCONA_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5sum)
        [ -z "${PERCONA_TAR_MD5}" ] && PERCONA_TAR_MD5=$(curl -s ${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${PERCONA_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_PERCONA}/${FILE_NAME}; sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${PERCONA_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      10)
        # Precona 5.7
        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download Percona 5.7 binary package..."
          FILE_NAME=Percona-Server-${percona57_ver}-Linux.x86_64.glibc2.17.tar.gz
          DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.7/Percona-Server-${percona57_ver}/binary/tarball
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download Percona 5.7 source package..."
          FILE_NAME=percona-server-${percona57_ver}.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.7/Percona-Server-${percona57_ver}/source/tarball
          fi
        fi
        # start download
        src_url=${DOWN_ADDR_PERCONA}/${FILE_NAME} && Download_src
        src_url=${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum && Download_src
        # verifying download
        PERCONA_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5sum)
        [ -z "${PERCONA_TAR_MD5}" ] && PERCONA_TAR_MD5=$(curl -s ${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${PERCONA_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_PERCONA}/${FILE_NAME}; sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${PERCONA_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      11)
        # Precona 5.6
        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download Percona 5.6 binary package..."
          perconaVerStr1=$(echo ${percona56_ver} | sed "s@-@-rel@")
          FILE_NAME=Percona-Server-${perconaVerStr1}-Linux.x86_64.${sslLibVer}.tar.gz
          DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.6/Percona-Server-${percona56_ver}/binary/tarball
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download Percona 5.6 source package..."
          FILE_NAME=percona-server-${percona56_ver}.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.6/Percona-Server-${percona56_ver}/source/tarball
          fi
        fi
        # start download
        src_url=${DOWN_ADDR_PERCONA}/${FILE_NAME} && Download_src
        src_url=${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum && Download_src
        # verifying download
        PERCONA_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5sum)
        [ -z "${PERCONA_TAR_MD5}" ] && PERCONA_TAR_MD5=$(curl -s ${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${PERCONA_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_PERCONA}/${FILE_NAME}; sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${PERCONA_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      12)
        # Percona 5.5
        if [ "${dbinstallmethod}" == '1' ]; then
          echo "Download Percona 5.5 binary package..."
          perconaVerStr1=$(echo ${percona55_ver} | sed "s@-@-rel@")
          FILE_NAME=Percona-Server-${perconaVerStr1}-Linux.x86_64.${sslLibVer}.tar.gz
          DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.5/Percona-Server-${percona55_ver}/binary/tarball
        elif [ "${dbinstallmethod}" == '2' ]; then
          echo "Download Percona 5.5 source package..."
          FILE_NAME=percona-server-${percona55_ver}.tar.gz
          if [ "${OUTIP_STATE}"x == "China"x ]; then
            DOWN_ADDR_PERCONA=${mirror_link}/oneinstack/src
          else
            DOWN_ADDR_PERCONA=https://downloads.percona.com/downloads/Percona-Server-5.5/Percona-Server-${percona55_ver}/source/tarball
          fi
        fi
        # start download
        src_url=${DOWN_ADDR_PERCONA}/${FILE_NAME} && Download_src
        src_url=${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum && Download_src
        # verifying download
        PERCONA_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5sum)
        [ -z "${PERCONA_TAR_MD5}" ] && PERCONA_TAR_MD5=$(curl -s ${mirror_link}/oneinstack/src/${FILE_NAME}.md5sum | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${PERCONA_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_PERCONA}/${FILE_NAME}; sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${PERCONA_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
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
        FILE_NAME=postgresql-${pgsql_ver}.tar.gz
        DOWN_ADDR_PGSQL=${mirror_link}/oneinstack/src
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_PGSQL_BK=https://mirrors.tuna.tsinghua.edu.cn/postgresql/source/v${pgsql_ver}
        else
          DOWN_ADDR_PGSQL_BK=https://ftp.postgresql.org/pub/source/v${pgsql_ver}
        fi
        
        src_url=${DOWN_ADDR_PGSQL}/${FILE_NAME} && Download_src no_kill
        src_url=${DOWN_ADDR_PGSQL}/${FILE_NAME}.md5 && Download_src no_kill
        
        PGSQL_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5 2>/dev/null)
        [ -z "${PGSQL_TAR_MD5}" ] && PGSQL_TAR_MD5=$(curl -s ${DOWN_ADDR_PGSQL_BK}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} 2>/dev/null | awk '{print $1}')" != "${PGSQL_TAR_MD5}" ]; do
          # Download_src internally falls back, but if it still fails MD5, we fallback here
          wget -c --no-check-certificate ${DOWN_ADDR_PGSQL_BK}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} 2>/dev/null | awk '{print $1}')" == "${PGSQL_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        ;;
      14)
        # MongoDB
        echo "Download MongoDB binary package..."
        FILE_NAME=${mongodb_pkg}.tgz
        if [ "${OUTIP_STATE}"x == "China"x ]; then
          DOWN_ADDR_MongoDB=${mirror_link}/oneinstack/src
        else
          DOWN_ADDR_MongoDB=https://fastdl.mongodb.org/linux
        fi
        src_url=${DOWN_ADDR_MongoDB}/${FILE_NAME} && Download_src
        src_url=${DOWN_ADDR_MongoDB}/${FILE_NAME}.md5 && Download_src
        MongoDB_TAR_MD5=$(awk '{print $1}' ${FILE_NAME}.md5)
        [ -z "${MongoDB_TAR_MD5}" ] && MongoDB_TAR_MD5=$(curl -s ${DOWN_ADDR_MongoDB}/${FILE_NAME}.md5 | grep ${FILE_NAME} | awk '{print $1}')
        tryDlCount=0
        while [ "${md5sum_flag}" == 'y' ] && [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" != "${MongoDB_TAR_MD5}" ]; do
          wget -c --no-check-certificate ${DOWN_ADDR_MongoDB}/${FILE_NAME};sleep 1
          let "tryDlCount++"
          [ "$(md5sum ${FILE_NAME} | awk '{print $1}')" == "${MongoDB_TAR_MD5}" -o "${tryDlCount}" == '6' ] && break || continue
        done
        if [ "${tryDlCount}" == '6' ]; then
          echo "${CFAILURE}${FILE_NAME} download failed, Please contact the author! ${CEND}"
          kill -9 $$; exit 1;
        fi
        echo "Download MongoDB Shell (mongosh)..."
        src_url=https://downloads.mongodb.com/compass/mongosh-${mongosh_ver}-linux-${SYS_ARCH_n}.tgz && Download_src
        ;;
    esac
  fi

  # PHP
  type PHP_Pkg_Eligible >/dev/null 2>&1 || . "${oneinstack_dir}/include/php_dnf.sh"
  _primary_php_code=""
  _need_php_common_src=0
  _need_primary_php_src=0
  _need_mphp_src=0
  if [[ "${php_option}" =~ ^[1-9]$|^1[0-6]$ ]]; then
    _primary_php_code=$(PHP_Option_To_Code "${php_option}")
    if PHP_Pkg_Eligible "${_primary_php_code}"; then
      echo "${CMSG}Package manager (DNF/APT) detected for PHP ${_primary_php_code}; skipping upfront PHP source download (will download automatically if fallback to source is needed).${CEND}"
    else
      _need_php_common_src=1
      _need_primary_php_src=1
    fi
  fi
  if [[ "${mphp_ver}" =~ ^5[3-6]$|^7[0-4]$|^8[0-6]$ ]]; then
    if PHP_Pkg_Eligible "${mphp_ver}"; then
      echo "${CMSG}Package manager (DNF/APT) detected for MPHP ${mphp_ver}; skipping upfront PHP source download (will download automatically if fallback to source is needed).${CEND}"
    else
      _need_php_common_src=1
      _need_mphp_src=1
    fi
  fi
  if [ "${_need_php_common_src}" -eq 1 ]; then
    Download_PHP_Common_Src
  fi
  if [ "${_need_primary_php_src}" -eq 1 ]; then
    Download_PHP_Version_Src "${_primary_php_code}"
  fi
  if [ "${_need_mphp_src}" -eq 1 ] && [ "${mphp_ver}" != "${_primary_php_code}" ]; then
    Download_PHP_Version_Src "${mphp_ver}"
  fi

  # PHP OPCache
  case "${phpcache_option}" in
    1)
      if [[ "${php_option}" =~ ^[1-2]$ ]] || [[ "${mphp_ver}" =~ ^5[3-4]$ ]]; then
        # php 5.3 5.4
        echo "Download Zend OPCache..."
        src_url=https://pecl.php.net/get/zendopcache-${zendopcache_ver}.tgz && Download_src
      fi
      ;;
    2)
      echo "Download apcu..."
      if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
        src_url=https://pecl.php.net/get/apcu-${apcu_oldver}.tgz && Download_src
      else
        src_url=https://pecl.php.net/get/apcu-${apcu_ver}.tgz && Download_src
      fi
      ;;
    3)
      if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
        # php 5.3 5.4 5.5 5.6
        echo "Download xcache..."
        src_url=https://xcache.lighttpd.net/pub/Releases/${xcache_ver}/xcache-${xcache_ver}.tar.gz && Download_src
      fi
      ;;
    4)
      # php 5.3 5.4
      if [ "${php_option}" == '1' ] || [ "${mphp_ver}" == '53' ]; then
        echo "Download eaccelerator 0.9..."
        src_url=https://github.com/downloads/eaccelerator/eaccelerator/eaccelerator-${eaccelerator_ver}.tar.bz2 && Download_src
      elif [ "${php_option}" == '2' ] || [ "${mphp_ver}" == '54' ]; then
        echo "Download eaccelerator 1.0 dev..."
        src_url=https://github.com/eaccelerator/eaccelerator/tarball/master && Download_src
      fi
      ;;
  esac

  # Zend Guard Loader
  if [ "${pecl_zendguardloader}" == '1' -a "${armplatform}" != 'y' ]; then
    case "${php_option}" in
      4)
        echo "Download zend loader for php 5.6..."
        src_url=${mirror_link}/oneinstack/src/zend-loader-php5.6-linux-x86_64.tar.gz && Download_src
        ;;
      3)
        echo "Download zend loader for php 5.5..."
        src_url=${mirror_link}/oneinstack/src/zend-loader-php5.5-linux-x86_64.tar.gz && Download_src
        ;;
      2)
        echo "Download zend loader for php 5.4..."
        src_url=${mirror_link}/oneinstack/src/ZendGuardLoader-70429-PHP-5.4-linux-glibc23-x86_64.tar.gz && Download_src
        ;;
      1)
        echo "Download zend loader for php 5.3..."
        src_url=${mirror_link}/oneinstack/src/ZendGuardLoader-php-5.3-linux-glibc23-x86_64.tar.gz && Download_src
        ;;
    esac
  fi

  # ioncube
  if [ "${pecl_ioncube}" == '1' ]; then
    echo "Download ioncube..."
    src_url=https://downloads.ioncube.com/loader_downloads/ioncube_loaders_lin_${SYS_ARCH_i}.tar.gz && Download_src
  fi

  # SourceGuardian
  if [ "${pecl_sourceguardian}" == '1' ]; then
    echo "Download SourceGuardian..."
    src_url=${mirror_link}/oneinstack/src/loaders.linux-${ARCH}.tar.gz && Download_src
  fi

  # imageMagick
  if [ "${pecl_imagick}" == '1' ]; then
    echo "Download ImageMagick..."
    src_url=${mirror_link}/oneinstack/src/ImageMagick-${imagemagick_ver}.tar.gz && Download_src
    echo "Download imagick..."
    if [[ "${php_option}" =~ ^1$ ]] || [[ "${mphp_ver}" =~ ^53$ ]]; then
      src_url=https://pecl.php.net/get/imagick-${imagick_oldver}.tgz && Download_src
    elif [[ "${php_option}" =~ ^1[5-6]$ ]] || [[ "${mphp_ver}" =~ ^8[5-6]$ ]]; then
      src_url=https://pecl.php.net/get/imagick-${imagick_php85_ver}.tgz && Download_src
    else
      src_url=https://pecl.php.net/get/imagick-${imagick_ver}.tgz && Download_src
    fi
  fi

  # graphicsmagick
  if [ "${pecl_gmagick}" == '1' ]; then
    echo "Download graphicsmagick..."
    src_url=${mirror_link}/oneinstack/src/GraphicsMagick-${graphicsmagick_ver}.tar.gz && Download_src
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      echo "Download gmagick for php..."
      src_url=https://pecl.php.net/get/gmagick-${gmagick_oldver}.tgz && Download_src
    else
      echo "Download gmagick for php 7.x..."
      src_url=https://pecl.php.net/get/gmagick-${gmagick_ver}.tgz && Download_src
    fi
  fi

  # redis-server
  if [ "${redis_flag}" == 'y' ]; then
    echo "Download redis-server..."
    src_url=${mirror_link}/oneinstack/src/redis-${redis_ver}.tar.gz && Download_src
  fi

  # valkey-server
  if [ "${valkey_flag}" == 'y' ]; then
    echo "Download valkey-server..."
    src_url=${mirror_link}/oneinstack/src/valkey-${valkey_ver}.tar.gz && Download_src
  fi

  # pecl_redis
  if [ "${pecl_redis}" == '1' ]; then
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      echo "Download pecl_redis for php 5.x..."
      src_url=https://pecl.php.net/get/redis-4.3.0.tgz && Download_src
    elif [[ "${php_option}" =~ ^[5-8]$ ]] || [[ "${mphp_ver}" =~ ^7[0-3]$ ]]; then
      echo "Download pecl_redis for php 7.0~7.3..."
      src_url=https://pecl.php.net/get/redis-5.3.7.tgz && Download_src
    else
      echo "Download pecl_redis for php 7.4+..."
      src_url=https://pecl.php.net/get/redis-${pecl_redis_ver}.tgz && Download_src
    fi
  fi

  # memcached-server
  if [ "${memcached_flag}" == 'y' ]; then
    echo "Download memcached-server..."
    [ "${OUTIP_STATE}"x == "China"x ] && DOWN_ADDR=${mirror_link}/oneinstack/src || DOWN_ADDR=http://www.memcached.org/files
    src_url=${DOWN_ADDR}/memcached-${memcached_ver}.tar.gz && Download_src
  fi

  # pecl_memcached
  if [ "${pecl_memcached}" == '1' ]; then
    echo "Download libmemcached..."
    src_url=${mirror_link}/oneinstack/src/libmemcached-${libmemcached_ver}.tar.gz && Download_src
    src_url=${mirror_link}/oneinstack/src/libmemcached-${libmemcached_oldver}.tar.gz && Download_src
    src_url=${mirror_link}/oneinstack/src/libmemcached-build.patch && Download_src
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      echo "Download pecl_memcached for php..."
      src_url=https://pecl.php.net/get/memcached-${pecl_memcached_oldver}.tgz && Download_src
    else
      echo "Download pecl_memcached for php 7.x..."
      src_url=https://pecl.php.net/get/memcached-${pecl_memcached_ver}.tgz && Download_src
    fi
  fi

  # memcached-server pecl_memcached pecl_memcache
  if [ "${pecl_memcache}" == '1' ]; then
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      echo "Download pecl_memcache for php 5.x..."
      src_url=https://pecl.php.net/get/memcache-3.0.8.tgz && Download_src
    elif [[ "${php_option}" =~ ^[5-9]$ ]] || [[ "${mphp_ver}" =~ ^7[0-4]$ ]]; then
      echo "Download pecl_memcache for php 7.x..."
      src_url=https://pecl.php.net/get/memcache-${pecl_memcache_oldver}.tgz && Download_src
    else
      echo "Download pecl_memcache for php 8.x..."
      src_url=https://pecl.php.net/get/memcache-${pecl_memcache_ver}.tgz && Download_src
    fi
  fi

  # pecl_mongodb
  if [ "${pecl_mongodb}" == '1' ]; then
    echo "Download pecl mongo for php..."
    src_url=https://pecl.php.net/get/mongo-${pecl_mongo_ver}.tgz && Download_src
    echo "Download pecl mongodb for php..."
    if [[ "${php_option}" =~ ^4$ ]] || [[ "${mphp_ver}" =~ ^56$ ]]; then
      src_url=https://pecl.php.net/get/mongodb-${pecl_mongodb_php56_ver}.tgz && Download_src
    elif [[ "${php_option}" =~ ^[5-6]$ ]] || [[ "${mphp_ver}" =~ ^7[0-1]$ ]]; then
      src_url=https://pecl.php.net/get/mongodb-${pecl_mongodb_php70_ver}.tgz && Download_src
    elif [[ "${php_option}" =~ ^[7-8]$ ]] || [[ "${mphp_ver}" =~ ^7[2-3]$ ]]; then
      src_url=https://pecl.php.net/get/mongodb-${pecl_mongodb_php72_ver}.tgz && Download_src
    elif [[ "${php_option}" =~ ^(9|10)$ ]] || [[ "${mphp_ver}" =~ ^(74|80)$ ]]; then
      src_url=https://pecl.php.net/get/mongodb-${pecl_mongodb_oldver}.tgz && Download_src
    else
      src_url=https://pecl.php.net/get/mongodb-${pecl_mongodb_ver}.tgz && Download_src
    fi
  fi

  # pecl_xlswriter
  if [ "${pecl_xlswriter}" == '1' ]; then
    echo "Download pecl xlswriter for php..."
    src_url=https://pecl.php.net/get/xlswriter-${xlswriter_ver}.tgz && Download_src
  fi

  # pecl_grpc
  if [ "${pecl_grpc}" == '1' ]; then
    echo "Download pecl grpc for php..."
    src_url=https://pecl.php.net/get/grpc-${grpc_ver}.tgz && Download_src
  fi

  # pecl_igbinary
  if [ "${pecl_igbinary}" == '1' ]; then
    echo "Download pecl igbinary for php..."
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      src_url=https://pecl.php.net/get/igbinary-2.0.8.tgz && Download_src
    else
      src_url=https://pecl.php.net/get/igbinary-${igbinary_ver}.tgz && Download_src
    fi
  fi

  # pecl_msgpack
  if [ "${pecl_msgpack}" == '1' ]; then
    echo "Download pecl msgpack for php..."
    if [[ "${php_option}" =~ ^[1-4]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$ ]]; then
      src_url=https://pecl.php.net/get/msgpack-0.5.7.tgz && Download_src
    elif [[ "${php_option}" =~ ^[5-9]$ ]] || [[ "${mphp_ver}" =~ ^7[0-4]$ ]]; then
      src_url=https://pecl.php.net/get/msgpack-${msgpack_oldver}.tgz && Download_src
    else
      src_url=https://pecl.php.net/get/msgpack-${msgpack_ver}.tgz && Download_src
    fi
  fi

  # pecl_zstd
  if [ "${pecl_zstd}" == '1' ]; then
    echo "Download pecl zstd for php..."
    src_url=https://pecl.php.net/get/zstd-${zstd_ver}.tgz && Download_src
  fi

  # nodejs
  if [ "${nodejs_flag}" == 'y' ]; then
    echo "Download Nodejs..."
    case "${nodejs_option}" in
      3|16)
        nodejs_ver=${nodejs_oldver}
        ;;
      2|24)
        nodejs_ver=${nodejs24_ver}
        ;;
      1|26|"")
        nodejs_ver=${nodejs26_ver:-${nodejs_ver}}
        ;;
    esac
    glibc_ver=$(ldd --version 2>&1 | head -n1 | grep -oE '[0-9]+\.[0-9]+$')
    [ -n "${glibc_ver}" ] && [ "$(printf '%s\n' 2.28 "${glibc_ver}" | sort -V | head -n1)" != "2.28" ] && nodejs_ver=${nodejs_oldver}
    [ "${OUTIP_STATE}"x == "China"x ] && DOWN_ADDR_NODE=https://mirrors.tuna.tsinghua.edu.cn/nodejs-release || DOWN_ADDR_NODE=https://nodejs.org/dist
    src_url=${DOWN_ADDR_NODE}/v${nodejs_ver}/node-v${nodejs_ver}-linux-${SYS_ARCH_n}.tar.gz && Download_src
  fi

  # pureftpd
  if [ "${pureftpd_flag}" == 'y' ]; then
    echo "Download pureftpd..."
    src_url=https://download.pureftpd.org/pub/pure-ftpd/releases/pure-ftpd-${pureftpd_ver}.tar.gz && Download_src
  fi

  # phpMyAdmin
  if [ "${phpmyadmin_flag}" == 'y' ]; then
    echo "Download phpMyAdmin..."
    if [[ "${php_option}" =~ ^[1-6]$ ]] || [[ "${mphp_ver}" =~ ^5[3-6]$|^7[0-1]$ ]]; then
      src_url=https://files.phpmyadmin.net/phpMyAdmin/${phpmyadmin_oldver}/phpMyAdmin-${phpmyadmin_oldver}-all-languages.tar.gz && Download_src
    else
      src_url=https://files.phpmyadmin.net/phpMyAdmin/${phpmyadmin_ver}/phpMyAdmin-${phpmyadmin_ver}-all-languages.tar.gz && Download_src
    fi
  fi

  # clickhouse
  if [ "${clickhouse_flag}" == 'y' ]; then
    echo "Download ClickHouse packages..."
    src_url=https://packages.clickhouse.com/tgz/stable/clickhouse-common-static-${clickhouse_ver}-${SYS_ARCH}.tgz && Download_src
    src_url=https://packages.clickhouse.com/tgz/stable/clickhouse-server-${clickhouse_ver}-${SYS_ARCH}.tgz && Download_src
    src_url=https://packages.clickhouse.com/tgz/stable/clickhouse-client-${clickhouse_ver}-${SYS_ARCH}.tgz && Download_src
  fi

  popd > /dev/null
}
