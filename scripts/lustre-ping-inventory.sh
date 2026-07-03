#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

bastion="$(bastion_ip)"
echo "Connecting to ${REMOTE_USER}@${bastion}"
ssh_to_bastion '
  set -euo pipefail
  if command -v ansible >/dev/null 2>&1; then
    exec env ANSIBLE_HOST_KEY_CHECKING=False ansible all \
      -i '"${REMOTE_INVENTORY}"' \
      -m ping \
      --private-key '"${REMOTE_CLUSTER_KEY}"'
  fi
  if [[ -x /home/opc/ansible-venv/bin/python ]]; then
    exec env ANSIBLE_HOST_KEY_CHECKING=False /home/opc/ansible-venv/bin/python \
      -m ansible.cli.adhoc \
      all \
      -i '"${REMOTE_INVENTORY}"' \
      -m ping \
      --private-key '"${REMOTE_CLUSTER_KEY}"'
  fi
  echo "ansible is not available on the bastion" >&2
  exit 1
'
