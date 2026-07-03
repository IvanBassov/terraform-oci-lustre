#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

bastion="$(bastion_ip)"
echo "Connecting to ${REMOTE_USER}@${bastion}"
ssh_to_bastion '
  set -euo pipefail
  if command -v ansible-inventory >/dev/null 2>&1; then
    exec ansible-inventory -i '"${REMOTE_INVENTORY}"' --list
  fi
  if [[ -x /home/opc/ansible-venv/bin/python ]]; then
    exec /home/opc/ansible-venv/bin/python -m ansible.cli.inventory -i '"${REMOTE_INVENTORY}"' --list
  fi
  echo "ansible-inventory is not available on the bastion" >&2
  exit 1
'
