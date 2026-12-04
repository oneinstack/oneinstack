#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

_openssl_ensure_perl_deps() {
  if ! command -v perl >/dev/null 2>&1; then
    [ "${PM}" == 'apt-get' ] && DEBIAN_FRONTEND=noninteractive apt-get -y update >/dev/null 2>&1
    ${PM} -y install perl >/dev/null 2>&1
  fi
  if [ "${PM}" == 'yum' ]; then
    if ! perl -MIPC::Cmd -MFindBin -e 1 >/dev/null 2>&1; then
      if command -v dnf >/dev/null 2>&1; then
        dnf -y install perl-core perl-IPC-Cmd perl-FindBin >/dev/null 2>&1 || true
      else
        yum -y install perl-core perl-IPC-Cmd perl-FindBin >/dev/null 2>&1 || true
      fi
    fi
  fi
}

_openssl_get_bin_ver() {
  local bin_path="$1"
  [ -x "${bin_path}" ] || return 1
  "${bin_path}" version 2>/dev/null | awk '{print $2}'
}

_openssl_get_nginx_ssl_ver() {
  local nginx_bin="$1"
  [ -x "${nginx_bin}" ] || return 1
  "${nginx_bin}" -V 2>&1 | sed -n 's/^built with OpenSSL \([^ ]*\).*/\1/p' | head -n 1
}

_openssl_download_tarball() {
  local ver="$1"
  local filename="openssl-${ver}.tar.gz"
  src_url="${mirror_link:-https://cdn.oneinstack.com}/oneinstack/src/${filename}"
  Download_src no_kill
  if [ -s "${filename}" ] && gzip -t "${filename}" >/dev/null 2>&1; then
    return 0
  fi
  rm -f "${filename}"
  return 1
}

_openssl_system_has_soname() {
  local soname="$1"
  local dir
  for dir in /lib /lib64 /usr/lib /usr/lib64 /usr/lib/x86_64-linux-gnu /usr/lib/aarch64-linux-gnu; do
    if [ -e "${dir}/${soname}" ]; then
      return 0
    fi
  done
  return 1
}

_openssl_install_standalone() {
  local ver="$1"
  local prefix="${openssl_install_dir:-/usr/local/openssl}"
  local major="${ver%%.*}"
  local ts backup_dir=""
  ts=$(date +"%Y%m%d_%H%M%S")

  _openssl_ensure_perl_deps

  rm -rf "openssl-${ver}"
  if ! tar xzf "openssl-${ver}.tar.gz"; then
    echo "${CFAILURE}Failed to extract openssl-${ver}.tar.gz! ${CEND}"
    return 1
  fi

  pushd "openssl-${ver}" > /dev/null || return 1
  local cfg_rc=0 zlib_opt=""
  [ -f /usr/include/zlib.h ] && zlib_opt="zlib"
  if [ "${major}" -ge 3 ] 2>/dev/null; then
    ./config --prefix="${prefix}" --openssldir="${prefix}" --libdir=lib shared ${zlib_opt} "-Wl,-rpath=${prefix}/lib" || cfg_rc=$?
  elif [[ "${ver}" =~ ^1\.1\. ]]; then
    ./config --prefix="${prefix}" --openssldir="${prefix}" shared ${zlib_opt} "-Wl,-rpath=${prefix}/lib" -fPIC || cfg_rc=$?
  else
    ./config --prefix="${prefix}" --openssldir="${prefix}" shared ${zlib_opt} "-Wl,-rpath=${prefix}/lib" -fPIC || cfg_rc=$?
    [ ${cfg_rc} -eq 0 ] && { make depend || cfg_rc=$?; }
  fi

  if [ ${cfg_rc} -ne 0 ]; then
    echo "${CFAILURE}OpenSSL ${ver} configure failed! ${CEND}"
    popd > /dev/null
    rm -rf "openssl-${ver}"
    return 1
  fi

  if ! make -j "${THREAD:-1}"; then
    echo "${CFAILURE}OpenSSL ${ver} compilation failed! ${CEND}"
    popd > /dev/null
    rm -rf "openssl-${ver}"
    return 1
  fi

  if [ ! -x "apps/openssl" ] || [ ! -f "libcrypto.a" ]; then
    echo "${CFAILURE}OpenSSL ${ver} build artifacts are incomplete! ${CEND}"
    popd > /dev/null
    rm -rf "openssl-${ver}"
    return 1
  fi

  if [ -d "${prefix}" ]; then
    backup_dir="${prefix}_bak_${ts}"
    /bin/mv "${prefix}" "${backup_dir}" || {
      echo "${CFAILURE}Failed to backup existing ${prefix}! ${CEND}"
      popd > /dev/null
      rm -rf "openssl-${ver}"
      return 1
    }
  fi

  local inst_rc=0
  if [[ "${ver}" =~ ^1\.0\. ]]; then
    make install || inst_rc=$?
  else
    make install_sw install_ssldirs || inst_rc=$?
  fi
  popd > /dev/null
  rm -rf "openssl-${ver}"

  local installed_ver=""
  if [ ${inst_rc} -eq 0 ] && [ -x "${prefix}/bin/openssl" ]; then
    installed_ver=$(_openssl_get_bin_ver "${prefix}/bin/openssl")
  fi

  if [ ${inst_rc} -ne 0 ] || [ "${installed_ver}" != "${ver}" ]; then
    echo "${CFAILURE}OpenSSL ${ver} installation verification failed (got: ${installed_ver:-none}). Rolling back...${CEND}"
    rm -rf "${prefix}"
    [ -n "${backup_dir}" ] && [ -d "${backup_dir}" ] && /bin/mv "${backup_dir}" "${prefix}"
    return 1
  fi

  # Keep lib64 compatibility link inside prefix for tools that inspect lib64
  if [ -d "${prefix}/lib" ] && [ ! -e "${prefix}/lib64" ]; then
    ln -s lib "${prefix}/lib64"
  fi

  # Ensure CA bundle is available for standalone OpenSSL
  src_url="${mirror_link}/oneinstack/src/cacert.pem"
  Download_src no_kill
  if [ -s "cacert.pem" ]; then
    /bin/cp -f "cacert.pem" "${prefix}/cert.pem"
  elif [ -n "${backup_dir}" ] && [ -s "${backup_dir}/cert.pem" ]; then
    /bin/cp -f "${backup_dir}/cert.pem" "${prefix}/cert.pem"
  elif [ -s "/etc/ssl/certs/ca-certificates.crt" ]; then
    /bin/cp -f "/etc/ssl/certs/ca-certificates.crt" "${prefix}/cert.pem"
  elif [ -s "/etc/pki/tls/certs/ca-bundle.crt" ]; then
    /bin/cp -f "/etc/pki/tls/certs/ca-bundle.crt" "${prefix}/cert.pem"
  fi

  # Only register /etc/ld.so.conf.d/openssl.conf if the new SONAME does not collide with OS libraries
  local target_soname=""
  if [ "${major}" -ge 3 ] 2>/dev/null; then
    target_soname="libssl.so.3"
  elif [[ "${ver}" =~ ^1\.1\. ]]; then
    target_soname="libssl.so.1.1"
  fi

  if [ -n "${target_soname}" ] && ! _openssl_system_has_soname "${target_soname}"; then
    echo "${prefix}/lib" > /etc/ld.so.conf.d/openssl.conf
    ldconfig
  else
    # Avoid shadowing distro libssl.so.3 / libssl.so.1.1 used by sshd/dnf/apt; binaries use RPATH
    if [ -f /etc/ld.so.conf.d/openssl.conf ] && grep -qx "${prefix}/lib" /etc/ld.so.conf.d/openssl.conf 2>/dev/null; then
      rm -f /etc/ld.so.conf.d/openssl.conf
      ldconfig
    fi
  fi

  [ -n "${backup_dir}" ] && echo "Previous ${prefix} backed up at: ${CMSG}${backup_dir}${CEND}"
  echo "${CSUCCESS}Standalone OpenSSL upgraded to ${installed_ver} (${prefix}/bin/openssl).${CEND}"
  return 0
}

