# Install Terraform and OCI Provider on Oracle Linux 9 (OCI Instance)

Steps to install Terraform on an OCI compute instance running **Oracle Linux 9**, and to use the **OCI provider** (provider is installed by Terraform, not separately).

---

## 1. Install Terraform

### Option A: HashiCorp repository (recommended)

```bash
# Install yum-utils if not present
sudo dnf install -y dnf-plugins-core

# Add HashiCorp repository
sudo dnf config-manager --add-repo https://rpm.releases.hashicorp.com/OracleLinux/hashicorp.repo

# Install Terraform
sudo dnf install -y terraform

# Verify
terraform version
```

### Option B: Manual download (no repo)

```bash
# Set version (check https://www.terraform.io/downloads for latest)
TERRAFORM_VERSION="1.9.6"

# Download (Linux AMD64; use arm64 for ARM instances)
cd /tmp
curl -fsSL -o terraform.zip "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip"

# Install
sudo unzip -o terraform.zip -d /usr/local/bin
sudo chmod +x /usr/local/bin/terraform
rm terraform.zip

# Verify
terraform version
```

For **ARM64** (e.g. Ampere instances), use:

```bash
curl -fsSL -o terraform.zip "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_arm64.zip"
```

---

## 2. OCI Provider (no separate install)

The **Oracle OCI provider** is not installed at the OS level. Terraform installs it when you run `terraform init` in a project that declares the provider (as in this repo’s `versions.tf`).

From your project directory:

```bash
cd /path/to/terraform   # or your repo root
terraform init
```

This downloads the OCI provider (e.g. under `.terraform/providers/`) per project.

---

## 3. Instance Principal setup (for running Terraform on the instance)

Terraform will use **Instance Principal** (no config file or API keys) when the provider is configured with `auth = "InstancePrincipal"`. The instance must be in a **dynamic group** with the right IAM policies.

1. **Create a dynamic group** (if needed) in OCI Console: Identity & Security → Dynamic Groups → Create.
   - Matching rule example (by compartment):
     ```text
     All {instance.compartment.id = 'ocid1.compartment.oc1..aaaa...'}
     ```
   - Or by instance OCID:
     ```text
     Any {instance.id = 'ocid1.instance.oc1.phx.aaaa...'}
     ```

2. **Create a policy** (e.g. in a policy set in your compartment or tenancy):
   ```text
   Allow dynamic-group <dynamic_group_name> to manage instance-family in compartment <target_compartment>
   Allow dynamic-group <dynamic_group_name> to manage volume-family in compartment <target_compartment>
   Allow dynamic-group <dynamic_group_name> to manage virtual-network-family in compartment <target_compartment>
   Allow dynamic-group <dynamic_group_name> to read boot-volumes in compartment <target_compartment>
   Allow dynamic-group <dynamic_group_name> to read volumes in compartment <target_compartment>
   ```

3. No `~/.oci/config` or API keys are required on the instance when using Instance Principal.

---

## 4. Quick check on the instance

```bash
# Terraform version
terraform version

# Go to your Terraform config (e.g. after cloning or copying the repo)
cd ~/terraform   # or your path

# Initialize (downloads OCI provider)
terraform init

# Plan (will use Instance Principal; ensure vars are set)
terraform plan -var-file=terraform.tfvars
```

---

## Summary

| Step | Action |
|------|--------|
| 1 | Install Terraform via HashiCorp repo or manual zip (see above). |
| 2 | No separate OCI provider install; run `terraform init` in the project. |
| 3 | Put the instance in a dynamic group and add IAM policies for Instance Principal. |
| 4 | Run `terraform init` then `terraform plan` / `apply` from the project directory. |
