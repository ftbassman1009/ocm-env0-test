# Running This Terraform as an OCI Resource Manager (RMS) Stack

You can run this configuration as an **OCI Resource Manager (RMS) stack** so that plan/apply runs in OCI instead of locally. Your tfvars-style inputs can be provided as **stack variables**, including via **Import Variables** from a JSON file.

---

## Summary

| Topic | Notes |
|-------|--------|
| **Possible?** | Yes. Use the same root + module layout; provide variables via the stack (form or JSON import). |
| **Variables** | RMS uses **stack variables** (Console form or **Import Variables**). Import file must be **JSON** (not `.tfvars`). You can convert tfvars to JSON for import. |
| **Authentication** | Stacks run in OCI’s job environment, not on your instance. Use **Resource Principal** (or RMS default auth), not Instance Principal. |
| **Source** | Use **Git** or **Zip** as stack source; include the full repo (root + `modules/instance-from-volumes`). |

---

## 1. Stack source (Git or Zip) — use the root, not the module

- **Git**: Point the stack at your repo (e.g. GitHub, OCI Code Repos) and the branch/path that contains the Terraform **root** (the directory that has `main.tf`, `variables.tf`, `provider.tf`, and the `modules/` folder). For **private GitHub** repos and the **two-repo** setup (root in one repo, modules in another), see [RMS with GitHub](RMS_GITHUB.md).
- **Zip**: Zip the **root** directory so that `main.tf`, `variables.tf`, `provider.tf`, `versions.tf`, and the `modules/` folder are at the top level of the zip (or in a single top-level folder if you set “Working directory” accordingly). Set the stack’s working directory to that root so RMS runs the root configuration.

**Use the root as the stack source.** Do **not** point the stack at `modules/instance-from-volumes`. If you use the module directory as the source, RMS will see the **module’s** variables (compartment_id, instance_key, boot_volume_source_ocid, subnet_id, etc.) and you will see many more variables in the UI—but the stack would be running the module as the root. That is wrong: the module is designed to be called by the root’s `main.tf` (which passes `for_each` and all inputs). Running the module alone would break the design (no orchestration over multiple instances, missing `instance_key`, etc.). So always use the **root** directory.

### Why do I only see a few variables (e.g. 4) when the source is the root?

**That’s expected.** Resource Manager discovers variables only from the **root** module’s `variables.tf`. The root defines a small set of inputs: `region`, `compartment_id`, `instances`, `instance_tags`, `volume_clone_tags`, `name_prefix`, and (ignored) `oci_use_instance_principal`. The **module’s** variables are not root inputs—they are passed from the root to the module in `main.tf`, so they do **not** appear in the stack’s Variables UI when the source is the root.

RMS may only show a subset of the root variables in the form (e.g. required ones or simple types). Complex types like `instances` (list of objects) or `instance_tags` / `volume_clone_tags` (objects) may appear as one variable, be hidden, or be easier to set via **Import Variables** with a JSON file. To supply the full configuration (including the full `instances` list and tag objects), use **Import Variables** and load a JSON file in the format of `stack-variables.example.json`.

---

## 2. Variables: using your “tfvars” as stack variables

RMS does **not** run with your local `terraform.tfvars` unless that file is in the stack source. You can use **one** of these approaches (not both):

- **Option A – Var file in the uploaded folder (recommended for this config)**  
  In the stack’s Put **`terraform.tfvars.json`** in the same directory as `main.tf` and include it in the folder (or zip) you upload. Terraform loads it automatically, so Plan/Apply get all variables, including the complex `instances` list. You do **not** need to use Import Variables or the stack Variables form when using this option—the var file alone is enough; you do not need to also import the JSON in the stack.

- **Option B – Set variables in the stack**  
  In the stack Variables section, set values in the Console (or API). RMS often shows only a subset of variables (see "Seeing all variables" below).

- **Option C – Import Variables from JSON**  
  RMS supports **Import Variables** from a **JSON** file. In practice, RMS may not pass imported values (especially complex types like `instances`) to the Terraform run, which can cause "No value for required variable" on Plan. If that happens, use Option A instead.

### JSON format for Import Variables

The imported JSON should look like this (keys = Terraform variable names, values = JSON equivalents of your HCL values):

```json
{
  "region": "us-ashburn-1",
  "compartment_id": "ocid1.compartment.oc1..aaaaaaa...",
  "name_prefix": "dr",
  "instances": [
    {
      "display_name": "app-server-1",
      "boot_volume_source_ocid": "ocid1.bootvolume.oc1.iad....",
      "block_volume_source_ocids": ["ocid1.volume.oc1.iad....", "ocid1.volume.oc1.iad...."],
      "subnet_id": "ocid1.subnet.oc1.iad....",
      "assign_public_ip": false,
      "nsg_ids": ["ocid1.networksecuritygroup.oc1.iad...."],
      "shape": "VM.Standard.E4.Flex",
      "ocpus": 2,
      "memory_in_gbs": 16,
      "boot_volume_clone_size_in_gbs": null,
      "boot_volume_clone_vpus_per_gb": null,
      "block_volume_clone_sizes_in_gbs": [1024, 512],
      "block_volume_clone_vpus_per_gbs": [20, 10]
    }
  ],
  "instance_tags": {
    "freeform_tags": { "Environment": "dr", "ManagedBy": "terraform" },
    "defined_tags": {}
  },
  "volume_clone_tags": {
    "freeform_tags": { "Environment": "dr" },
    "defined_tags": {}
  }
}
```

