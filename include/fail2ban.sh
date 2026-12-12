#!/bin/bash
# Author:  yeho <lj2007331 AT gmail.com>
# BLOG:  https://linuxeye.com
#
# Notes: OneinStack for CentOS/RedHat 7+ Debian 9+ and Ubuntu 16+
#
# Project home page:
#       https://oneinstack.com
#       https://github.com/oneinstack/oneinstack

_fail2ban_resolve_bins() {
  local prefer_mode="${1:-auto}"
  fail2ban_server_bin=""
  fail2ban_client_bin=""

  if [ "${prefer_mode}" == "pkg" ]; then
    [ -x "/usr/bin/fail2ban-server" ] && fail2ban_server_bin="/usr/bin/fail2ban-server"
    [ -x "/usr/bin/fail2ban-client" ] && fail2ban_client_bin="/usr/bin/fail2ban-client"
  elif [ "${prefer_mode}" == "src" ]; then
    [ -x "/usr/local/bin/fail2ban-server" ] && fail2ban_server_bin="/usr/local/bin/fail2ban-server"
    [ -x "/usr/local/bin/fail2ban-client" ] && fail2ban_client_bin="/usr/local/bin/fail2ban-client"
  fi

  [ -z "${fail2ban_server_bin}" ] && fail2ban_server_bin=$(command -v fail2ban-server 2>/dev/null || true)
  [ -z "${fail2ban_server_bin}" ] && [ -x "/usr/local/bin/fail2ban-server" ] && fail2ban_server_bin="/usr/local/bin/fail2ban-server"
  [ -z "${fail2ban_server_bin}" ] && [ -x "/usr/bin/fail2ban-server" ] && fail2ban_server_bin="/usr/bin/fail2ban-server"

  [ -z "${fail2ban_client_bin}" ] && fail2ban_client_bin=$(command -v fail2ban-client 2>/dev/null || true)
  [ -z "${fail2ban_client_bin}" ] && [ -x "/usr/local/bin/fail2ban-client" ] && fail2ban_client_bin="/usr/local/bin/fail2ban-client"
  [ -z "${fail2ban_client_bin}" ] && [ -x "/usr/bin/fail2ban-client" ] && fail2ban_client_bin="/usr/bin/fail2ban-client"
}

_fail2ban_detect_python() {
  local server_bin="$1"
  local shebang py_bin
  shebang=$(head -n 1 "${server_bin}" 2>/dev/null | sed -n 's/^#![[:space:]]*//p')
  py_bin=$(echo "${shebang}" | awk '{print $1}')
  if [ "${py_bin}" == "/usr/bin/env" ]; then
    py_bin=$(echo "${shebang}" | awk '{print $2}')
  fi
  if [ -z "${py_bin}" ]; then
    py_bin=$(command -v python3 2>/dev/null || command -v python 2>/dev/null || echo "python3")
  fi
  echo "${py_bin}"
}

_fail2ban_verify_runtime() {
  local server_bin="$1"
  local py_bin
  [ -n "${server_bin}" ] && [ -x "${server_bin}" ] && [ -d "/etc/fail2ban" ] || return 1
  py_bin=$(_fail2ban_detect_python "${server_bin}")
  "${py_bin}" -c 'import fail2ban.server.asyncserver' >/dev/null 2>&1
}

_fail2ban_ensure_epel() {
  [ "${Platform}" == "fedora" ] && return 0
  if ! grep -qw epel /etc/yum.repos.d/*.repo 2>/dev/null; then
    yum -y install epel-release >/dev/null 2>&1 || true
  fi
  if [ -e /etc/yum.repos.d/epel.repo ]; then
    local epel_switch=0
    if [ "${OUTIP_STATE}" == "China" ]; then
      epel_switch=1
    elif ! curl --connect-timeout 3 -m 5 -sI https://mirrors.fedoraproject.org >/dev/null 2>&1; then
      epel_switch=1
    fi
    if [ "${epel_switch}" -eq 1 ]; then
      sed -e 's|^metalink=|#metalink=|g' \
          -e 's|^#baseurl=https\?://[^/]*/pub/epel/|baseurl=https://mirrors.aliyun.com/epel/|g' \
          -i /etc/yum.repos.d/epel*.repo 2>/dev/null || true
    fi
  fi
}