_openssl_reload_nginx() {
  local nginx_bin="$1"
  local pid_file=""
  local candidate
  for candidate in /var/run/nginx.pid /run/nginx.pid "${nginx_install_dir}/logs/nginx.pid" "${openresty_install_dir}/nginx/logs/nginx.pid"; do
    if [ -s "${candidate}" ]; then
      pid_file="${candidate}"
      break
    fi
  done

  if [ -n "${pid_file}" ]; then
    local old_pid
    old_pid=$(cat "${pid_file}" 2>/dev/null)
    if [ -n "${old_pid}" ] && kill -0 "${old_pid}" 2>/dev/null; then
      kill -USR2 "${old_pid}" 2>/dev/null || true
      local wait_i new_pid=""
      for wait_i in 1 2 3 4 5 6 7 8 9 10; do
        if [ -s "${pid_file}.oldbin" ] && [ -s "${pid_file}" ]; then
          new_pid=$(cat "${pid_file}" 2>/dev/null)
          if [ -n "${new_pid}" ] && [ "${new_pid}" != "${old_pid}" ] && kill -0 "${new_pid}" 2>/dev/null; then
            kill -QUIT "$(cat "${pid_file}.oldbin")" 2>/dev/null || true
            return 0
          fi
        fi
        sleep 1
      done
    fi
  fi

  if pgrep -x nginx >/dev/null 2>&1; then
    if ! systemctl restart nginx >/dev/null 2>&1 && ! service nginx restart >/dev/null 2>&1; then
      "${nginx_bin}" -s quit >/dev/null 2>&1 || true
      sleep 1
      "${nginx_bin}" >/dev/null 2>&1 || true
    fi
  fi
  return 0
}

