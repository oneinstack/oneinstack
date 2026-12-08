#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

Install_redis_server() {
  pushd ${oneinstack_dir}/src > /dev/null
  tar xzf redis-${redis_ver}.tar.gz
  pushd redis-${redis_ver} > /dev/null
  make -C src OPTIMIZATION="-O3 -fno-omit-frame-pointer" -j ${THREAD}
  if [ -f "src/redis-server" ]; then
    mkdir -p ${redis_install_dir}/{bin,etc,var}
    /bin/cp src/{redis-benchmark,redis-check-aof,redis-check-rdb,redis-cli,redis-sentinel,redis-server} ${redis_install_dir}/bin/
    /bin/cp redis.conf ${redis_install_dir}/etc/
    ln -sf ${redis_install_dir}/bin/* /usr/local/bin/
    sed -i 's@pidfile.*@pidfile /var/run/redis/redis.pid@' ${redis_install_dir}/etc/redis.conf
    sed -i "s@logfile.*@logfile ${redis_install_dir}/var/redis.log@" ${redis_install_dir}/etc/redis.conf
    sed -i "s@^dir.*@dir ${redis_install_dir}/var@" ${redis_install_dir}/etc/redis.conf
    sed -i 's@daemonize no@daemonize yes@' ${redis_install_dir}/etc/redis.conf
    sed -i "s@^# bind 127.0.0.1.*@bind 127.0.0.1 -::1@" ${redis_install_dir}/etc/redis.conf
    redis_maxmemory=`expr ${Mem:-1024} / 8`000000
    [ -z "`grep ^maxmemory ${redis_install_dir}/etc/redis.conf`" ] && sed -i "s@maxmemory <bytes>@maxmemory <bytes>\nmaxmemory ${redis_maxmemory}@" ${redis_install_dir}/etc/redis.conf
    # Disable any unbuilt loadmodule to prevent startup crash
    sed -i 's@^loadmodule @#loadmodule @g' ${redis_install_dir}/etc/redis.conf
    echo "${CSUCCESS}Redis-server installed successfully! ${CEND}"
    popd > /dev/null
    rm -rf redis-${redis_ver}
    id -u redis >/dev/null 2>&1
    [ $? -ne 0 ] && useradd -M -s /sbin/nologin redis
    chown -R redis:redis ${redis_install_dir}/{var,etc}

    /bin/cp ../init.d/redis-server.service /lib/systemd/system/
    sed -i "s@/usr/local/redis@${redis_install_dir}@g" /lib/systemd/system/redis-server.service
    systemctl daemon-reload 2>/dev/null || true
    systemctl enable redis-server 2>/dev/null || true
    #[ -z "`grep 'vm.overcommit_memory' /etc/sysctl.conf`" ] && echo 'vm.overcommit_memory = 1' >> /etc/sysctl.conf
    #sysctl -p
    if ! systemctl restart redis-server 2>/dev/null && ! systemctl start redis-server 2>/dev/null; then
      mkdir -p /var/run/redis
      chown -R redis:redis /var/run/redis
      LC_ALL=C su -s /bin/sh redis -c "${redis_install_dir}/bin/redis-server ${redis_install_dir}/etc/redis.conf"
    fi
    local redis_started=0
    for ((i=1; i<=5; i++)); do
      if ${redis_install_dir}/bin/redis-cli ping 2>/dev/null | grep -q 'PONG'; then
        redis_started=1
        break
      fi
      sleep 1
    done
    if [ ${redis_started} -eq 0 ]; then
      echo "${CFAILURE}Redis-server start failed! redis-cli ping did not return PONG. ${CEND}"
      systemctl status redis-server --no-pager
      kill -9 $$; exit 1;
    fi
  else
    rm -rf ${redis_install_dir}
    echo "${CFAILURE}Redis-server install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
    kill -9 $$; exit 1;
  fi
  popd > /dev/null
}

Install_pecl_redis() {
  if [ -e "${php_install_dir}/bin/phpize" ]; then
    pushd ${oneinstack_dir}/src > /dev/null
    phpExtensionDir=`${php_install_dir}/bin/php-config --extension-dir`
    if [ "$(${php_install_dir}/bin/php-config --version | awk -F. '{print $1}')" == '5' ]; then
      tar xzf redis-4.3.0.tgz
      pushd redis-4.3.0 > /dev/null
    elif [[ "$(${php_install_dir}/bin/php-config --version | awk -F. '{print $1$2}')" =~ ^7[0-1]$ ]]; then
      tar xzf redis-5.3.7.tgz
      pushd redis-5.3.7 > /dev/null
    else
      tar xzf redis-${pecl_redis_ver}.tgz
      pushd redis-${pecl_redis_ver} > /dev/null
    fi
    [ -f common.h ] && sed -i '/#include "backoff.h"/i #ifndef REDIS_NODISCARD\n#define REDIS_NODISCARD\n#endif' common.h
    redis_ext_opts=""
    [ -f "${phpExtensionDir}/igbinary.so" ] && redis_ext_opts="${redis_ext_opts} --enable-redis-igbinary"
    [ -f "${phpExtensionDir}/msgpack.so" ] && redis_ext_opts="${redis_ext_opts} --enable-redis-msgpack"
    if [ -f "${phpExtensionDir}/zstd.so" ]; then
      # phpredis zstd support links against the system libzstd (the zstd extension bundles its own copy)
      if [ ! -e "/usr/include/zstd.h" ]; then
        [ "${PM}" == 'yum' ] && yum -y install libzstd-devel
        [ "${PM}" == 'apt-get' ] && apt-get -y install libzstd-dev
      fi
      [ -e "/usr/include/zstd.h" ] && redis_ext_opts="${redis_ext_opts} --enable-redis-zstd"
    fi
    ${php_install_dir}/bin/phpize
    CFLAGS="-std=gnu99 -g -O2" ./configure --with-php-config=${php_install_dir}/bin/php-config ${redis_ext_opts}
    make -j ${THREAD} && make install
    popd > /dev/null
    if [ -f "${phpExtensionDir}/redis.so" ]; then
      rm -f "${php_install_dir}/etc/php.d/05-redis.ini"
      echo 'extension=redis.so' > "${php_install_dir}/etc/php.d/35-redis.ini"
      echo "${CSUCCESS}PHP Redis module installed successfully! ${CEND}"
      rm -rf redis-${pecl_redis_ver} redis-4.3.0 redis-5.3.7
    else
      echo "${CFAILURE}PHP Redis module install failed, Please contact the author! ${CEND}" && grep -Ew 'NAME|ID|ID_LIKE|VERSION_ID|PRETTY_NAME' /etc/os-release
    fi
    popd > /dev/null
  fi
}

Uninstall_pecl_redis() {
  if [ -e "${php_install_dir}/etc/php.d/05-redis.ini" ] || [ -e "${php_install_dir}/etc/php.d/35-redis.ini" ]; then
    rm -f "${php_install_dir}/etc/php.d/05-redis.ini" "${php_install_dir}/etc/php.d/35-redis.ini"
    echo; echo "${CMSG}PHP redis module uninstall completed${CEND}"
  else
    echo; echo "${CWARNING}PHP redis module does not exist! ${CEND}"
  fi
}
