# Using GitHub with OCI Resource Manager (RMS)

This guide covers connecting RMS to **private GitHub repositories**, using a **one-repo** layout (root + modules in the same repo), or a **two-repo** layout (root in one repo, modules in another).

---

## Overview

| Goal | Approach |
|------|----------|
| **Private GitHub as stack source** | Create an OCI **Configuration Source Provider (CSP)** for GitHub using a **Personal Access Token (PAT)**. Then create the stack from Git and select that CSP. |
| **One repo: root + modules** | Keep the full Terraform config (main.tf, variables.tf, provider.tf, **modules/**) in **one repo**. Point the RMS stack at that repo. Put **terraform.tfvars.json** in the same repo (e.g. at the root or in a path like `configs/dr/`) so Terraform loads it when the job runs. |
| **Root in one repo, modules in another** | Store the **root** Terraform in **repo A** and the module in **repo B**; reference the module via `git::https://...` in main.tf. The PAT must have access to both repos. |
| **terraform.tfvars.json in a different repo?** | RMS with Git source only clones **one** repo per job. It does **not** support “code from repo A, vars from repo B” directly. To use vars from another repo you need a pipeline that assembles the two and then updates the stack or runs Terraform (see section 4). |

OCI docs: [Creating a GitHub Configuration Source Provider](https://docs.oracle.com/en-us/iaas/Content/ResourceManager/Tasks/create-csp-github.htm), [Creating a Stack from Git](https://docs.oracle.com/en-us/iaas/Content/ResourceManager/Tasks/create-stack-git.htm).

---

## 1. Create a GitHub Personal Access Token (PAT)

The PAT is used by RMS to clone your private repo(s). It must have access to **every repo** the stack and Terraform need (the stack repo and any repo used in a `git::` module source).

1. In **GitHub**: **Settings** → **Developer settings** → **Personal access tokens** → **Tokens (classic)** or **Fine-grained tokens**.
2. **Create a new token**:
   - **Classic**: Enable scope **`repo`** (full control of private repositories). If your org uses **SAML SSO**, authorize the token for the organization (e.g. **Configure SSO** next to the token).
   - **Fine-grained**: Select the repositories the stack and modules use; grant **Contents: Read-only** (RMS only reads).
3. Copy the token and store it securely. You will paste it once when creating the Configuration Source Provider in OCI.

---

## 2. Create a Configuration Source Provider (CSP) in OCI

The CSP stores the GitHub server URL and the PAT so RMS can clone private repos when running jobs.

### Console

1. In OCI: **Developer Services** → **Resource Manager** → **Configuration Source Providers** (under **Stack Management** in the left menu, or from the stack creation flow).
2. **Create Configuration Source Provider**.
3. Choose **GitHub** (or GitHub Access Token).
4. Enter:
   - **Server URL** (API endpoint):
     - GitHub.com (user): `https://github.com`
     - GitHub.com (org): `https://github.com/your-org-name`
     - GitHub Enterprise Server: `https://your-github-hostname/api/v3`
   - **Access token**: the PAT you created.
5. (Optional) For a **private GitHub Enterprise** server: attach an SSL certificate and/or private endpoint if required by your setup.
6. **Create**. Note the CSP **OCID**; you will select this CSP when creating the stack from Git.

### CLI

```bash
oci resource-manager configuration-source-provider create-github-access-token-provider \
  --compartment-id <compartment_OCID> \
  --api-endpoint "https://github.com" \
  --access-token "<your_GitHub_PAT>" \
  --display-name "GitHub-RMS"
```

Use `--api-endpoint "https://github.com/your-org"` if you use an org-level endpoint. Replace `<compartment_OCID>` and `<your_GitHub_PAT>` with your values.

### Validate the connection

In the Console: open the CSP → **Validate connection**. Or use the [validation task](https://docs.oracle.com/en-us/iaas/Content/ResourceManager/Tasks/validate-connection-csp.htm). Fix any certificate or network issues before creating the stack.

---

## 3. One repo: root + modules (and terraform.tfvars.json in the same repo)

You can keep **root and modules in one repo** and use that as the RMS stack source. Terraform code and vars live in the same repo.

- **Repo layout**: Same as this project: at the repo root (or under a folder like `terraform/`) you have `main.tf`, `variables.tf`, `provider.tf`, `versions.tf`, `outputs.tf`, and the **modules/** directory (e.g. `modules/instance-from-volumes/`). No need for a `git::` module source; the module is local.
- **Variables**: Put **terraform.tfvars.json** (or `terraform.tfvars`) in that same repo so it is present when RMS clones the repo. You can place it at the Terraform root or in a subfolder (e.g. `configs/dr/terraform.tfvars.json`) and set the stack’s **Working directory** to that folder if you want to run from there, or keep one `terraform.tfvars.json` at the root and optionally use branches or paths for different environments.
- **Create stack from Git**: Point the stack at this repo, set branch and working directory if needed. Each Plan/Apply clones the repo and Terraform loads the vars file from the cloned tree.

This is the simplest option: one repo, one stack source, vars file in the same repo.

---

## 4. terraform.tfvars.json in a different repo: limitation and workaround

**RMS with a Git stack source only clones one repo.** It does not support “Terraform code from repo A, terraform.tfvars.json from repo B” in the same job. So you cannot point an RMS stack at repo A and have it automatically load a vars file from repo B.

**Options if you want to keep vars in a separate repo:**

- **Vars in the same repo as code**  
  Store `terraform.tfvars.json` (or one per environment) in the **same** repo as the Terraform root and modules (e.g. in a path like `configs/dr/terraform.tfvars.json` or `configs/prod/terraform.tfvars.json`). Set the stack’s Working directory to that path if the Terraform root is there, or keep the vars at the root. This way “config” (vars) is still in Git and versioned, just in the same repo as the code.

- **Pipeline assembles the two, then RMS runs**  
  Use a CI/CD pipeline (e.g. GitHub Actions) that: (1) clones the **code** repo (root + modules), (2) fetches the desired **terraform.tfvars.json** from the **vars** repo (e.g. by cloning that repo or using the GitHub API), (3) writes it into the code workspace, (4) builds a zip of the combined content and uploads it to OCI Object Storage, (5) updates the RMS stack to use that zip (or creates a new stack version), (6) triggers Plan/Apply. RMS then runs using the zip that contains both code and vars. The “vars repo” is the source of truth for variable values; the pipeline injects them into what RMS runs.

- **Pipeline runs Terraform (no RMS)**  
  The pipeline clones the code repo and the vars repo, runs `terraform init` and `terraform plan/apply` in the pipeline (e.g. with OCI credentials or Instance Principal if the runner is in OCI). Terraform is executed by CI, not by RMS. The vars repo is the source of truth; see [CICD_TWO_REPOS.md](CICD_TWO_REPOS.md) for the pattern.

---

## 6. Create the RMS stack from Git

1. **Resource Manager** → **Stacks** → **Create stack**.
2. Under **Choose the origin of the Terraform configuration**, select **Git configuration source** (or **My configuration** and then **Git**).
3. **Select** the Configuration Source Provider you created.
4. Choose **Repository** and **Branch** (e.g. `main`).
5. (Optional) **Working directory**: if your Terraform root is not at the repo root (e.g. it is in `terraform/`), set it here (e.g. `terraform`).
6. Complete stack creation (compartment, name, variables if needed). Do **not** put secrets in variables.

The stack will use this repo as the Terraform configuration source. On each Plan/Apply, RMS clones this repo using the CSP’s PAT.

---

## 7. Two repos: root in one repo, modules in another

You can keep the **root** (main.tf, variables.tf, provider.tf, terraform.tfvars.json) in **repo A** and the **instance-from-volumes module** in **repo B**. The root calls the module via a Git source.

### Repo A (config / root)

- Contains: `main.tf`, `variables.tf`, `provider.tf`, `versions.tf`, `outputs.tf`, `terraform.tfvars.json` (and optionally `terraform.tfvars`).
- **No** `modules/` directory; the module is loaded from repo B.

Example **main.tf** in repo A:

```hcl
module "instance_from_volumes" {
  # Modules repo; path to module inside the repo; branch or tag
  source   = "git::https://github.com/YOUR_ORG/ocm-terraform-modules.git//terraform/modules/instance-from-volumes?ref=main"
  for_each = { for i, inst in var.instances : "instance-${i}" => inst }

  compartment_id = var.compartment_id
  instance_key   = each.key
  name_prefix    = var.name_prefix

  boot_volume_source_ocid   = each.value.boot_volume_source_ocid
  block_volume_source_ocids = coalesce(each.value.block_volume_source_ocids, [])

  subnet_id         = each.value.subnet_id
  assign_public_ip  = coalesce(each.value.assign_public_ip, false)
  nsg_ids           = coalesce(each.value.nsg_ids, [])
  private_ip        = each.value.private_ip
  hostname_label    = each.value.hostname_label

  shape          = coalesce(each.value.shape, "VM.Standard.E4.Flex")
  ocpus          = coalesce(each.value.ocpus, 2)
  memory_in_gbs  = coalesce(each.value.memory_in_gbs, 16)
  display_name   = coalesce(each.value.display_name, "instance-from-volume")
  are_legacy_imds_endpoints_disabled = coalesce(each.value.are_legacy_imds_endpoints_disabled, true)

  boot_volume_clone_display_name    = each.value.boot_volume_clone_display_name
  block_volume_clone_display_names  = each.value.block_volume_clone_display_names
  boot_volume_clone_size_in_gbs     = each.value.boot_volume_clone_size_in_gbs
  boot_volume_clone_vpus_per_gb     = each.value.boot_volume_clone_vpus_per_gb
  block_volume_clone_size_in_gbs    = each.value.block_volume_clone_size_in_gbs
  block_volume_clone_vpus_per_gb    = each.value.block_volume_clone_vpus_per_gb
  block_volume_clone_sizes_in_gbs   = each.value.block_volume_clone_sizes_in_gbs
  block_volume_clone_vpus_per_gbs   = each.value.block_volume_clone_vpus_per_gbs

  instance_tags     = var.instance_tags
  volume_clone_tags = var.volume_clone_tags
}
```

- Replace `YOUR_ORG`, `ocm-terraform-modules`, and `ref=main` with your modules repo and branch/tag.
- Use **HTTPS** URLs (`git::https://github.com/...`). Do **not** put the PAT in the URL; RMS uses the CSP’s PAT for all Git operations.

### Repo B (modules)

- Contains: `terraform/modules/instance-from-volumes/` (and any other modules).
- Same layout as in this project (e.g. `main.tf`, `variables.tf`, `outputs.tf`, `versions.tf` under the module path).

### Access requirements

- The **Configuration Source Provider’s PAT** must have **read** access to **both** repos (repo A and repo B). Then:
  - RMS clones **repo A** (stack source).
  - During `terraform init`, Terraform resolves the `git::https://github.com/...` module source; OCI Resource Manager uses the same CSP credentials to clone **repo B**, so you do **not** add credentials in the Terraform code or URL.

If the modules repo is in the same GitHub org and the PAT has `repo` (or access to both repos), one CSP is enough.

---

## 8. Variables and terraform.tfvars.json

- **One-repo**: Keep **terraform.tfvars.json** in the same repo as the Terraform root and modules so it is present when RMS clones the repo. Use the same root variable names as in this project (see root `variables.tf`).
- **Two-repo**: Put **terraform.tfvars.json** in repo A (the stack source) so Terraform can load it during the job.
- Do not commit real secrets in vars files; use a private branch or CI-injected content if needed.

---

## 9. Summary checklist

1. **GitHub**: Create a PAT with `repo` (or access to the specific repos); enable SSO for the org if required.
2. **OCI**: Create a **Configuration Source Provider** for GitHub (Console or CLI) with the correct Server URL and PAT.
3. **Validate** the CSP connection.
4. **Create stack from Git**: choose the CSP, select your repo, branch, and working directory.
5. **Two-repo**: In repo A’s main.tf, set `source = "git::https://github.com/ORG/modules-repo.git//terraform/modules/instance-from-volumes?ref=main"`. Ensure the PAT has access to both repos.
6. **One-repo**: Use a repo that contains root + modules + terraform.tfvars.json (same layout as this project). No git:: module source.
7. Run **Plan** and **Apply** on the stack.

For more on the two-repo pattern (without RMS), see [CICD_TWO_REPOS.md](CICD_TWO_REPOS.md). For general RMS usage (zip, bucket, variables), see [RMS_STACK.md](RMS_STACK.md).
