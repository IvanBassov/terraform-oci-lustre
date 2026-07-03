#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

require_tfvars
mkdir -p -- "$(dirname -- "${PLAN_FILE}")"

terraform_with_session plan \
  -var-file "${TFVARS}" \
  -out "${PLAN_FILE}"
