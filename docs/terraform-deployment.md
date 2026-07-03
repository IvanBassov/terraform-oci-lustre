# Terraform Deployment Guide

This guide describes how to deploy this `terraform-oci-lustre` Terraform stack from a local workstation using the Terraform CLI and an OCI session-token profile.

Marketplace reference: search Oracle Cloud Marketplace for the Lustre filesystem listing.

## Repository Layout

Important directories and files:

```text
examples/tfvars/
  Shared Terraform variable profiles that can be committed.

local/
  Ignored local working files. Put personal or generated deployment files here.

scripts/terraform-oci-session
  Terraform wrapper that confirms OCI session parameters, refreshes the OCI
  session if needed, then forwards arguments to Terraform.

.terraform/
  Ignored Terraform provider/plugin cache created by terraform init.

terraform.tfstate
  Ignored Terraform local state created after apply. Do not commit it.
```

Use `examples/tfvars/` for shared, reviewable profiles. Use `local/` for files that are specific to your local run, such as edited tfvars files and saved plan files.

## Install Terraform

Use the official HashiCorp install instructions for your platform:

https://developer.hashicorp.com/terraform/install

For Oracle Linux, RHEL, or compatible systems, the current package-manager flow is:

```bash
sudo yum install -y yum-utils
sudo yum-config-manager --add-repo https://rpm.releases.hashicorp.com/RHEL/hashicorp.repo
sudo yum -y install terraform
terraform -version
```

## Clone And Initialize

Clone the repository and enter the Terraform root:

```bash
git clone https://github.com/oracle-devrel/terraform-oci-lustre.git
cd terraform-oci-lustre
```

If you are using an internal fork or branch, clone that instead.

Run `terraform init` once per working copy after cloning:

```bash
terraform init
```

`terraform init` downloads provider plugins into `.terraform/`. The lock file can pin provider versions, but each new clone still needs `terraform init` to install the plugins locally.

If you see an error like this:

```text
Error: Missing required provider

This configuration requires provider registry.terraform.io/hashicorp/null,
but that provider isn't available.
```

run:

```bash
terraform init
```

Then validate the configuration:

```bash
terraform validate
```

Optional formatting check:

```bash
terraform fmt -check
```

When editing Terraform source files, run `terraform fmt` before committing.

## OCI Session Authentication

This repo supports OCI session-token authentication through the OCI provider settings in the tfvars profile:

```hcl
oci_auth                = "SecurityToken"
oci_config_file_profile = "DEFAULT"
```

The profile name and region must match the OCI session you authenticate.

### Wrapper Script

The recommended workflow is to run Terraform through:

```bash
scripts/terraform-oci-session
```

The wrapper prints the OCI session parameters before doing anything:

```text
Terraform will use OCI session parameters:
  region:       eu-frankfurt-1
  profile-name: DEFAULT
  tenancy-name: <unset>
```

It then asks for confirmation. After confirmation, it validates the local session token and runs `oci session authenticate` if the token is missing or expired.

Use environment variables to target a different OCI session:

```bash
OCI_REGION=eu-frankfurt-1 \
OCI_SESSION_PROFILE=DEFAULT \
OCI_TENANCY_NAME=<tenancy-name> \
scripts/terraform-oci-session plan ...
```

### Direct OCI CLI Authentication

You can also authenticate directly, then run plain `terraform` commands:

```bash
oci session authenticate \
  --region eu-frankfurt-1 \
  --profile-name DEFAULT \
  --tenancy-name <tenancy-name>
```

To validate local token expiry only:

```bash
oci session validate --region eu-frankfurt-1 --profile DEFAULT --local
```

To test actual OCI API access after copying the profile into `local/`, use the
tenancy OCID from that tfvars file:

```bash
TENANCY_OCID=$(awk -F'"' '/^tenancy_ocid[[:space:]]*=/{print $2}' local/lod-4vm-dedicated-mgs-mds-oss.tfvars)

oci iam region-subscription list \
  --auth security_token \
  --profile DEFAULT \
  --tenancy-id "$TENANCY_OCID"
```

If direct API access works, Terraform can use the same session profile.

## Deployment Profiles

The shared profile for the 4 Lustre VM topology is:

```text
examples/tfvars/lod-4vm-dedicated-mgs-mds-oss.tfvars.example
```

