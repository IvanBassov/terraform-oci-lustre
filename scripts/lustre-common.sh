#!/usr/bin/env bash

if [[ -z "${BASH_VERSION:-}" ]]; then
  echo "These helpers require bash." >&2
  exit 2
fi

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"

DEFAULT_TFVARS="local/lod-4vm-dedicated-mgs-mds-oss.tfvars"
DEFAULT_PLAN="local/lod-4vm-dedicated-mgs-mds-oss.tfplan"
DEFAULT_KEY="local/oci-lustre-generated-key.pem"
DEFAULT_KNOWN_HOSTS="local/known_hosts"
DEFAULT_BASTION_IP_FILE="local/oci-lustre-bastion-ip"

TFVARS="${LUSTRE_TFVARS:-${DEFAULT_TFVARS}}"
PLAN_FILE="${LUSTRE_TFPLAN:-${DEFAULT_PLAN}}"
SSH_KEY_FILE="${LUSTRE_SSH_KEY:-${DEFAULT_KEY}}"
KNOWN_HOSTS_FILE="${LUSTRE_KNOWN_HOSTS:-${DEFAULT_KNOWN_HOSTS}}"
bastion_ip_file="${LUSTRE_BASTION_IP_FILE:-${DEFAULT_BASTION_IP_FILE}}"
configured_bastion_ip="${LUSTRE_BASTION_IP:-}"
REMOTE_INVENTORY="${LUSTRE_REMOTE_INVENTORY:-/home/opc/playbooks/inventory}"
REMOTE_CLUSTER_KEY="${LUSTRE_REMOTE_CLUSTER_KEY:-/home/opc/id_rsa}"
REMOTE_USER="${LUSTRE_REMOTE_USER:-opc}"
TERRAFORM_SESSION="${REPO_ROOT}/scripts/terraform-oci-session"

cd "${REPO_ROOT}"

die() {
  echo "error: $*" >&2
  exit 1
}

require_file() {
  local path="$1"
  [[ -f "${path}" ]] || die "missing required file: ${path}"
}

terraform_with_session() {
  require_file "${TERRAFORM_SESSION}"
  "${TERRAFORM_SESSION}" "$@"
}

require_tfvars() {
  require_file "${TFVARS}"
}

bastion_ip() {
  local ip

  if [[ -n "${configured_bastion_ip}" ]]; then
    printf '%s\n' "${configured_bastion_ip}"
    return
  fi

  if [[ -s "${bastion_ip_file}" ]] && IFS= read -r ip < "${bastion_ip_file}" && [[ -n "${ip}" ]]; then
    printf '%s\n' "${ip}"
    return
  fi

  die "missing bastion IP; set LUSTRE_BASTION_IP or run scripts/lustre-extract-bastion-ip.sh to create ${bastion_ip_file}"
}

ensure_generated_ssh_key() {
  if [[ ! -s "${SSH_KEY_FILE}" ]]; then
    die "missing SSH key file: ${SSH_KEY_FILE}; run scripts/lustre-extract-ssh-key.sh or set LUSTRE_SSH_KEY"
  fi
}

ssh_to_bastion() {
  local target_host

  ensure_generated_ssh_key
  mkdir -p -- "$(dirname -- "${KNOWN_HOSTS_FILE}")"
  target_host="$(bastion_ip)"

  ssh \
    -F /dev/null \
    -i "${SSH_KEY_FILE}" \
    -o BatchMode=yes \
    -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="${KNOWN_HOSTS_FILE}" \
    "${REMOTE_USER}@${target_host}" \
    "$@"
}