- **Important:** If you use **Import Variables** and do not include a var file in the stack source, Oracle’s docs state that variables in `.tfvars` / `.tfvars.json` **take precedence** over imported variables. So if both exist, the file wins.

A sample structure is in **`stack-variables.example.json`** in the terraform root. It includes both create-mode instances and a **manage-mode map** example (instance with `manage_existing_clones`, `block_volume_clone_ids_map`, and `*_map` vars for 5+ volumes—suitable for RMS and env0). Copy the file to `terraform.tfvars.json` (or `stack-variables.json`), fill in your OCIDs and values, then use **Import Variables** in the stack to load it before each run (or set variables in the stack UI/API). To add **multiple instances**, add more objects to the `instances` array—each object is one instance (same shape as in `terraform.tfvars.example`).

### If you see "No value for required variable" (e.g. `instances`) after Plan

RMS sometimes does **not** pass imported or UI-set variables (especially complex types like `instances`) into the Terraform run. If Plan fails with **"The root module input variable \"instances\" is not set"** (or `region`, `compartment_id`), use a **variable file inside the uploaded folder** so Terraform loads it automatically:

1. Copy **`stack-variables.example.json`** to **`terraform.tfvars.json`** in the same directory as `main.tf` and `variables.tf`.
2. Fill in real values (region, compartment_id, instances with real OCIDs, tags, etc.).
3. **Include `terraform.tfvars.json`** in the folder you upload to RMS (or in the zip). Terraform automatically loads `terraform.tfvars.json` when present, so Plan/Apply will receive all variables.
4. Run Plan again.

To change variables for a future run, edit `terraform.tfvars.json` and re-upload the folder (or create a new stack version with the updated file). Do not commit `terraform.tfvars.json` with real OCIDs to a shared repo; add it to `.gitignore` if the folder is in version control.

### Seeing all variables in the RMS Variables page

The RMS stack **Variables** page often shows only a subset of the root variables (e.g. a few simple types). The full set of variables is defined in the root **`variables.tf`** and reflected in **`stack-variables.example.json`** (and in the README variables table). Use those as the reference for what you can set; the RMS UI does not currently expose every variable. For runs that use **`terraform.tfvars.json`** in the uploaded folder, the file is the source of truth and you don't need to rely on the Variables page at all.

---

## 3. Authentication: Instance Principal vs RMS

This project’s `provider.tf` is set up for **Instance Principal** (Terraform runs on an OCI compute instance). When you run the same code as an **RMS stack**, the job runs in OCI’s managed environment, **not** on your instance, so Instance Principal no longer applies.

- RMS jobs use an identity in the tenancy (e.g. **resource principal** for the stack/job, or the **user** who runs the job, depending on how the stack is configured).
- You need to either:
  - Use a **provider configuration that works in RMS** (e.g. Resource Principal, or leave the provider minimal so RMS can inject credentials), or
  - Make auth **conditional** (e.g. variable or environment variable) so that when running in RMS you use the appropriate auth (e.g. `auth = "ResourcePrincipal"` or let the provider use default behavior in the job environment).

Check the current OCI and Resource Manager documentation for the recommended way to configure the Terraform OCI provider inside an RMS stack (e.g. “Resource Manager Terraform provider authentication”).

---

## 4. Provider and init (terraform.rc / oracle/oci)

- Locally you use `terraform.rc` and `init.sh` so Terraform uses the **oracle/oci** provider. In RMS, the job environment may already use a specific Terraform version and OCI provider; confirm in the stack/job configuration that the **oracle/oci** provider (and required version) is used if you rely on it.
- If the RMS environment does not use `terraform.rc`, you may not need it for the stack; the lock file (if you commit one) and RMS’s Terraform version may be enough. Prefer committing `.terraform.lock.hcl` with the desired provider so RMS uses the same provider.

---

## 5. Practical workflow

1. **Create the stack** (Console or API): source = Git or Zip (path that contains root + `modules/`).
2. **Variables**: Either define variables in the stack and set them in the UI, or prepare a JSON file (as above) and use **Import Variables** to load it.
3. **Auth**: Ensure the stack’s execution identity (e.g. dynamic group for the stack) has the same IAM permissions you use locally (manage instance-family, volume-family, virtual-network-family, read boot-volumes/volumes in the right compartments).
4. Run **Plan** then **Apply** from the Console or API.