The recommended pattern is to copy a shared profile to `local/` and edit the local copy:

```bash
mkdir -p local
cp examples/tfvars/lod-4vm-dedicated-mgs-mds-oss.tfvars.example \
   local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

Keep real working files under `local/`. The directory is ignored by git.

Common values to change in a local tfvars file:

- fleet, region, compartment, and availability domain
- OCI auth profile
- custom image OCIDs
- `run_lustre_install`
- node counts
- disk counts and disk sizes
- compute shapes
- new VCN vs existing VCN
- subnet IDs when using an existing VCN

For ordinary deployment variations, only change the tfvars profile. Root `.tf` files should change only when the module lacks the behavior you need, such as:

- co-locating MGS and MDS on the same VM
- removing the Terraform-created bastion
- using existing fleet bastions as the deployment runner
- changing provisioning or Ansible behavior
- adding a new module variable

### Current OL9.7 Smoke-Test Profile

The current local workflow is an infrastructure and base-provisioning
smoke test on OL9.7. It intentionally skips Lustre package installation:

```hcl
run_lustre_install = false
```

With this setting, Terraform still creates networking, block volumes, compute
instances, the bastion, generated SSH keys, inventory, and the base Ansible
setup. It does not install Lustre packages or create a working Lustre
filesystem.

The example profile uses latest-image discovery by default. To pin an exact
platform image or use a custom image, set these values in your local tfvars file:

```hcl
instance_os      = "Oracle Linux"
linux_os_version = "9"

custom_server_image_ocid = "replaceMe"
custom_client_image_ocid = "replaceMe"
```

OCI labels this platform image with `operating-system-version = "9"` even
though the display name is `Oracle-Linux-9.7-2026.06.15-0`. Pinning an image OCID can keep this path close to a future custom-image flow:
when a custom OL9.7 + RHCK 6.12 + Lustre development image exists, replace only
the two custom image values in your local tfvars file.

Do not set `run_lustre_install = true` on the current OL9.7 smoke-test image.
The checked-in Lustre install templates still target Whamcloud EL9.4 RPMs, not
the future OL9.7/RHCK 6.12/Lustre development stack.

## Current 4 VM Lustre Topology

The `lod-4vm-dedicated-mgs-mds-oss` profile describes 4 Lustre server VMs:

```text
VM1: MGS, 1 MGT volume
VM2: MDS, 1 MDT volume
VM3: OSS, 1 OST volume
VM4: OSS, 1 OST volume
```

The current Terraform module also creates 1 bastion VM by default. That means the plan creates 5 compute instances total: 4 Lustre nodes plus 1 Terraform-created bastion.

The bastion is part of this module's deployment model. It is used to copy playbooks, write inventory, hold generated SSH keys, run `configure.sh`, and run Ansible. Existing fleet bastions are not a drop-in replacement without additional Terraform and provisioning changes.

If the requirement is exactly 4 VMs total, do not apply the current plan. The module needs a separate "external bastion" or "no bastion" design first.

## Plan

A plan computes what Terraform would create, change, or delete. It does not create resources.

For the common workflow, the repo includes helper scripts under
`scripts/`. They default to:

```text
tfvars:      local/lod-4vm-dedicated-mgs-mds-oss.tfvars
plan:        local/lod-4vm-dedicated-mgs-mds-oss.tfplan
SSH key:     local/oci-lustre-generated-key.pem
known hosts: local/known_hosts
bastion IP:  LUSTRE_BASTION_IP or local/oci-lustre-bastion-ip
```

Override those defaults with `LUSTRE_TFVARS`, `LUSTRE_TFPLAN`,
`LUSTRE_SSH_KEY`, `LUSTRE_KNOWN_HOSTS`, `LUSTRE_BASTION_IP`, and
`LUSTRE_BASTION_IP_FILE` when needed.

Team members without local Terraform state can use the bastion-side helpers if
they know the bastion public IP and have the generated SSH private key:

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

The bastion-side helpers do not extract Terraform key material automatically.
Run `scripts/lustre-extract-ssh-key.sh` once after apply, or set
`LUSTRE_SSH_KEY` to an existing private key file.

They also do not read Terraform output for the bastion IP. Run
`scripts/lustre-extract-bastion-ip.sh` once after apply, or set
`LUSTRE_BASTION_IP`.

Run a plan and save it under `local/`:

```bash
scripts/terraform-oci-session plan \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars \
  -out local/lod-4vm-dedicated-mgs-mds-oss.tfplan
