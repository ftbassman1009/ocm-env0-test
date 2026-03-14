# Using the Modules in CI/CD: Modules in One Repo, tfvars in Another (e.g. GitHub)

Use this pattern when the **Terraform modules** live in one repository and **terraform.tfvars** (or run-specific var files) live in another—for example a private GitHub repo holding config and tfvars, with the modules in a separate repo.

---

## Overview

| Repo | Contents | Role |
|------|----------|------|
| **Modules repo** | `terraform/modules/instance-from-volumes/` (this codebase) | Source of the reusable module. Published at a Git URL. |
| **Config repo** | Root Terraform that calls the module via a **Git source** + `terraform.tfvars` (or multiple var files) | What CI/CD clones and runs. Holds environment/run-specific values. |

The pipeline clones only the **config repo**. `terraform init` downloads the module from the **modules repo** via the Git source. No need to clone both repos in the pipeline.

---

## 1. Modules repo (this repo)

- Keep the current layout: `terraform/modules/instance-from-volumes/` with the module code.
- Ensure the repo is reachable from your CI/CD runner (e.g. GitHub Actions, OCI runner): **HTTPS Git URL** or **SSH**, and a **branch or tag** to pin (e.g. `main`, `v1.0.0`).
- Example base URL: `https://github.com/YOUR_ORG/ocm-terraform-modules.git` (or your actual modules repo URL).

No structural change required; the config repo will reference this repo as the module source.

---

## 2. Config repo (e.g. GitHub – holds tfvars)

Create a second repo that will be cloned in CI/CD. It should contain:

- **Root Terraform** that calls the module via a **Git source** (see below).
- **Variable definitions** matching the module’s inputs (`variables.tf`).
- **Provider and backend** config (`provider.tf`, `versions.tf`).
- **tfvars** – e.g. `terraform.tfvars` or one file per run/environment (`dr-run-1.tfvars`, `prod.tfvars`).

### Example layout (config repo)

```
your-config-repo/
  main.tf              # calls module with source = "git::https://..."
  provider.tf          # OCI Instance Principal (same as modules repo)
  versions.tf          # Terraform + OCI provider (same as modules repo)
  variables.tf         # root variables (same as modules repo)
  terraform.tfvars     # default var file for this run/env
  # optional:
  dr-run-1.tfvars
  prod.tfvars
  .github/
    workflows/
      terraform-apply.yml   # optional: GitHub Actions
```

### main.tf in the config repo (use Git module source)

Point the module source at the **modules repo** and the path to the module inside it. Replace the URL and ref with your modules repo and branch/tag.

```hcl
# -----------------------------------------------------------------------------
# Launch OCI compute instances from cloned boot and block volumes
# Module lives in the modules repo; tfvars live in this config repo.
# -----------------------------------------------------------------------------

module "instance_from_volumes" {
  # Git source: modules repo URL + path to module + ref (branch or tag)
  source   = "git::https://github.com/YOUR_ORG/ocm-terraform-modules.git//terraform/modules/instance-from-volumes?ref=main"
  # For SSH:  source   = "git::ssh://git@github.com/YOUR_ORG/ocm-terraform-modules.git//terraform/modules/instance-from-volumes?ref=main"
  # For tag:  use ?ref=v1.0.0

  for_each = { for i, inst in var.instances : "instance-${i}" => inst }

  compartment_id = var.compartment_id
  instance_key   = each.key
  name_prefix    = var.name_prefix

  boot_volume_source_ocid   = each.value.boot_volume_source_ocid
  block_volume_source_ocids = coalesce(each.value.block_volume_source_ocids, [])

  subnet_id        = each.value.subnet_id
  assign_public_ip = coalesce(each.value.assign_public_ip, false)
  nsg_ids          = coalesce(each.value.nsg_ids, [])
  private_ip       = each.value.private_ip
  hostname_label   = each.value.hostname_label

  shape          = coalesce(each.value.shape, "VM.Standard.E4.Flex")
  ocpus          = coalesce(each.value.ocpus, 2)
  memory_in_gbs  = coalesce(each.value.memory_in_gbs, 16)

  display_name = coalesce(each.value.display_name, "instance-from-volume")
  are_legacy_imds_endpoints_disabled = coalesce(each.value.are_legacy_imds_endpoints_disabled, true)

  boot_volume_clone_display_name   = each.value.boot_volume_clone_display_name
  block_volume_clone_display_names = each.value.block_volume_clone_display_names

  instance_tags     = var.instance_tags
  volume_clone_tags = var.volume_clone_tags
}
```