_fail2ban_install_pkg() {
  local pkg
  if [ "${PM}" == 'apt-get' ]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get -y update
    # Pre-install Python runtime bindings so postinst and Python 3.12+ work cleanly
    for pkg in python3-systemd python3-pyasyncore python3-pyasynchat; do
      apt-get -y install "${pkg}" >/dev/null 2>&1 || true
    done
    if ! apt-get -y install fail2ban; then
      return 1
    fi
  elif [ "${PM}" == 'yum' ]; then
    _fail2ban_ensure_epel
    yum -y install python3-systemd >/dev/null 2>&1 || true
    if ! yum -y install fail2ban; then
      return 1
    fi
  else
    return 1
  fi

  _fail2ban_resolve_bins "pkg"
  if _fail2ban_verify_runtime "${fail2ban_server_bin}"; then
    return 0
  fi

  echo "${CWARNING}Distribution fail2ban package is incomplete or incompatible with current Python; falling back to source build...${CEND}"
  if [ "${PM}" == 'apt-get' ]; then
    DEBIAN_FRONTEND=noninteractive apt-get -y purge fail2ban >/dev/null 2>&1 || true
  elif [ "${PM}" == 'yum' ]; then
    yum -y remove 'fail2ban*' >/dev/null 2>&1 || true
  fi
  return 1
}

_fail2ban_install_src() {
  local py_cmd=""
  if command -v python3 >/dev/null 2>&1 && python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 5) else 1)' >/dev/null 2>&1; then
    py_cmd="python3"
  else
    if [ "${PM}" == 'apt-get' ]; then
      DEBIAN_FRONTEND=noninteractive apt-get -y install python3 >/dev/null 2>&1 || true
    elif [ "${PM}" == 'yum' ]; then
      yum -y install python3 >/dev/null 2>&1 || true
    fi
    if command -v python3 >/dev/null 2>&1 && python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 5) else 1)' >/dev/null 2>&1; then
      py_cmd="python3"
    fi
  fi

  if [ -z "${py_cmd}" ]; then
    echo "${CFAILURE}Python >= 3.5 is required to build fail2ban ${fail2ban_ver} from source! ${CEND}"
    return 1
  fi

  # Ensure setuptools (required on Python 3.12+ where distutils was removed) and optional systemd bindings
  if ! "${py_cmd}" -c 'import setuptools' >/dev/null 2>&1; then
    if [ "${PM}" == 'apt-get' ]; then
      DEBIAN_FRONTEND=noninteractive apt-get -y install python3-setuptools
    elif [ "${PM}" == 'yum' ]; then
      yum -y install python3-setuptools
    fi
  fi
  if ! "${py_cmd}" -c 'import setuptools' >/dev/null 2>&1; then
    echo "${CFAILURE}python3-setuptools is required to build fail2ban ${fail2ban_ver} from source! ${CEND}"
    return 1
  fi

  if [ "${PM}" == 'apt-get' ]; then
    DEBIAN_FRONTEND=noninteractive apt-get -y install python3-systemd >/dev/null 2>&1 || true
    command -v curl >/dev/null 2>&1 || DEBIAN_FRONTEND=noninteractive apt-get -y install curl >/dev/null 2>&1 || true
  elif [ "${PM}" == 'yum' ]; then
    yum -y install python3-systemd >/dev/null 2>&1 || true
    command -v curl >/dev/null 2>&1 || yum -y install curl >/dev/null 2>&1 || true
  fi

  [ ! -d "${oneinstack_dir}/src" ] && mkdir -p "${oneinstack_dir}/src"
  pushd "${oneinstack_dir}/src" > /dev/null
  src_url=${mirror_link}/oneinstack/src/fail2ban-${fail2ban_ver}.tar.gz && Download_src no_kill
  if [ ! -s "fail2ban-${fail2ban_ver}.tar.gz" ]; then
    popd > /dev/null
    return 1
  fi

  rm -rf "fail2ban-${fail2ban_ver}"
  if ! tar xzf "fail2ban-${fail2ban_ver}.tar.gz"; then
    popd > /dev/null
    return 1
  fi

  pushd "fail2ban-${fail2ban_ver}" > /dev/null
  if ! "${py_cmd}" setup.py install; then
    popd > /dev/null
    rm -rf "fail2ban-${fail2ban_ver}"
    popd > /dev/null
    return 1
  fi

  _fail2ban_resolve_bins "src"
  local unit_dir="/lib/systemd/system"
  [ ! -d "${unit_dir}" ] && [ -d "/usr/lib/systemd/system" ] && unit_dir="/usr/lib/systemd/system"
  mkdir -p "${unit_dir}"
  if [ -f "build/fail2ban.service" ]; then
    /bin/cp build/fail2ban.service "${unit_dir}/fail2ban.service"
  elif [ -f "files/fail2ban.service.in" ] && [ -n "${fail2ban_server_bin}" ]; then
    sed "s|@BINDIR@|$(dirname "${fail2ban_server_bin}")|g" files/fail2ban.service.in > "${unit_dir}/fail2ban.service"
  fi
  popd > /dev/null
  rm -rf "fail2ban-${fail2ban_ver}"
  popd > /dev/null

  _fail2ban_verify_runtime "${fail2ban_server_bin}"
}

