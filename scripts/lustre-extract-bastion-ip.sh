#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

write_bastion_ip() {
  local target="${bastion_ip_file}"
  local target_dir tmp ip

  print_existing_bastion_ip() {
    local existing_ip

    if [[ -s "${target}" ]] && IFS= read -r existing_ip < "${target}" && [[ -n "${existing_ip}" ]]; then
      echo "Existing ${target}: ${existing_ip}" >&2
    fi
  }

  if ! ip="$(terraform output -raw bastion 2>/dev/null)" || [[ -z "${ip}" ]]; then
    print_existing_bastion_ip
    die "could not read Terraform output 'bastion'; has apply completed?"
  fi

  if [[ -e "${target}" && "${LUSTRE_FORCE:-}" != "1" ]]; then
    print_existing_bastion_ip
    echo "Extracted Terraform bastion IP: ${ip}" >&2
    die "refusing to overwrite existing bastion IP file: ${target}; set LUSTRE_FORCE=1 to replace it"
  fi

  target_dir="$(dirname -- "${target}")"
  mkdir -p -- "${target_dir}"
  tmp="$(mktemp "${target_dir}/.bastion-ip.XXXXXX")"

  printf '%s\n' "${ip}" > "${tmp}"
  mv -f -- "${tmp}" "${target}"
}

write_bastion_ip

echo "Wrote ${bastion_ip_file}: $(< "${bastion_ip_file}")"
