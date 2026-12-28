#!/bin/bash

PHP_Extension_Loaded() {
  local modules
  modules=$("${php_install_dir}/bin/php" -m) || return 1
  grep -Fxiq -- "$1" <<< "${modules}"
}

PHP_Enable_Extension() {
  local module="$1" ini="${php_install_dir}/etc/php.d/$2.ini" tmp
  if [ -L "${ini}" ] || { [ -e "${ini}" ] && [ ! -f "${ini}" ]; }; then
    echo "Refusing to replace non-regular ${module} configuration: ${ini}" >&2
    return 1
  fi
  # Keep the previous file outside PHP's scan path until the CLI confirms loading.
  tmp=$(mktemp -d "${ini}.XXXXXX") || return 1
  if [ -f "${ini}" ] && ! ln "${ini}" "${tmp}/previous"; then
    rmdir "${tmp}"
    return 1
  fi
  if ! (echo "extension=${module}.so" > "${tmp}/new" && mv -f "${tmp}/new" "${ini}"); then
    rm -rf "${tmp}"
    return 1
  fi
  if ! PHP_Extension_Loaded "${module}"; then
    echo "PHP failed to load ${module} after enabling ${ini}" >&2
    if [ -f "${tmp}/previous" ]; then
      mv -f "${tmp}/previous" "${ini}" || return 1
    else
      rm -f "${ini}" || return 1
    fi
    rmdir "${tmp}"
    return 1
  fi
  rm -rf "${tmp}"
}