If you want to “reuse the same tfvars” across runs: keep your HCL tfvars as the source of truth, convert them to JSON (manually or with a small script), and import that JSON into the stack before each plan/apply. That gives you tfvars-driven runs in RMS with variables imported as stack variables.

---

## 6. Same bucket for multiple stacks, different .json per stack

You can use the **same Object Storage bucket** for multiple RMS stacks and have each stack use a **different** `terraform.tfvars.json` by separating configs by path or object.

- **Option A – Different prefix/folder per stack (if supported)**  
  In the bucket, use a different **object name prefix** (folder) for each stack, e.g. `stack-app1/`, `stack-app2/`. Under each prefix put the full Terraform root and a **stack-specific** `terraform.tfvars.json`. Create stack 1 with source = this bucket and **working directory** (or prefix) = `stack-app1`; stack 2 with the same bucket and prefix = `stack-app2`. Check the OCI Console and [Create stack from bucket](https://docs.oracle.com/en-us/iaas/Content/ResourceManager/Tasks/create-stack-bucket.htm) docs to see if a path/prefix or working directory can be set when the source is a bucket.

- **Option B – One bucket per stack**  
  If the bucket source does not support prefixes, use **one bucket per stack** (e.g. `rms-stack-app1`, `rms-stack-app2`). In each bucket put the same Terraform code and that stack's `terraform.tfvars.json`. Each stack points to a different bucket.

- **Option C – Zip or folder upload per stack**  
  Build a **separate zip** (or folder) per stack: same Terraform files in each, but a **different** `terraform.tfvars.json` inside each. Create stack 1 by uploading zip-1; create stack 2 by uploading zip-2. Each stack uses the .json that was inside its zip at upload time.

---

## 7. Making changes after the initial apply

To change variables or Terraform code after the first apply:

1. **Update the configuration the stack uses**  
   - **Object Storage bucket**: Update the files in the bucket (e.g. replace `terraform.tfvars.json` or the whole folder/zip) with the new content.  
   - **Zip or folder upload**: Use **Edit stack** and upload a **new** zip or folder that contains the updated `terraform.tfvars.json` (and any changed .tf files).  
   - **Git**: Commit and push the updated `terraform.tfvars.json` and any .tf changes to the repo/branch the stack uses.

2. **Run Plan, then Apply, on the existing stack**  
   Open the stack in RMS and run **Plan**, then **Apply**. The job uses the **current** configuration from the stack's source. So **yes: update the .json (and/or .tf) in the bucket (or re-upload a zip or push to Git), then run Apply on the existing stack**—the next job will use the updated config. You do not need to create a new stack; the same stack and state are reused. Terraform will apply only the changes (e.g. new instances, resized volumes, updated tags) per the new .json and code.

If the bucket has **versioning** enabled, confirm whether the stack uses "latest" or a specific object version; if pinned to a version, update the stack to point to the new version after uploading, or replace the object in place so the same key serves the new content.

---

## 8. Troubleshooting: "The job failed while unzipping the config file"

This usually comes from how the zip was built or from an invalid/corrupt archive. Try the following.

### Zip structure

RMS expects to unzip and find your Terraform files in the **working directory** you set for the stack.

- **Option A (recommended): files at the root of the zip**  
  Put `main.tf`, `variables.tf`, `provider.tf`, `versions.tf`, `outputs.tf`, and the `modules` folder **at the top level** of the zip (no wrapper folder).  
  - In Windows: open the `terraform` folder, select all items inside it (main.tf, variables.tf, provider.tf, versions.tf, outputs.tf, modules, etc.), right-click → **Send to → Compressed (zipped) folder**. Name the zip (e.g. `stack.zip`). Do **not** right-click the `terraform` folder itself (that would create a zip with a single `terraform` folder inside).  
  - Leave the stack's **Working directory** blank or `.` so the job runs from the zip root.

- **Option B: one top-level folder**  
  If the zip contains a single folder (e.g. `terraform`) and inside it your `.tf` files and `modules/`, set the stack's **Working directory** to that folder name (e.g. `terraform`). Otherwise RMS may not find `main.tf` or may fail during unzip depending on how it validates the layout.

### Other causes

- **Corrupt or non-standard zip**  
  Recreate the zip with a standard tool (Windows built-in "Compressed (zipped) folder", or 7-Zip / PowerShell `Compress-Archive`). Ensure it's a normal `.zip` (deflate), not another format renamed to `.zip`.

- **Wrong file uploaded**  
  Confirm you uploaded the zip that contains the Terraform config, not a different file or an empty zip.

- **Paths or characters**  
  Avoid very long path names and special characters in file/folder names inside the zip. Prefer short, ASCII names.

- **Re-upload**  
  After fixing the zip, create a **new** stack version (or replace the stack configuration) so the job uses the new zip; editing the stack may not replace the stored config until you save/update the stack.
