#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

shell_quote() {
  printf '%q' "$1"
}

bastion="$(bastion_ip)"
ensure_generated_ssh_key

inventory_rows="$(ssh_to_bastion '
  set -euo pipefail
  awk '"'"'
    /^\[/ { next }
    /^[[:space:]]*$/ { next }
    {
      host=$1
      ip=""
      role=""
      for (i = 2; i <= NF; i++) {
        if ($i ~ /^ansible_host=/) {
          ip=$i
          sub(/^ansible_host=/, "", ip)
        }
        if ($i ~ /^role=/) {
          role=$i
          sub(/^role=/, "", role)
        }
      }
      if (ip != "" && role != "") {
        print host "\t" role "\t" ip
      }
    }
  '"'"' '"${REMOTE_INVENTORY}"'
')"

if [[ -z "${inventory_rows}" ]]; then
  die "no hosts with ansible_host found in ${REMOTE_INVENTORY} on bastion"
fi

key_q="$(shell_quote "${SSH_KEY_FILE}")"
remote_key_q="$(shell_quote "${REMOTE_CLUSTER_KEY}")"

declare -a management_ips=()
declare -a metadata_ips=()
declare -a storage_ips=()

while IFS=$'\t' read -r host role ip; do
  [[ -n "${host}" ]] || continue

  case "${role}" in
    management)
      management_ips+=("${ip}")
      ;;
    metadata)
      metadata_ips+=("${ip}")
      ;;
    storage)
      storage_ips+=("${ip}")
      ;;
  esac
done <<< "${inventory_rows}"

print_commands() {
  local label="$1"
  local number_mode="$2"
  shift 2

  local index=1
  local ip
  local suffix
  for ip in "$@"; do
    suffix="${label}"
    if [[ "${number_mode}" == "always" || ( "${number_mode}" == "multi" && "$#" -gt 1 ) ]]; then
      suffix="${label} ${index}"
    fi

    printf 'ssh -i %s %s@%s   # %s\n' "${remote_key_q}" "${REMOTE_USER}" "${ip}" "${suffix}"
    ((index++))
  done
}

echo "Access bastion:"
echo
echo "ssh -i ${key_q} ${REMOTE_USER}@${bastion}"
echo
echo "Then from bastion:"
echo

print_commands "MGS" "multi" "${management_ips[@]}"
print_commands "MDS" "multi" "${metadata_ips[@]}"
print_commands "OSS" "always" "${storage_ips[@]}"
