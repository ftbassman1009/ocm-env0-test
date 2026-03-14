# Running Terraform Without API Keys (Instance Principal Only)

This project is configured for **Instance Principal only**—**API keys are not used**.

You **cannot** run this Terraform from Windows (or any machine outside OCI) without API keys. Terraform must run **on an OCI compute instance** (e.g. Oracle Linux), where Instance Principal authentication is available.

## What to do

1. **Use an OCI compute instance as the runner**  
   Create or use an existing Oracle Linux (or other supported) instance in OCI in the same region as your target resources.

2. **Follow the Oracle Linux install guide**  
   See [Install on Oracle Linux 9](INSTALL_ORACLE_LINUX.md) to install Terraform on that instance and set up Instance Principal (dynamic group + IAM policies).

3. **Run Terraform from that instance**  
   Copy your Terraform code and tfvars to the instance (e.g. via git, SCP, or OCI Object Storage), then run `terraform init`, `terraform plan`, and `terraform apply` there.

## Optional: develop on Windows, run in OCI

You can still edit Terraform and tfvars on Windows. When ready to apply, copy the project to your OCI instance and run Terraform there so that only Instance Principal is used—no API keys on the runner.