_openssl_rebuild_nginx() {
  local ver="$1"
  local nginx_bin="${nginx_install_dir}/sbin/nginx"
  [ -x "${nginx_bin}" ] || return 0

  local nginx_v_out cur_nginx_ver cur_ssl_ver configure_args_tmp configure_args
  nginx_v_out=$("${nginx_bin}" -V 2>&1)
  cur_nginx_ver=$(printf '%s\n' "${nginx_v_out}" | sed -n 's@^nginx version: nginx/\([^ ]*\).*@\1@p' | head -n 1)
  cur_ssl_ver=$(printf '%s\n' "${nginx_v_out}" | sed -n 's/^built with OpenSSL \([^ ]*\).*/\1/p' | head -n 1)
  configure_args_tmp=$(printf '%s\n' "${nginx_v_out}" | sed -n 's/^configure arguments:[[:space:]]*//p' | head -n 1)

  if [ -z "${cur_nginx_ver}" ]; then
    echo "${CWARNING}Unable to detect installed Nginx version; skipping Nginx rebuild.${CEND}"
    return 1
  fi
  if [ "${cur_ssl_ver}" == "${ver}" ]; then
    echo "${CMSG}Nginx ${cur_nginx_ver} is already built with OpenSSL ${ver}; skipping rebuild.${CEND}"
    return 0
  fi
  if echo "${configure_args_tmp}" | grep -q -- '--with-http_v3_module' && [[ ! "${ver}" =~ ^[3-9]\. ]]; then
    echo "${CWARNING}Nginx ${cur_nginx_ver} has --with-http_v3_module which requires OpenSSL 3.x; skipping Nginx rebuild for OpenSSL ${ver}.${CEND}"
    return 1
  fi

  echo
  echo "${CMSG}Rebuilding Nginx ${cur_nginx_ver} with OpenSSL ${ver} (was: ${cur_ssl_ver:-unknown})...${CEND}"

  src_url="https://nginx.org/download/nginx-${cur_nginx_ver}.tar.gz"
  Download_src no_kill
  if [ ! -s "nginx-${cur_nginx_ver}.tar.gz" ]; then
    echo "${CFAILURE}Failed to download nginx-${cur_nginx_ver}.tar.gz; skipping Nginx rebuild.${CEND}"
    return 1
  fi

  # Extract a clean OpenSSL source tree so Nginx configures OpenSSL from scratch
  rm -rf "openssl-${ver}"
  tar xzf "openssl-${ver}.tar.gz" || {
    echo "${CFAILURE}Failed to extract clean openssl-${ver}.tar.gz for Nginx rebuild.${CEND}"
    return 1
  }

  configure_args="${configure_args_tmp}"
  if echo "${configure_args}" | grep -q -- '--with-openssl='; then
    configure_args=$(printf '%s\n' "${configure_args}" | sed -E "s@--with-openssl=[^[:space:]]+@--with-openssl=../openssl-${ver}@g")
  else
    configure_args="${configure_args} --with-openssl=../openssl-${ver}"
  fi

  if echo "${configure_args}" | grep -q -- '--with-pcre=../pcre2-'; then
    src_url="${mirror_link}/oneinstack/src/pcre2-${pcre2_ver}.tar.gz"
    Download_src no_kill
    [ -s "pcre2-${pcre2_ver}.tar.gz" ] && tar xzf "pcre2-${pcre2_ver}.tar.gz"
    configure_args=$(printf '%s\n' "${configure_args}" | sed -E "s@--with-pcre=\.\./pcre2-[^[:space:]]+@--with-pcre=../pcre2-${pcre2_ver}@g")
  elif echo "${configure_args}" | grep -q -- '--with-pcre=../pcre-'; then
    src_url="${mirror_link}/oneinstack/src/pcre-${pcre_ver}.tar.gz"
    Download_src no_kill
    [ -s "pcre-${pcre_ver}.tar.gz" ] && tar xzf "pcre-${pcre_ver}.tar.gz"
    configure_args=$(printf '%s\n' "${configure_args}" | sed -E "s@--with-pcre=\.\./pcre-[^[:space:]]+@--with-pcre=../pcre-${pcre_ver}@g")
  fi

  if echo "${configure_args}" | grep -q -- 'ngx_devel_kit'; then
    src_url="${mirror_link}/oneinstack/src/ngx_devel_kit.tar.gz"
    Download_src no_kill
    [ -s "ngx_devel_kit.tar.gz" ] && tar xzf ngx_devel_kit.tar.gz
  fi

  if echo "${configure_args}" | grep -q -- 'lua-nginx-module'; then
    src_url="${mirror_link}/oneinstack/src/lua-nginx-module-${lua_nginx_module_ver}.tar.gz"
    Download_src no_kill
    [ -s "lua-nginx-module-${lua_nginx_module_ver}.tar.gz" ] && tar xzf "lua-nginx-module-${lua_nginx_module_ver}.tar.gz"
    configure_args=$(printf '%s\n' "${configure_args}" | sed -E "s@lua-nginx-module(-[^[:space:]]+)?@lua-nginx-module-${lua_nginx_module_ver}@g")
  fi

  if echo "${configure_args}" | grep -q -- '--add-module=../ngx_brotli'; then
    src_url="${mirror_link}/oneinstack/src/ngx_brotli.tar.gz"
    Download_src no_kill
    [ -s "ngx_brotli.tar.gz" ] && tar xzf ngx_brotli.tar.gz
    if [ -d "ngx_brotli/deps/brotli" ] && [ ! -e "ngx_brotli/deps/brotli/out/libbrotlienc.a" ] && [ ! -e "ngx_brotli/deps/brotli/out/libbrotlienc-static.a" ]; then
      pushd ngx_brotli/deps/brotli > /dev/null
      mkdir -p out && pushd out > /dev/null
      local cmake_bin
      [ -e "/usr/bin/cmake3" ] && cmake_bin=cmake3 || cmake_bin=cmake
      if command -v "${cmake_bin}" >/dev/null 2>&1; then
        "${cmake_bin}" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_C_FLAGS="-Ofast -funroll-loops -ffunction-sections -fdata-sections -Wl,--gc-sections" -DCMAKE_INSTALL_PREFIX=./installed ..
        "${cmake_bin}" --build . --config Release --target brotlienc -j "${THREAD:-1}"
      fi
      popd > /dev/null
      popd > /dev/null
    fi
    if [ ! -e "ngx_brotli/deps/brotli/out/libbrotlienc.a" ] && [ ! -e "ngx_brotli/deps/brotli/out/libbrotlienc-static.a" ]; then
      configure_args=$(printf '%s\n' "${configure_args}" | sed 's@--add-module=../ngx_brotli@@g')
    fi
  fi

  rm -rf "nginx-${cur_nginx_ver}"
  tar xzf "nginx-${cur_nginx_ver}.tar.gz" || {
    rm -rf "openssl-${ver}"
    echo "${CFAILURE}Failed to extract nginx-${cur_nginx_ver}.tar.gz! ${CEND}"
    return 1
  }

  pushd "nginx-${cur_nginx_ver}" > /dev/null || return 1
  sed -i 's@CFLAGS="$CFLAGS -g"@#CFLAGS="$CFLAGS -g"@' auto/cc/gcc
  export LUAJIT_LIB=/usr/local/lib
  export LUAJIT_INC=/usr/local/include/luajit-2.1
  if ! eval "./configure ${configure_args}" || ! make -j "${THREAD:-1}"; then
    popd > /dev/null
    rm -rf "nginx-${cur_nginx_ver}" "openssl-${ver}"
    echo "${CFAILURE}Failed to rebuild Nginx ${cur_nginx_ver} with OpenSSL ${ver}! ${CEND}"
    return 1
  fi

  if [ ! -x "objs/nginx" ]; then
    popd > /dev/null
    rm -rf "nginx-${cur_nginx_ver}" "openssl-${ver}"
    echo "${CFAILURE}Rebuilt Nginx binary not found! ${CEND}"
    return 1
  fi

  local built_ssl_ver
  built_ssl_ver=$(_openssl_get_nginx_ssl_ver "./objs/nginx")
  if [ "${built_ssl_ver}" != "${ver}" ]; then
    popd > /dev/null
    rm -rf "nginx-${cur_nginx_ver}" "openssl-${ver}"
    echo "${CFAILURE}Rebuilt Nginx reports OpenSSL ${built_ssl_ver:-unknown} instead of ${ver}; aborting replacement! ${CEND}"
    return 1
  fi

  local bak_bin="${nginx_bin}.bak.$(date +%Y%m%d_%H%M%S)"
  /bin/mv -f "${nginx_bin}" "${bak_bin}"
  /bin/cp objs/nginx "${nginx_bin}"
  chmod +x "${nginx_bin}"
  if ! "${nginx_bin}" -t >/dev/null 2>&1; then
    echo "${CFAILURE}Rebuilt Nginx failed config test (nginx -t); restoring previous binary! ${CEND}"
    /bin/mv -f "${bak_bin}" "${nginx_bin}"
    popd > /dev/null
    rm -rf "nginx-${cur_nginx_ver}" "openssl-${ver}"
    return 1
  fi

  popd > /dev/null
  rm -rf "nginx-${cur_nginx_ver}" "openssl-${ver}" "pcre2-${pcre2_ver}" "pcre-${pcre_ver}" ngx_brotli ngx_devel_kit "lua-nginx-module-${lua_nginx_module_ver}"
  _openssl_reload_nginx "${nginx_bin}"
  echo "${CSUCCESS}Nginx ${cur_nginx_ver} rebuilt with OpenSSL ${ver} and reloaded successfully! (backup: ${bak_bin})${CEND}"
  return 0
}

