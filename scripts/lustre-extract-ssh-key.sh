#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

write_generated_ssh_key() {
  local target="${SSH_KEY_FILE}"
  local target_dir tmp

  if [[ -e "${target}" && "${LUSTRE_FORCE:-}" != "1" ]]; then
    die "refusing to overwrite existing SSH key file: ${target}; set LUSTRE_FORCE=1 to replace it"
  fi

  target_dir="$(dirname -- "${target}")"
  mkdir -p -- "${target_dir}"
  tmp="$(mktemp "${target_dir}/.generated-key.XXXXXX")"
  chmod 600 "${tmp}"

  if ! terraform output -raw generated_ssh_private_key > "${tmp}"; then
    rm -f -- "${tmp}"
    die "could not read Terraform output 'generated_ssh_private_key'; has apply completed?"
  fi

  ssh-keygen -y -f "${tmp}" >/dev/null
  mv -f -- "${tmp}" "${target}"
  chmod 600 "${target}"
}

write_generated_ssh_key

echo "Wrote ${SSH_KEY_FILE}"
echo "Public key:"
ssh-keygen -y -f "${SSH_KEY_FILE}"