```

Equivalent helper:

```bash
scripts/lustre-plan.sh
```

If you already authenticated directly with the OCI CLI, you can run plain Terraform:

```bash
terraform plan \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars \
  -out local/lod-4vm-dedicated-mgs-mds-oss.tfplan
```

Review the plan output carefully. For the current 4 Lustre VM profile, expect output shaped like:

```text
Plan: 36 to add, 0 to change, 0 to destroy.
```

That includes compute instances, block volumes, volume attachments, VNIC attachments, networking resources, tags, generated SSH key material, and provisioning resources.

Saved plan files can become stale. Keep them under `local/`; root-level
`.tfplan` files are intentionally visible in `git status` so accidental plans
can be noticed and moved or deleted. Regenerate the plan after any change to:

- Terraform source files
- tfvars files
- provider configuration
- intended target fleet, compartment, image, or topology

## Apply

Apply creates the resources described by the saved plan:

```bash
scripts/terraform-oci-session apply local/lod-4vm-dedicated-mgs-mds-oss.tfplan
```

Or, after direct OCI CLI authentication:

```bash
terraform apply local/lod-4vm-dedicated-mgs-mds-oss.tfplan
```

Equivalent helper:

```bash
scripts/lustre-apply.sh
```

When you pass a saved plan file, Terraform applies exactly that plan. It does not recalculate the plan and does not ask for another approval. Do not run apply unless you are ready to create the resources.

You can also run apply directly from a var-file:

```bash
scripts/terraform-oci-session apply \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

Direct `apply -var-file ...` computes an in-memory plan, asks for approval, and
applies it. It does not create a saved `.tfplan` file.

Equivalent helper:

```bash
scripts/lustre-apply-interactively.sh
```

Expected duration is usually 30 to 90 minutes. A run can take longer if OCI provisioning, SSH readiness, package install, iSCSI attachment, or Ansible provisioning is slow.

## After Apply

After a successful apply, inspect outputs:

```bash
terraform output
```

Extract the generated SSH private key locally:

```bash
scripts/lustre-extract-ssh-key.sh
```

Regenerate this file after any destroy/recreate cycle. The key is generated by
Terraform and changes when `tls_private_key.ssh` is recreated.

The helper refuses to overwrite an existing key file. To replace it after a
destroy/recreate cycle:

```bash
LUSTRE_FORCE=1 scripts/lustre-extract-ssh-key.sh
```

Cache the bastion public IP locally:

```bash
scripts/lustre-extract-bastion-ip.sh
```

This writes `local/oci-lustre-bastion-ip`. It is not secret, but it can become
stale after a destroy/recreate cycle, so rerun the script after recreating the
cluster. The helper refuses to overwrite an existing file and prints the
existing cached IP plus the current Terraform output it would write; set
`LUSTRE_FORCE=1` to replace it. If Terraform output is unavailable, it still
prints the existing cached IP when present.

Print SSH guidance:

```bash
terraform output SSH-login
```

The default profile has `client_node_count = 0`, so it does not create a dedicated Lustre client VM. To mount and test the filesystem from a client, use a host with:

- network reachability to the filesystem subnet
- Lustre client packages and kernel modules installed
- an SSH or access path appropriate for the deployment

For the current OL9.7 smoke-test profile, `run_lustre_install = false`, so
there is no working Lustre filesystem to mount after apply. Validate base
provisioning instead.

SSH to the bastion:

```bash
ssh -i local/oci-lustre-generated-key.pem opc@$(< local/oci-lustre-bastion-ip)
```

On the bastion, print inventory host/IP pairs:

```bash
awk '/ansible_host=/{for(i=1;i<=NF;i++) if($i ~ /^ansible_host=/){sub("ansible_host=","",$i); print $1 "\t" $i}}' \
  /home/opc/playbooks/inventory
```

On OL9.7, `configure.sh` normally installs system `ansible-core`, so use the
system Ansible commands:

```bash
ansible-inventory \
  -i /home/opc/playbooks/inventory \
  --list

ANSIBLE_HOST_KEY_CHECKING=False ansible all \
  -i /home/opc/playbooks/inventory \
  -m ping \
  --private-key /home/opc/id_rsa
```

Equivalent local helpers:

```bash
scripts/lustre-show-ssh-commands.sh
scripts/lustre-list-inventory.sh
scripts/lustre-ping-inventory.sh
```

`ansible-inventory --list` only parses inventory locally and does not need
`ANSIBLE_HOST_KEY_CHECKING=False`. Commands that SSH to hosts, such as
`ansible ... -m ping` and `ansible-playbook`, may need it during bootstrap.

On images where system Ansible is unavailable, `configure.sh` may create a
fallback virtualenv under `/home/opc/ansible-venv`. In that case, use the venv
Python module form:

```bash
/home/opc/ansible-venv/bin/python -m ansible.cli.inventory \
  -i /home/opc/playbooks/inventory \
  --list

ANSIBLE_HOST_KEY_CHECKING=False /home/opc/ansible-venv/bin/python \
  -m ansible.cli.adhoc \
  all \
  -i /home/opc/playbooks/inventory \
  -m ping \
  --private-key /home/opc/id_rsa
```

For a future full Lustre deployment with `run_lustre_install = true` and a
compatible image/package stack, the mount command depends on the MGS NID and
filesystem name configured by the playbooks, but it generally follows this
shape:

```bash
sudo mount -t lustre <mgs_nid>:/<fs_name> /mnt/lustre
```

Check Terraform outputs and generated inventory on the bastion for the concrete names and addresses.

## Failure And Recovery

Terraform does not automatically roll back OCI resources if an error happens in the middle.

If apply fails:

- resources already created usually remain in OCI
- Terraform state records whatever completed successfully
- failed resources or provisioners may be marked incomplete or tainted
- a later apply may continue, replace tainted resources, or fail again

Useful inspection commands:

```bash
terraform show
terraform state list
scripts/terraform-oci-session plan \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

If the issue is transient or fixed outside Terraform, rerun apply with the same
profile file. Terraform will show a fresh plan and ask for approval:

```bash
scripts/terraform-oci-session apply \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

If a provisioner failed and Terraform marked the provisioning resource tainted,
rerunning apply usually continues from the partial state or replaces the tainted
resource. To force the final configuration provisioner to rerun:

```bash
terraform apply \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars \
  -replace='null_resource.run_configure_sh[0]'
```

If you want to tear down the deployment:

```bash
scripts/terraform-oci-session destroy \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

Avoid manually deleting OCI resources unless necessary. Manual deletion can make Terraform state disagree with reality, and recovery may require `terraform state rm`, import, or manual cleanup.

### Common Provisioning Notes

OCI image discovery may use major versions rather than minor versions. For
example, current OL9.7 platform images in eu-frankfurt-1 are returned with
`operating-system-version = "9"` and display names like
`Oracle-Linux-9.7-2026.06.15-0`. Pin a custom image OCID when the exact image
matters.

Terraform `remote-exec` uploads short wrapper scripts to the remote host. This
repo uses `/tmp/terraform_%RAND%.sh` for that path because `/run/user/<uid>` is
not portable across the OL images tested here.

The first bootstrap run disables Ansible SSH host key checking because the
private nodes are newly created and their host keys are not known yet. The
current inventory also sets `StrictHostKeyChecking=no` for bootstrap. For a
hardened deployment, replace this with explicit host-key bootstrapping and run
later Ansible commands with host key checking enabled.

## Destroy

To remove resources managed by this Terraform state:

```bash
scripts/terraform-oci-session destroy \
  -var-file local/lod-4vm-dedicated-mgs-mds-oss.tfvars
```

Equivalent helper:

```bash
scripts/lustre-destroy.sh
```

Review the destroy plan carefully before confirming.

## Files To Commit

Commit:

- Terraform source changes
- scripts under `scripts/`
- shared profiles under `examples/tfvars/`
- documentation under `docs/`
- `.terraform.lock.hcl`

Do not commit:

- `local/`
- `.terraform/`
- `terraform.tfstate`
- `terraform.tfstate.*`
- saved `.tfplan` files

Terraform state can contain sensitive values, including generated SSH key material. Saved plan files are generated artifacts and may contain resolved provider data.