_openssl_rebuild_openresty() {
  local ver="$1"
  local or_bin="${openresty_install_dir}/nginx/sbin/nginx"
  [ -x "${or_bin}" ] || return 0

  local or_v_out cur_or_ver cur_ssl_ver http3_opt=""
  or_v_out=$("${or_bin}" -V 2>&1)
  cur_or_ver=$(printf '%s\n' "${or_v_out}" | sed -n 's@^nginx version: openresty/\([^ ]*\).*@\1@p' | head -n 1)
  cur_ssl_ver=$(printf '%s\n' "${or_v_out}" | sed -n 's/^built with OpenSSL \([^ ]*\).*/\1/p' | head -n 1)

  if [ -z "${cur_or_ver}" ]; then
    echo "${CWARNING}Unable to detect installed OpenResty version; skipping OpenResty rebuild.${CEND}"
    return 1
  fi
  if [ "${cur_ssl_ver}" == "${ver}" ]; then
    echo "${CMSG}OpenResty ${cur_or_ver} is already built with OpenSSL ${ver}; skipping rebuild.${CEND}"
    return 0
  fi

  if printf '%s\n' "${or_v_out}" | grep -q -- '--with-http_v3_module'; then
    if [[ "${ver}" =~ ^[3-9]\. ]]; then
      http3_opt="--with-http_v3_module"
    else
      echo "${CWARNING}OpenResty ${cur_or_ver} uses --with-http_v3_module which requires OpenSSL 3.x; skipping rebuild for OpenSSL ${ver}.${CEND}"
      return 1
    fi
  fi

  echo
  echo "${CMSG}Rebuilding OpenResty ${cur_or_ver} with OpenSSL ${ver} (was: ${cur_ssl_ver:-unknown})...${CEND}"

  src_url="https://openresty.org/download/openresty-${cur_or_ver}.tar.gz"
  Download_src no_kill
  if [ ! -s "openresty-${cur_or_ver}.tar.gz" ]; then
    echo "${CFAILURE}Failed to download openresty-${cur_or_ver}.tar.gz; skipping OpenResty rebuild.${CEND}"
    return 1
  fi

  src_url="${mirror_link}/oneinstack/src/pcre-${pcre_ver}.tar.gz"
  Download_src no_kill
  if [ ! -s "pcre-${pcre_ver}.tar.gz" ]; then
    echo "${CFAILURE}Failed to download pcre-${pcre_ver}.tar.gz; skipping OpenResty rebuild.${CEND}"
    return 1
  fi

  rm -rf "openssl-${ver}" "openresty-${cur_or_ver}" "pcre-${pcre_ver}"
  tar xzf "openssl-${ver}.tar.gz" && tar xzf "pcre-${pcre_ver}.tar.gz" && tar xzf "openresty-${cur_or_ver}.tar.gz" || {
    echo "${CFAILURE}Failed to extract OpenResty/OpenSSL/PCRE sources! ${CEND}"
    return 1
  }

  pushd "openresty-${cur_or_ver}" > /dev/null || return 1
  sed -i 's@CFLAGS="$CFLAGS -g"@#CFLAGS="$CFLAGS -g"@' "bundle/nginx-${cur_or_ver%.*}/auto/cc/gcc" 2>/dev/null || true
  if ! ./configure --prefix="${openresty_install_dir}" --user="${run_user}" --group="${run_group}" \
    --with-http_stub_status_module --with-http_sub_module --with-http_v2_module ${http3_opt} \
    --with-http_ssl_module --with-http_gzip_static_module --with-http_realip_module \
    --with-http_flv_module --with-http_mp4_module \
    "--with-openssl=../openssl-${ver}" "--with-pcre=../pcre-${pcre_ver}" --with-pcre-jit \
    --with-ld-opt='-ljemalloc -Wl,-u,pcre_version' ${nginx_modules_options} \
    || ! make -j "${THREAD:-1}"; then
    popd > /dev/null
    rm -rf "openresty-${cur_or_ver}" "openssl-${ver}" "pcre-${pcre_ver}"
    echo "${CFAILURE}Failed to rebuild OpenResty ${cur_or_ver} with OpenSSL ${ver}! ${CEND}"
    return 1
  fi

  local built_or_bin="build/nginx-${cur_or_ver%.*}/objs/nginx"
  if [ ! -x "${built_or_bin}" ]; then
    popd > /dev/null
    rm -rf "openresty-${cur_or_ver}" "openssl-${ver}" "pcre-${pcre_ver}"
    echo "${CFAILURE}Rebuilt OpenResty nginx binary not found! ${CEND}"
    return 1
  fi

  local built_ssl_ver
  built_ssl_ver=$(_openssl_get_nginx_ssl_ver "./${built_or_bin}")
  if [ "${built_ssl_ver}" != "${ver}" ]; then
    popd > /dev/null
    rm -rf "openresty-${cur_or_ver}" "openssl-${ver}" "pcre-${pcre_ver}"
    echo "${CFAILURE}Rebuilt OpenResty reports OpenSSL ${built_ssl_ver:-unknown} instead of ${ver}; aborting! ${CEND}"
    return 1
  fi

  local bak_bin="${or_bin}.bak.$(date +%Y%m%d_%H%M%S)"
  /bin/mv -f "${or_bin}" "${bak_bin}"
  if ! make install || ! "${or_bin}" -t >/dev/null 2>&1; then
    echo "${CFAILURE}Rebuilt OpenResty failed install or config test; restoring previous binary! ${CEND}"
    /bin/mv -f "${bak_bin}" "${or_bin}"
    popd > /dev/null
    rm -rf "openresty-${cur_or_ver}" "openssl-${ver}" "pcre-${pcre_ver}"
    return 1
  fi

  popd > /dev/null
  rm -rf "openresty-${cur_or_ver}" "openssl-${ver}" "pcre-${pcre_ver}"
  _openssl_reload_nginx "${or_bin}"
  echo "${CSUCCESS}OpenResty ${cur_or_ver} rebuilt with OpenSSL ${ver} and reloaded successfully! (backup: ${bak_bin})${CEND}"
  return 0
}

