#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=lustre-common.sh
source "${SCRIPT_DIR}/lustre-common.sh"

require_tfvars

terraform_with_session destroy \
  -var-file "${TFVARS}"
