#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

verify_archive_integrity() {
  local target="$1"
  [ ! -f "${target}" ] && return 1
  case "${target}" in
    *.tar.gz|*.tgz)
      gzip -t "${target}" >/dev/null 2>&1 || return 1
      ;;
    *.tar.xz|*.xz)
      command -v xz >/dev/null 2>&1 && { xz -t "${target}" >/dev/null 2>&1 || return 1; }
      ;;
    *.tar.bz2|*.bz2)
      command -v bzip2 >/dev/null 2>&1 && { bzip2 -t "${target}" >/dev/null 2>&1 || return 1; }
      ;;
    *.zip)
      command -v unzip >/dev/null 2>&1 && { unzip -tq "${target}" >/dev/null 2>&1 || return 1; }
      ;;
  esac
  return 0
}

Download_src() {
  local filename="${src_url##*/}"
  
  # Remove pseudo-files from previous failed attempts or corrupted archives
  if [ -e "${filename}" ]; then
    local sz=$(wc -c < "${filename}" 2>/dev/null | tr -d ' ')
    if [ -n "$sz" ] && [ "$sz" -lt 1000 ]; then
      if grep -qi "<html>\|404 Not Found\|301 Moved" "${filename}" 2>/dev/null; then
        rm -f "${filename}"
      fi
    fi
    if [ -f "${filename}" ] && ! verify_archive_integrity "${filename}"; then
      echo "${CWARNING}Existing file ${filename} is corrupted or truncated, removing to re-download...${CEND}"
      rm -f "${filename}"
    fi
  fi

  if [ -s "${filename}" ]; then
    echo "[${CMSG}${filename}${CEND}] found"
    return 0
  fi

  # Build URL fallback array
  local urls=()
  
  # 1. ALWAYS inject cdn.oneinstack.com/oneinstack/src as the absolute primary
  local oneinstack_url="https://cdn.oneinstack.com/oneinstack/src/${filename}"
  urls+=("${oneinstack_url}")

  # PHP source archives use the OneinStack mirror as the CDN fallback.
  local oneinstack_mirror_url="https://mirrors.oneinstack.com/oneinstack/src/${filename}"
  if [[ "${filename}" =~ ^php-[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz$ ]]; then
    urls+=("${oneinstack_mirror_url}")
  fi
  
  # 2. Add the requested src_url if it's different
  if [ "${src_url}" != "${oneinstack_url}" ] && [ "${src_url}" != "${oneinstack_mirror_url}" ]; then
    urls+=("${src_url}")
  fi

  # 3. Add known regional/alternative backups
  if [[ "${src_url}" == *"mirrors.tuna.tsinghua.edu.cn"* ]]; then
    urls+=("${src_url/mirrors.tuna.tsinghua.edu.cn/mirrors.ustc.edu.cn}")
  elif [[ "${src_url}" == *"ftp.postgresql.org/pub"* ]]; then
    urls+=("${src_url/ftp.postgresql.org\/pub/ftp.heanet.ie\/mirrors\/postgresql}")
  elif [[ "${filename}" =~ ^php-[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz$ ]] && [[ "${src_url}" != *"www.php.net"* ]]; then
    urls+=("https://www.php.net/distributions/${filename}")
    urls+=("https://museum.php.net/php5/${filename}")
  elif [ "${filename}" == "php-7.3-CVE-2026-1119.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-7.3-CVE-2026-1119.patch")
  elif [ "${filename}" == "php-7.3-CVE-2026-1217.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-7.3-CVE-2026-1217.patch")
  elif [ "${filename}" == "php-7.4-CVE-2026-109618-109619.patch" ]; then
    urls+=("https://github.com/php/php-src/commit/712e60f9edfd03f0960fc4fc3c2c375f42b90aa2.patch")
  elif [ "${filename}" == "php-7.4-CVE-2026-1119.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-7.4-CVE-2026-1119.patch")
  elif [ "${filename}" == "php-7.4-CVE-2026-1217.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-7.4-CVE-2026-1217.patch")
  elif [ "${filename}" == "php-8.0-CVE-2026-1217.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-8.0-CVE-2026-1217.patch")
  elif [ "${filename}" == "php-8.1-CVE-2026-109618-109619.patch" ]; then
    urls+=("https://github.com/php/php-src/commit/1d7dec178a094e6e75b229ce22754045f8c6070a.patch")
  elif [ "${filename}" == "php-8.1-CVE-2026-1217.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/php-8.1-CVE-2026-1217.patch")
  elif [ "${filename}" == "mysql-5.7-cmake4.patch" ]; then
    urls+=("https://raw.githubusercontent.com/oneinstack/oneinstack/main/src/mysql-5.7-cmake4.patch")
  elif [[ "${filename}" =~ ^openssl-([0-9]+\.[0-9]+\.[0-9]+[a-z]?)\.tar\.gz$ ]]; then
    if [[ "${BASH_REMATCH[1]}" =~ ^[3-9]\. ]]; then
      urls+=("https://github.com/openssl/openssl/releases/download/openssl-${BASH_REMATCH[1]}/${filename}")
      urls+=("https://www.openssl.org/source/${filename}")
    else
      urls+=("https://www.openssl.org/source/${filename}")
      urls+=("https://www.openssl.org/source/old/${BASH_REMATCH[1]%[a-z]}/${filename}")
      urls+=("https://github.com/openssl/openssl/releases/download/OpenSSL_${BASH_REMATCH[1]//./_}/${filename}")
    fi
  elif [[ "${filename}" =~ ^openresty-[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz$ ]]; then
    urls+=("https://openresty.org/download/${filename}")
  elif [[ "${filename}" =~ ^httpd-[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz$ ]]; then
    urls+=("https://archive.apache.org/dist/httpd/${filename}")
  elif [[ "${filename}" =~ ^nginx-[0-9]+\.[0-9]+\.[0-9]+\.tar\.gz$ ]]; then
    urls+=("https://nginx.org/download/${filename}")
  elif [[ "${filename}" =~ ^pcre2-([0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/PCRE2Project/pcre2/releases/download/pcre2-${BASH_REMATCH[1]}/${filename}")
  elif [[ "${filename}" =~ ^curl-([0-9]+)\.([0-9]+)\.([0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/curl/curl/releases/download/curl-${BASH_REMATCH[1]}_${BASH_REMATCH[2]}_${BASH_REMATCH[3]}/${filename}")
    urls+=("https://curl.se/download/${filename}")
  elif [[ "${filename}" =~ ^libiconv-[0-9]+\.[0-9]+(\.[0-9]+)?\.tar\.gz$ ]]; then
    urls+=("https://mirrors.aliyun.com/gnu/libiconv/${filename}")
    urls+=("https://ftp.gnu.org/gnu/libiconv/${filename}")
  elif [[ "${filename}" =~ ^freetype-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://downloads.sourceforge.net/project/freetype/freetype2/${BASH_REMATCH[1]}/${filename}")
    urls+=("https://download.savannah.gnu.org/releases/freetype/${filename}")
  elif [[ "${filename}" =~ ^libsodium-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/jedisct1/libsodium/releases/download/${BASH_REMATCH[1]}-RELEASE/${filename}")
    urls+=("https://download.libsodium.org/libsodium/releases/${filename}")
  elif [[ "${filename}" =~ ^libzip-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/nih-at/libzip/releases/download/v${BASH_REMATCH[1]}/${filename}")
    urls+=("https://libzip.org/download/${filename}")
  elif [[ "${filename}" =~ ^redis-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://download.redis.io/releases/${filename}")
    urls+=("https://github.com/redis/redis/archive/refs/tags/${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^valkey-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/valkey-io/valkey/archive/refs/tags/${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^memcached-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://www.memcached.org/files/${filename}")
    urls+=("https://github.com/memcached/memcached/releases/download/${BASH_REMATCH[1]}/${filename}")
  elif [[ "${filename}" =~ ^node-v([0-9]+\.[0-9]+\.[0-9]+)-linux-.*\.tar\.gz$ ]]; then
    urls+=("https://nodejs.org/dist/v${BASH_REMATCH[1]}/${filename}")
    urls+=("https://mirrors.tuna.tsinghua.edu.cn/nodejs-release/v${BASH_REMATCH[1]}/${filename}")
  elif [[ "${filename}" =~ ^icu4c-([0-9]+_[0-9]+)-src\.tgz$ ]]; then
    urls+=("https://github.com/unicode-org/icu/releases/download/release-${BASH_REMATCH[1]/_/-}/${filename}")
  elif [[ "${filename}" =~ ^lua-resty-core-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/openresty/lua-resty-core/archive/refs/tags/v${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^lua-resty-lrucache-([0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/openresty/lua-resty-lrucache/archive/refs/tags/v${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^lua-nginx-module-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/openresty/lua-nginx-module/archive/refs/tags/v${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^luajit2-(2\.[0-9]+-[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/openresty/luajit2/archive/refs/tags/v${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^lua-cjson-([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/openresty/lua-cjson/archive/refs/tags/${BASH_REMATCH[1]}.tar.gz")
  elif [[ "${filename}" =~ ^mariadb-([0-9]+\.[0-9]+\.[0-9]+)-linux-systemd-x86_64\.tar\.gz$ ]]; then
    urls+=("https://archive.mariadb.org/mariadb-${BASH_REMATCH[1]}/bintar-linux-systemd-x86_64/${filename}")
    urls+=("https://mirrors.tuna.tsinghua.edu.cn/mariadb/mariadb-${BASH_REMATCH[1]}/bintar-linux-systemd-x86_64/${filename}")
  elif [[ "${filename}" =~ ^mariadb-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://archive.mariadb.org/mariadb-${BASH_REMATCH[1]}/source/${filename}")
    urls+=("https://mirrors.tuna.tsinghua.edu.cn/mariadb/mariadb-${BASH_REMATCH[1]}/source/${filename}")
  elif [[ "${filename}" =~ ^fail2ban-([0-9]+\.[0-9]+\.[0-9]+)\.tar\.gz$ ]]; then
    urls+=("https://github.com/fail2ban/fail2ban/archive/refs/tags/${BASH_REMATCH[1]}.tar.gz")
  fi

  local success=0
  for url in "${urls[@]}"; do
    for attempt in 1 2 3; do
      if ! wget --limit-rate=100M --tries=2 --timeout=20 -c --no-check-certificate "${url}" || ! verify_archive_integrity "${filename}"; then
        if command -v curl >/dev/null 2>&1; then
          curl -k -fL --connect-timeout 15 --retry 2 -C - -o "${filename}" "${url}"
        fi
      fi

      if [ -e "${filename}" ]; then
        local sz=$(wc -c < "${filename}" 2>/dev/null | tr -d ' ')
        if [ -n "$sz" ] && [ "$sz" -lt 1000 ]; then
          if grep -qi "<html>\|404 Not Found\|301 Moved" "${filename}" 2>/dev/null; then
            rm -f "${filename}"
            continue
          fi
        fi

        if ! verify_archive_integrity "${filename}"; then
          echo "${CWARNING}Downloaded file ${filename} from ${url} (attempt ${attempt}) is incomplete or corrupted...${CEND}"
          [ ${attempt} -eq 3 ] && rm -f "${filename}"
          sleep 1
          continue
        fi

        success=1
        break 2
      fi
      sleep 1
    done
    rm -f "${filename}"
  done

  if [ ${success} -eq 0 ]; then
    echo "${CFAILURE}Auto download failed or package corrupted! You can manually download ${filename} from ${src_url} into oneinstack/src directory.${CEND}"
    if [ "$1" != "no_kill" ]; then
      kill -9 $$; exit 1;
    fi
  fi
}