_openssl_update_apache() {
  local ver="$1"
  local prefix="${openssl_install_dir:-/usr/local/openssl}"
  local httpd_bin="${apache_install_dir}/bin/httpd"
  [ -x "${httpd_bin}" ] || return 0

  local mod_ssl="${apache_install_dir}/modules/mod_ssl.so"
  local check_target="${httpd_bin}"
  [ -f "${mod_ssl}" ] && check_target="${mod_ssl}"

  local ldd_out=""
  ldd_out=$(ldd "${check_target}" 2>/dev/null || true)

  # If Apache already links to ${prefix}/lib and has no missing shared libraries, a restart loads the upgraded .so
  if printf '%s\n' "${ldd_out}" | grep -q "${prefix}/lib" && ! printf '%s\n' "${ldd_out}" | grep -q "not found"; then
    echo
    echo "${CMSG}Apache is already dynamically linked against ${prefix}/lib; restarting Apache...${CEND}"
    if "${httpd_bin}" -t >/dev/null 2>&1; then
      systemctl restart httpd >/dev/null 2>&1 || service httpd restart >/dev/null 2>&1 || "${apache_install_dir}/bin/apachectl" -k restart >/dev/null 2>&1 || true
      echo "${CSUCCESS}Apache restarted with upgraded OpenSSL ${ver}!${CEND}"
      return 0
    fi
  fi

  local cur_apache_ver
  cur_apache_ver=$("${httpd_bin}" -v 2>/dev/null | grep -i version | awk -F'/| ' '{print $4}')
  if [ -z "${cur_apache_ver}" ]; then
    echo "${CWARNING}Unable to detect installed Apache version; skipping Apache rebuild.${CEND}"
    return 1
  fi

  echo
  echo "${CMSG}Rebuilding Apache ${cur_apache_ver} against OpenSSL ${ver} (${prefix})...${CEND}"

  src_url="https://archive.apache.org/dist/httpd/httpd-${cur_apache_ver}.tar.gz"
  Download_src no_kill
  if [ ! -s "httpd-${cur_apache_ver}.tar.gz" ]; then
    echo "${CFAILURE}Failed to download httpd-${cur_apache_ver}.tar.gz; skipping Apache rebuild.${CEND}"
    return 1
  fi

  if [ ! -e "${apr_install_dir}/bin/apr-1-config" ]; then
    src_url="https://archive.apache.org/dist/apr/apr-${apr_ver}.tar.gz"
    Download_src no_kill
    if [ -s "apr-${apr_ver}.tar.gz" ]; then
      tar xzf "apr-${apr_ver}.tar.gz" && pushd "apr-${apr_ver}" > /dev/null && ./configure --prefix="${apr_install_dir}" && make -j "${THREAD:-1}" && make install && popd > /dev/null
      rm -rf "apr-${apr_ver}"
    fi
  fi
  if [ ! -e "${apr_install_dir}/bin/apu-1-config" ]; then
    src_url="https://archive.apache.org/dist/apr/apr-util-${apr_util_ver}.tar.gz"
    Download_src no_kill
    if [ -s "apr-util-${apr_util_ver}.tar.gz" ]; then
      tar xzf "apr-util-${apr_util_ver}.tar.gz" && pushd "apr-util-${apr_util_ver}" > /dev/null && ./configure --prefix="${apr_install_dir}" --with-apr="${apr_install_dir}" && make -j "${THREAD:-1}" && make install && popd > /dev/null
      rm -rf "apr-util-${apr_util_ver}"
    fi
  fi

  local pcre_opt="--with-pcre"
  [ -x "/usr/local/bin/pcre2-config" ] && pcre_opt="--with-pcre=/usr/local/bin/pcre2-config"

  rm -rf "httpd-${cur_apache_ver}"
  tar xzf "httpd-${cur_apache_ver}.tar.gz" || {
    echo "${CFAILURE}Failed to extract httpd-${cur_apache_ver}.tar.gz! ${CEND}"
    return 1
  }

  pushd "httpd-${cur_apache_ver}" > /dev/null || return 1
  if ! PKG_CONFIG_PATH="${prefix}/lib/pkgconfig:${PKG_CONFIG_PATH}" \
    LDFLAGS="-ldl -Wl,-rpath,${prefix}/lib" \
    ./configure --prefix="${apache_install_dir}" --enable-mpms-shared=all ${pcre_opt} \
      --with-apr="${apr_install_dir}" --with-apr-util="${apr_install_dir}" \
      --enable-headers --enable-mime-magic --enable-deflate --enable-proxy --enable-so \
      --enable-dav --enable-rewrite --enable-remoteip --enable-expires \
      --enable-static-support --enable-suexec --enable-mods-shared=most \
      --enable-nonportable-atomics=yes --enable-ssl "--with-ssl=${prefix}" \
      --enable-http2 --with-nghttp2=/usr/local \
    || ! make -j "${THREAD:-1}"; then
    popd > /dev/null
    rm -rf "httpd-${cur_apache_ver}"
    echo "${CFAILURE}Failed to rebuild Apache ${cur_apache_ver} with OpenSSL ${ver}! ${CEND}"
    return 1
  fi

  if [ ! -e "httpd" ]; then
    popd > /dev/null
    rm -rf "httpd-${cur_apache_ver}"
    echo "${CFAILURE}Rebuilt Apache binary not found! ${CEND}"
    return 1
  fi

  local apache_bak="${apache_install_dir}_bak_$(date +%Y%m%d_%H%M%S)"
  systemctl stop httpd >/dev/null 2>&1 || service httpd stop >/dev/null 2>&1 || "${apache_install_dir}/bin/apachectl" -k stop >/dev/null 2>&1 || true
  /bin/cp -a "${apache_install_dir}" "${apache_bak}"

  if ! make install || ! "${httpd_bin}" -t >/dev/null 2>&1; then
    echo "${CFAILURE}Rebuilt Apache failed install or config test; rolling back...${CEND}"
    rm -rf "${apache_install_dir}"
    /bin/mv "${apache_bak}" "${apache_install_dir}"
    systemctl start httpd >/dev/null 2>&1 || service httpd start >/dev/null 2>&1 || "${apache_install_dir}/bin/apachectl" -k start >/dev/null 2>&1 || true
    popd > /dev/null
    rm -rf "httpd-${cur_apache_ver}"
    return 1
  fi

  popd > /dev/null
  rm -rf "httpd-${cur_apache_ver}"
  systemctl start httpd >/dev/null 2>&1 || service httpd start >/dev/null 2>&1 || "${apache_install_dir}/bin/apachectl" -k start >/dev/null 2>&1 || true
  echo "${CSUCCESS}Apache ${cur_apache_ver} rebuilt against OpenSSL ${ver} and restarted successfully! (backup: ${apache_bak})${CEND}"
  return 0
}