Install_fail2ban() {
  local install_mode=""
  local now_ssh_port f2b_python has_py_systemd ssh_log_file f2b_backend f2b_banaction f2b_action f2b_ok

  if _fail2ban_install_pkg; then
    install_mode="pkg"
  elif _fail2ban_install_src; then
    install_mode="src"
  else
    echo; echo "${CFAILURE}fail2ban install failed, Please try again! ${CEND}"
    return 1
  fi

  _fail2ban_resolve_bins "${install_mode}"
  if [ -z "${fail2ban_server_bin}" ] || [ ! -x "${fail2ban_server_bin}" ] || [ ! -d "/etc/fail2ban" ]; then
    echo; echo "${CFAILURE}fail2ban install failed, Please try again! ${CEND}"
    return 1
  fi

  now_ssh_port=$(grep -hE '^[[:space:]]*Port[[:space:]]+[0-9]+' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | awk '{print $2}' | head -n 1)
  [ -z "${now_ssh_port}" ] && now_ssh_port=22

  f2b_python=$(_fail2ban_detect_python "${fail2ban_server_bin}")
  has_py_systemd=0
  if [ -d "/run/systemd/system" ] && "${f2b_python}" -c 'import systemd.journal' >/dev/null 2>&1; then
    has_py_systemd=1
  fi

  if [ "${PM}" == 'yum' ]; then
    ssh_log_file="/var/log/secure"
    if systemctl is-active --quiet firewalld 2>/dev/null; then
      if [ -f "/etc/fail2ban/action.d/firewallcmd-rich-rules.conf" ]; then
        f2b_banaction="firewallcmd-rich-rules"
      else
        command -v ipset >/dev/null 2>&1 || yum -y install ipset >/dev/null 2>&1 || true
        f2b_banaction="firewallcmd-ipset"
      fi
    elif command -v nft >/dev/null 2>&1 && [ -f "/etc/fail2ban/action.d/nftables-multiport.conf" ]; then
      f2b_banaction="nftables-multiport"
    elif command -v nft >/dev/null 2>&1 && [ -f "/etc/fail2ban/action.d/nftables.conf" ]; then
      f2b_banaction="nftables"
    elif command -v iptables >/dev/null 2>&1; then
      f2b_banaction="iptables-multiport"
    else
      f2b_banaction="firewallcmd-ipset"
    fi
  elif [ "${PM}" == 'apt-get' ]; then
    ssh_log_file="/var/log/auth.log"
    if ! command -v ufw >/dev/null 2>&1; then
      DEBIAN_FRONTEND=noninteractive apt-get -y install ufw >/dev/null 2>&1 || true
    fi
    if command -v ufw >/dev/null 2>&1; then
      if ufw status 2>/dev/null | grep -wq inactive; then
        ufw default allow incoming
        ufw --force enable
      fi
    fi
    if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -wq active; then
      f2b_banaction="ufw"
    elif command -v nft >/dev/null 2>&1 && [ -f "/etc/fail2ban/action.d/nftables-multiport.conf" ]; then
      f2b_banaction="nftables-multiport"
    elif command -v nft >/dev/null 2>&1 && [ -f "/etc/fail2ban/action.d/nftables.conf" ]; then
      f2b_banaction="nftables"
    else
      f2b_banaction="iptables-multiport"
    fi
  fi

  if [ -f "${ssh_log_file}" ]; then
    f2b_backend="auto"
  elif [ "${has_py_systemd}" -eq 1 ]; then
    f2b_backend="systemd"
  else
    # Neither traditional auth log nor python3-systemd exists; try enabling rsyslog
    if [ "${PM}" == 'apt-get' ]; then
      DEBIAN_FRONTEND=noninteractive apt-get -y install rsyslog >/dev/null 2>&1 || true
    elif [ "${PM}" == 'yum' ]; then
      yum -y install rsyslog >/dev/null 2>&1 || true
    fi
    systemctl enable --now rsyslog >/dev/null 2>&1 || true
    logger -p authpriv.info "fail2ban init" >/dev/null 2>&1 || true
    sleep 1
    f2b_backend="auto"
  fi

  if [ -x "/usr/sbin/sendmail" ] && command -v whois >/dev/null 2>&1; then
    f2b_action='%(action_mwl)s'
  else
    f2b_action='%(action_)s'
  fi

  if [ "${f2b_backend}" == "systemd" ]; then
    cat > /etc/fail2ban/jail.local << EOF
[DEFAULT]
ignoreip = 127.0.0.1/8
bantime  = 86400
findtime = 600
maxretry = 5
backend = systemd
banaction = ${f2b_banaction}
action = ${f2b_action}

[sshd]
enabled = true
filter  = sshd
port    = ${now_ssh_port}
backend = systemd
action = ${f2b_action}
bantime  = 86400
findtime = 600
maxretry = 5
EOF
  else
    cat > /etc/fail2ban/jail.local << EOF
[DEFAULT]
ignoreip = 127.0.0.1/8
bantime  = 86400
findtime = 600
maxretry = 5
backend = auto
banaction = ${f2b_banaction}
action = ${f2b_action}

[sshd]
enabled = true
filter  = sshd
port    = ${now_ssh_port}
backend = auto
action = ${f2b_action}
logpath = ${ssh_log_file}
bantime  = 86400
findtime = 600
maxretry = 5
EOF
  fi

  cat > /etc/logrotate.d/fail2ban << EOF
/var/log/fail2ban.log {
    missingok
    notifempty
    postrotate
      ${fail2ban_client_bin:-/usr/bin/fail2ban-client} flushlogs >/dev/null || true
    endscript
}
EOF

  f2b_ok=0
  if [ -d "/run/systemd/system" ] && command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl enable fail2ban >/dev/null 2>&1 || true
    systemctl stop fail2ban >/dev/null 2>&1 || true
    [ -n "${fail2ban_client_bin}" ] && "${fail2ban_client_bin}" stop >/dev/null 2>&1 || true
    systemctl start fail2ban
    for _i in 1 2 3 4 5; do
      if systemctl is-active --quiet fail2ban && [ -n "${fail2ban_client_bin}" ] && "${fail2ban_client_bin}" ping >/dev/null 2>&1; then
        f2b_ok=1
        break
      fi
      sleep 1
    done
    if [ "${f2b_ok}" -ne 1 ]; then
      systemctl status fail2ban --no-pager -l 2>&1 | tail -n 20 || true
    fi
  elif [ -n "${fail2ban_client_bin}" ] && { "${fail2ban_client_bin}" -t >/dev/null 2>&1 || "${fail2ban_server_bin}" --version >/dev/null 2>&1; }; then
    f2b_ok=1
  fi

  if [ "${f2b_ok}" -eq 1 ]; then
    echo; echo "${CSUCCESS}fail2ban installed successfully! ${CEND}"
  else
    echo; echo "${CFAILURE}fail2ban install failed, Please try again! ${CEND}"
    return 1
  fi
}

