# Pipelines

Forgejo on the runner phone is the repository's home and its CI/CD
([0020](decisions/0020-forgejo-on-the-runner.md)). The workflows are in
[`.forgejo/workflows/`](../.forgejo/workflows), one folder per area; a change
in an area starts only that area's pipelines.

```mermaid
flowchart LR
  dev["controller<br/>git push"] --> forgejo["Forgejo<br/>runner.deverenozcan.com"]
  forgejo -->|"push mirror"| github["GitHub<br/>a copy, nothing runs"]

  forgejo -->|"terraform/**"| plan["terraform-plan"]
  manual1(["by hand"]) --> apply["terraform-apply"]
  plan -.->|"looks right"| manual1
  apply --> pve["Proxmox · Cloudflare"]

  forgejo -->|"bootc/** · Mondays"| build["bootc-build"]
  build --> reg[("Forgejo registry")]
  manual2(["by hand"]) --> deploy["bootc-deploy<br/>moves :latest"]
  deploy --> reg
```

| Pipeline | File | Starts | Runner | Does |
|---|---|---|---|---|
| terraform-plan | [`terraform/plan.yaml`](../.forgejo/workflows/terraform/plan.yaml) | push under `terraform/`, or by hand | `deploy-agent` | checks the code, plans the stacks the push touches; changes nothing |
| terraform-apply | [`terraform/apply.yaml`](../.forgejo/workflows/terraform/apply.yaml) | by hand, one stack | `deploy-agent` | plans, stops on a delete or replace unless allowed, applies |
| bootc-build | [`bootc/build.yaml`](../.forgejo/workflows/bootc/build.yaml) | push under `bootc/`, Mondays, or by hand | `build-agent` | builds the images a push touches, pushes `:<short sha>` |
| bootc-deploy | [`bootc/deploy.yaml`](../.forgejo/workflows/bootc/deploy.yaml) | by hand, one image | `deploy-agent` | moves the image's `:latest` to a built tag |

The two runners live on the phone
([ansible/telephone](ansible/telephone.md#deploy-agent)): `deploy-agent` runs
jobs in its own container, `build-agent` builds with rootless Podman and
`qemu-x86_64`.

## Terraform plan and apply

`05-storage`, `30-centos-podman`, `40-mail` and `90-dns` are planned and applied
by the phone, not from the controller:

1. A push that touches `terraform/` runs **terraform-plan**: what would change,
   stack by stack. It changes nothing.
2. **terraform-apply**, by hand from the Actions page, for one stack. A plan
   that deletes or replaces something stops unless the run allows it.

Their states are on the phone, `/var/mnt/runnerdata/terraform-state`; on the
controller `terraform plan` stops there with "Error acquiring the state lock".
Both pipelines need secrets in Forgejo's repository settings:
`PROXMOX_API_TOKEN_ID` (`terraform@pam!terraform_api`) with
`PROXMOX_API_TOKEN_SECRET`, and `CLOUDFLARE_API_TOKEN`. The token has a role of
its own instead of root's password; only `20-desktop` needs that, for the GPU.

- **A new data disk** (`05-storage`) is made over SSH to the host, which the
  phone has no key for: that apply fails there until it has.
- **Without the phone**, work on a copy of the state, and put it back after:

  ```bash
  terraform init -reconfigure -backend-config=path=/path/to/90-dns.tfstate
  ```

- **A stack joins** once it is imported: its `path` in `versions.tf`, its state
  in that directory on the phone (owner 1001, mode 0600), its name in
  `apply.yaml`.

## OS images: bootc-build and bootc-deploy

A push under `bootc/` builds the images it touches (`bootc/common`: all of
them), and every Monday all of them are built without the cache, for the base
images' updates. Each build is pushed to Forgejo's registry as
`runner.deverenozcan.com/eren.ozcan/homelab-<image>:<short sha>`; no VM
changes. `bootc-deploy`, by hand, moves `:latest` to a tag, and to an older one
to roll back. Needs the repository secret `REGISTRY_TOKEN` (a token with
package write rights).

The VMs still follow their old ghcr.io names until they are switched, so for
now a deploy changes nothing on them ([bootc](bootc/README.md)).

## Where the code lives

In Forgejo on the phone, `https://runner.deverenozcan.com`, reachable from the
LAN. Each push runs `.forgejo/workflows`; Forgejo then copies the repository
to GitHub (a push mirror over SSH, at once and every 8 hours), where nothing
runs. Never push to GitHub directly: the next copy overwrites it.

```bash
git clone ssh://git@runner.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```