Copy `provider.tf`, `versions.tf`, and `variables.tf` from the **modules repo** (root) into the config repo so variable names and provider config match. Optionally add `outputs.tf` and `terraform.rc` / `init.sh` if you use them.

---

## 3. CI/CD pipeline (generic)

Pipeline runs in an environment that can use **Instance Principal** (e.g. OCI compute instance, or a runner that has OCI workload identity). It only needs to clone the **config repo** and run Terraform.

```yaml
# Example: generic steps (adapt to your system: GitHub Actions, GitLab CI, Jenkins, etc.)

steps:
  - name: Checkout config repo (holds tfvars)
    run: git clone https://github.com/YOUR_ORG/oci-dr-config.git . && cd oci-dr-config

  - name: Terraform init (downloads module from modules repo)
    run: |
      export TF_CLI_CONFIG_FILE="$(pwd)/terraform.rc"   # if you use terraform.rc
      terraform init -upgrade

  - name: Terraform plan
    run: terraform plan -var-file=terraform.tfvars -out=tfplan
    # Or: -var-file=dr-run-1.tfvars

  - name: Terraform apply
    run: terraform apply -auto-approve tfplan
```

- **Var file:** Use the tfvars that live in the config repo (e.g. `terraform.tfvars` or `dr-run-1.tfvars`). No need to clone the modules repo to get tfvars.
- **Module:** Fetched by Terraform from the modules repo during `terraform init` via the `git::` source.

---

## 4. GitHub Actions example

If the **config repo** is on GitHub and the runner can use Instance Principal (e.g. self-hosted runner on OCI), you can use a workflow like this. The **modules repo** is pulled by Terraform at init; the **config repo** holds the workflow and tfvars.

```yaml
# .github/workflows/terraform-oci-dr.yml (in the config repo)

name: Terraform OCI DR launch

on:
  workflow_dispatch:
    inputs:
      var_file:
        description: 'Var file (e.g. terraform.tfvars or dr-run-1.tfvars)'
        required: true
        default: 'terraform.tfvars'

jobs:
  terraform:
    runs-on: [self-hosted, oci]   # Runner on OCI with Instance Principal
    steps:
      - name: Checkout config repo
        uses: actions/checkout@v4

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: "1.5.0"

      - name: Terraform init
        run: |
          if [ -f terraform.rc ]; then export TF_CLI_CONFIG_FILE="$(pwd)/terraform.rc"; fi
          terraform init -upgrade

      - name: Terraform plan
        run: terraform plan -var-file=${{ github.event.inputs.var_file }} -out=tfplan

      - name: Terraform apply
        run: terraform apply -auto-approve tfplan
```

- **Config repo** = repo where this workflow and your tfvars live.
- **Modules repo** = only referenced inside `main.tf` as `source = "git::https://..."`. No checkout of the modules repo in the workflow.

---

## 5. Summary

| Step | Where it happens |
|------|------------------|
| Store module code | **Modules repo** (this repo): `terraform/modules/instance-from-volumes/` |
| Store tfvars and root config | **Config repo**: `main.tf` (with git module source), `provider.tf`, `versions.tf`, `variables.tf`, `*.tfvars` |
| CI/CD clone | **Config repo** only |
| Module fetch | `terraform init` in config repo pulls the module from the **modules repo** via `source = "git::https://..."` |
| Which tfvars | Any `-var-file=` you use (e.g. `terraform.tfvars`, `dr-run-1.tfvars`) must exist in the **config repo**. |

Using a **Git module source** keeps the pipeline simple: one clone (config repo), and Terraform gets the module from the other repo automatically.