Uninstall_fail2ban() {
  systemctl stop fail2ban >/dev/null 2>&1 || true
  systemctl disable fail2ban >/dev/null 2>&1 || true
  if [ "${PM}" == 'apt-get' ] && dpkg-query -W -f='${Status}\n' fail2ban 2>/dev/null | grep -q 'installed'; then
    DEBIAN_FRONTEND=noninteractive apt-get -y purge fail2ban >/dev/null 2>&1 || true
  elif [ "${PM}" == 'yum' ] && { rpm -q fail2ban-server >/dev/null 2>&1 || rpm -q fail2ban >/dev/null 2>&1; }; then
    yum -y remove 'fail2ban*' >/dev/null 2>&1 || true
  else
    rm -rf /usr/bin/fail2ban*
  fi
  rm -rf /usr/local/bin/fail2ban* /etc/init.d/fail2ban /etc/fail2ban /etc/logrotate.d/fail2ban /var/log/fail2ban.* /var/run/fail2ban /lib/systemd/system/fail2ban.service /lib/systemd/system/fail2ban.socket /usr/lib/systemd/system/fail2ban.service /usr/lib/systemd/system/fail2ban.socket
  systemctl daemon-reload >/dev/null 2>&1 || true
  echo; echo "${CMSG}fail2ban uninstall completed${CEND}";
}
