# Pipelines

Forgejo on the runner phone is the repository's home and its CI/CD
([0020](decisions/0020-forgejo-on-the-runner.md)). The workflows are in
[`.forgejo/workflows/`](../.forgejo/workflows), one folder per area.

```mermaid
flowchart LR
  dev["controller<br/>git push"] --> forgejo["Forgejo<br/>forgejo.deverenozcan.com"]
  forgejo -->|"push mirror"| github["GitHub<br/>a copy, nothing runs"]

  forgejo -->|"terraform/** · by hand"| plan["terraform-apply<br/>plan"]
  plan --> approve(["approval by hand"]) --> apply["terraform-apply<br/>apply"]
  apply --> pve["Proxmox · OPNsense"]

  forgejo -->|"bootc/** · Mondays"| build["bootc-build"]
  build --> reg[("Forgejo registry")]
  manual2(["by hand"]) --> deploy["bootc-deploy<br/>moves :latest"]
  deploy --> reg
```

| Pipeline | File | Starts | Runner | Does |
|---|---|---|---|---|
| terraform-apply | [`terraform/apply.yaml`](../.forgejo/workflows/terraform/apply.yaml) | push under `terraform/` (all stacks), or by hand, one stack or all | `deploy-agent` | plans, waits for an approval, applies that plan |
| bootc-build | [`bootc/build.yaml`](../.forgejo/workflows/bootc/build.yaml) | push under `bootc/`, Mondays, or by hand | `build-agent` | builds the images a push touches, pushes `:<short sha>` |
| bootc-deploy | [`bootc/deploy.yaml`](../.forgejo/workflows/bootc/deploy.yaml) | by hand, one image | `deploy-agent` | moves the image's `:latest` to a built tag |

The two runners live on the phone
([ansible/telephone](ansible/telephone.md#deploy-agent)): `deploy-agent` runs
jobs in its own container, `build-agent` builds with rootless Podman and
`qemu-x86_64`.

## Terraform plan and apply

`05-storage`, `16-firewall-rules`, `30-centos-podman` and `40-mail` are planned
and applied by the phone, not from the controller. A push under
`terraform/` starts **terraform-apply** for all of them; it can also be started
by hand from the Actions page, for one stack or all. Either way it only plans:
nothing changes until it is approved.

1. The `plan` job plans what is on `main`. Its summary names everything that
   would be deleted or replaced.
2. The `apply` job is skipped: it waits for an approval. Forgejo has no button
   for that, so the re-run arrows next to `apply` are the approval. It then
   makes exactly the plan that was shown.

Without an approval nothing happens. Only the newest run can be approved, and
only once; "Re-run all jobs" does not approve anything.

Their states are on the phone, `/var/mnt/runnerdata/terraform-state`; on the
controller `terraform plan` stops there with "Error acquiring the state lock".
The pipeline needs secrets in Forgejo's repository settings:
`PROXMOX_API_TOKEN_ID` (`terraform@pam!terraform_api`) with
`PROXMOX_API_TOKEN_SECRET`, and `OPNSENSE_API_KEY` with `OPNSENSE_API_SECRET`
([whose](terraform/16-firewall-rules.md#the-api-key)). The Proxmox token has a
role of its own instead of root's password; only `20-desktop` needs that, for
the GPU.

- **A new data disk** (`05-storage`) is made over SSH to the host, which the
  phone has no key for: that apply fails there until it has.
- **Without the phone**, work on a copy of the state, and put it back after:

  ```bash
  terraform init -reconfigure -backend-config=path=/path/to/40-mail.tfstate
  ```

- **A stack joins** once it is imported: its `path` in `versions.tf`, its state
  in that directory on the phone (owner 1001, mode 0600), its name in
  `apply.yaml`, under `options` and in `STACKS`.

## OS images: bootc-build and bootc-deploy

A push under `bootc/` builds the images it touches (`bootc/common`: all of
them), and every Monday all of them are built without the cache, for the base
images' updates. Each build is pushed to Forgejo's registry as
`forgejo.deverenozcan.com/eren.ozcan/homelab-<image>:<short sha>`; no VM
changes. `bootc-deploy`, by hand, moves `:latest` to a tag, and to an older one
to roll back. Needs the repository secret `REGISTRY_TOKEN` (a token with
package write rights).

`centos-podman` follows this registry; `mail` and `desktop` still follow their
old ghcr.io names, so for now a deploy changes nothing on them ([bootc](bootc/README.md)).

## Where the code lives

In Forgejo on the phone, `https://forgejo.deverenozcan.com`, reachable from the
LAN through Traefik ([0024](decisions/0024-traefik-on-centos-podman.md)). Each push runs `.forgejo/workflows`; Forgejo then copies the repository
to GitHub (a push mirror over SSH, at once and every 8 hours), where nothing
runs. Never push to GitHub directly: the next copy overwrites it.

```bash
git clone ssh://git@git.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```