Upgrade_OpenSSL() {
  mkdir -p "${oneinstack_dir}/src"
  pushd "${oneinstack_dir}/src" > /dev/null || return 1

  local prefix="${openssl_install_dir:-/usr/local/openssl}"
  local OLD_openssl_ver="" SYS_openssl_ver="" NGINX_openssl_ver="" OPENRESTY_openssl_ver=""
  local has_nginx=0 has_openresty=0 has_apache=0 has_tengine=0

  [ -x "${prefix}/bin/openssl" ] && OLD_openssl_ver=$(_openssl_get_bin_ver "${prefix}/bin/openssl")
  [ -x "/usr/bin/openssl" ] && SYS_openssl_ver=$(_openssl_get_bin_ver "/usr/bin/openssl")
  if [ -x "${nginx_install_dir}/sbin/nginx" ]; then
    has_nginx=1
    NGINX_openssl_ver=$(_openssl_get_nginx_ssl_ver "${nginx_install_dir}/sbin/nginx")
  fi
  if [ -x "${openresty_install_dir}/nginx/sbin/nginx" ]; then
    has_openresty=1
    OPENRESTY_openssl_ver=$(_openssl_get_nginx_ssl_ver "${openresty_install_dir}/nginx/sbin/nginx")
  fi
  [ -x "${apache_install_dir}/bin/httpd" ] && has_apache=1
  [ -x "${tengine_install_dir}/sbin/nginx" ] && has_tengine=1

  local Latest_openssl_ver="${openssl_ver:-3.5.10}"

  echo
  echo "Current Standalone OpenSSL (${prefix}): ${CMSG}${OLD_openssl_ver:-Not installed}${CEND}"
  [ -n "${SYS_openssl_ver}" ] && echo "System OpenSSL (/usr/bin/openssl, untouched): ${CMSG}${SYS_openssl_ver}${CEND}"
  [ ${has_nginx} -eq 1 ] && echo "Nginx Built-in OpenSSL: ${CMSG}${NGINX_openssl_ver:-unknown}${CEND}"
  [ ${has_openresty} -eq 1 ] && echo "OpenResty Built-in OpenSSL: ${CMSG}${OPENRESTY_openssl_ver:-unknown}${CEND}"
  [ ${has_apache} -eq 1 ] && echo "Apache Detected: ${CMSG}${apache_install_dir}${CEND}"
  [ ${has_tengine} -eq 1 ] && echo "${CWARNING}Note: Tengine uses OpenSSL 1.1.1 in OneinStack and will not be auto-rebuilt for OpenSSL 3.x.${CEND}"

  while :; do
    echo
    if [ "${openssl_flag}" != 'y' ]; then
      read -e -p "Please input upgrade OpenSSL Version(default: ${Latest_openssl_ver}): " NEW_openssl_ver
    fi
    NEW_openssl_ver=${NEW_openssl_ver:-${Latest_openssl_ver}}
    [ "${NEW_openssl_ver}" == "latest" ] && NEW_openssl_ver="${Latest_openssl_ver}"
    NEW_openssl_ver="${NEW_openssl_ver#openssl-}"

    if [[ ! "${NEW_openssl_ver}" =~ ^[0-9]+\.[0-9]+\.[0-9]+[a-z]?$ ]]; then
      echo "${CWARNING}input error! Invalid OpenSSL version format (example: ${Latest_openssl_ver}).${CEND}"
      [ "${openssl_flag}" == 'y' ] && { popd > /dev/null; return 1; }
      unset NEW_openssl_ver
      continue
    fi

    local need_standalone=1 need_nginx=0 need_openresty=0 need_apache=0
    [ "${OLD_openssl_ver}" == "${NEW_openssl_ver}" ] && need_standalone=0
    [ ${has_nginx} -eq 1 ] && [ "${NGINX_openssl_ver}" != "${NEW_openssl_ver}" ] && need_nginx=1
    [ ${has_openresty} -eq 1 ] && [ "${OPENRESTY_openssl_ver}" != "${NEW_openssl_ver}" ] && need_openresty=1
    if [ ${has_apache} -eq 1 ]; then
      local apache_check="${apache_install_dir}/bin/httpd"
      [ -f "${apache_install_dir}/modules/mod_ssl.so" ] && apache_check="${apache_install_dir}/modules/mod_ssl.so"
      local apache_ldd
      apache_ldd=$(ldd "${apache_check}" 2>/dev/null || true)
      if [ ${need_standalone} -eq 1 ] || ! printf '%s\n' "${apache_ldd}" | grep -q "${prefix}/lib" || printf '%s\n' "${apache_ldd}" | grep -q "not found"; then
        need_apache=1
      fi
    fi

    if [ ${need_standalone} -eq 0 ] && [ ${need_nginx} -eq 0 ] && [ ${need_openresty} -eq 0 ] && [ ${need_apache} -eq 0 ]; then
      echo "${CWARNING}OpenSSL and all detected web services are already on ${NEW_openssl_ver}!${CEND}"
      popd > /dev/null
      return 0
    fi

    echo "Downloading openssl-${NEW_openssl_ver}.tar.gz..."
    if _openssl_download_tarball "${NEW_openssl_ver}"; then
      echo "Download [${CMSG}openssl-${NEW_openssl_ver}.tar.gz${CEND}] successfully! "
      break
    else
      echo "${CWARNING}OpenSSL ${NEW_openssl_ver} download failed or version does not exist! ${CEND}"
      [ "${openssl_flag}" == 'y' ] && { popd > /dev/null; return 1; }
      unset NEW_openssl_ver
    fi
  done

  local rebuild_web_flag="y"
  if [ "${openssl_flag}" != 'y' ]; then
    if [ ${has_nginx} -eq 1 ] || [ ${has_openresty} -eq 1 ] || [ ${has_apache} -eq 1 ]; then
      while :; do
        read -e -p "Do you want to rebuild/reload detected web services (Nginx/OpenResty/Apache) with OpenSSL ${NEW_openssl_ver}? [y/n](Default: y): " rebuild_web_flag
        rebuild_web_flag=${rebuild_web_flag:-y}
        [[ "${rebuild_web_flag}" =~ ^[yn]$ ]] && break
        echo "${CWARNING}input error! Please only input 'y' or 'n'${CEND}"
      done
    fi
    echo "Press Ctrl+c to cancel or Press any key to continue..."
    char=$(get_char)
  fi

  local upgrade_rc=0
  if [ "${OLD_openssl_ver}" != "${NEW_openssl_ver}" ]; then
    _openssl_install_standalone "${NEW_openssl_ver}" || {
      popd > /dev/null
      return 1
    }
  else
    echo "${CMSG}Standalone OpenSSL (${prefix}) is already at ${NEW_openssl_ver}; skipping standalone build.${CEND}"
  fi

  if [ "${rebuild_web_flag}" == 'y' ]; then
    if [ ${has_nginx} -eq 1 ]; then
      _openssl_rebuild_nginx "${NEW_openssl_ver}" || upgrade_rc=1
    fi
    if [ ${has_openresty} -eq 1 ]; then
      _openssl_rebuild_openresty "${NEW_openssl_ver}" || upgrade_rc=1
    fi
    if [ ${has_apache} -eq 1 ]; then
      _openssl_update_apache "${NEW_openssl_ver}" || upgrade_rc=1
    fi
  fi

  echo
  echo "==================== OpenSSL Upgrade Summary ===================="
  echo "Standalone OpenSSL: ${CMSG}$("${prefix}/bin/openssl" version 2>/dev/null || echo 'N/A')${CEND} (${prefix}/bin/openssl)"
  [ -x "/usr/bin/openssl" ] && echo "System OpenSSL (untouched): ${CMSG}$(/usr/bin/openssl version 2>/dev/null)${CEND}"
  [ ${has_nginx} -eq 1 ] && echo "Nginx OpenSSL: ${CMSG}$(_openssl_get_nginx_ssl_ver "${nginx_install_dir}/sbin/nginx")${CEND}"
  [ ${has_openresty} -eq 1 ] && echo "OpenResty OpenSSL: ${CMSG}$(_openssl_get_nginx_ssl_ver "${openresty_install_dir}/nginx/sbin/nginx")${CEND}"
  echo "================================================================="

  popd > /dev/null
  return ${upgrade_rc}
}
