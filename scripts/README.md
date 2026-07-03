# Lustre Terraform Helpers

These scripts wrap the current Terraform deployment workflow from the repository
root. They are intentionally thin wrappers around Terraform, OCI session-token
authentication, and bastion-side Ansible checks.

Defaults:

```text
tfvars:      local/lod-4vm-dedicated-mgs-mds-oss.tfvars
plan:        local/lod-4vm-dedicated-mgs-mds-oss.tfplan
SSH key:     local/oci-lustre-generated-key.pem
known hosts: local/known_hosts
bastion IP:  LUSTRE_BASTION_IP or local/oci-lustre-bastion-ip
```

Override defaults with environment variables:

```bash
LUSTRE_TFVARS=local/my-profile.tfvars \
LUSTRE_TFPLAN=local/my-profile.tfplan \
scripts/lustre-plan.sh
```

Team members without local Terraform state can still use the bastion-side
inventory helpers if they know the bastion public IP and have a usable SSH
private key:

```bash
LUSTRE_BASTION_IP=203.0.113.10 \
LUSTRE_SSH_KEY=/path/to/oci-lustre-generated-key.pem \
scripts/lustre-list-inventory.sh

LUSTRE_BASTION_IP=203.0.113.10 \
LUSTRE_SSH_KEY=/path/to/oci-lustre-generated-key.pem \
scripts/lustre-ping-inventory.sh
```

They can also save the bastion IP once:

```bash
mkdir -p local
printf '%s\n' 203.0.113.10 > local/oci-lustre-bastion-ip
scripts/lustre-ping-inventory.sh
```

The inventory and ping helpers do not extract Terraform key material. Run
`scripts/lustre-extract-ssh-key.sh` once after apply, or set `LUSTRE_SSH_KEY`
to an existing private key file.

They also do not read Terraform output for the bastion IP. Run
`scripts/lustre-extract-bastion-ip.sh` once after apply, or set
`LUSTRE_BASTION_IP`.

## Commands

Create a saved plan:

```bash
scripts/lustre-plan.sh
```

Apply the saved plan:

```bash
scripts/lustre-apply.sh
```

Apply interactively from the tfvars file:

```bash
scripts/lustre-apply-interactively.sh
```

Destroy the deployment:

```bash
scripts/lustre-destroy.sh
```

Extract the Terraform-generated SSH private key:

```bash
scripts/lustre-extract-ssh-key.sh
```

This refuses to overwrite an existing key file. To replace it after a
destroy/recreate cycle, run:

```bash
LUSTRE_FORCE=1 scripts/lustre-extract-ssh-key.sh
```

Cache the Terraform-generated bastion public IP:

```bash
scripts/lustre-extract-bastion-ip.sh
```

This writes `local/oci-lustre-bastion-ip` and refuses to overwrite an existing
file. When refusing, it prints both the existing cached IP and the current
Terraform output it would write. If Terraform output is unavailable, it still
prints the existing cached IP when present. To replace it after a
destroy/recreate cycle, run:

```bash
LUSTRE_FORCE=1 scripts/lustre-extract-bastion-ip.sh
```

Override the path with `LUSTRE_BASTION_IP_FILE`.

List the generated Ansible inventory from the bastion:

```bash
scripts/lustre-list-inventory.sh
```

Show SSH commands for the bastion and private hosts:

```bash
scripts/lustre-show-ssh-commands.sh
```

Ping all inventory hosts through Ansible on the bastion:

```bash
scripts/lustre-ping-inventory.sh
```

The inventory and ping scripts support both OL9.7's system `ansible-core` and
the `/home/opc/ansible-venv` fallback used on images without system Ansible.
