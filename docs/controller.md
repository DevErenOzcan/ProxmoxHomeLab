# The controller

Everything that is not a pipeline runs from the desktop VM (`10.10.10.11`, in
the LAN segment, behind the firewall;
[0012](decisions/0012-desktop-in-lan.md)). It reaches the host and the
firewall's API through the firewall, so a change that stops VM 100 cuts the
controller off: apply those from the host. The repository lives in its home,
which is a data disk: the checkout, the Terraform states and the secrets
survive a rebuilt VM.

```mermaid
flowchart LR
  desk["desktop · controller<br/>10.10.10.11"]
  desk -->|"SSH, Ansible"| host["pve1 · 10.10.1.2"]
  desk -->|"Terraform · Proxmox API"| host
  desk -->|"Terraform · OPNsense API"| fw["firewall · 10.10.10.1"]
  desk -->|"git push"| forgejo["Forgejo on the phone<br/>forgejo.deverenozcan.com"]
```

## Setting it up

```bash
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
. .venv/bin/activate
ansible-galaxy collection install -r ansible/proxmox-host/requirements.yml
```

```bash
git clone ssh://git@forgejo.deverenozcan.com:2222/eren.ozcan/ProxmoxHomeLab.git
```

The repository's home is Forgejo on the phone; GitHub only gets a copy. Never
push to GitHub directly: the next copy overwrites it
([pipelines](pipelines.md#where-the-code-lives)).

## Terraform by hand

`05-storage`, `16-firewall-rules`, `30-centos-podman` and `40-mail` are applied
from Forgejo, not from here ([pipelines](pipelines.md#terraform-plan-and-apply)).
The other stacks still run from the controller. `20-desktop` connects to
Proxmox as `root@pam` (passing a PCI device through by its raw ID is refused
to API tokens); the password comes from the environment, never from a file:

```bash
export PROXMOX_VE_USERNAME=root@pam
read -rs PROXMOX_VE_PASSWORD && export PROXMOX_VE_PASSWORD
```

## Habits

- Look first: `ansible-playbook --check --diff`, `terraform plan`.
- Versions are pinned: `requirements.txt`, `.terraform.lock.hcl`, image digests.
- Comments explain *why*; what is done can be read from the code.
- No secrets in git: `*.tfvars`, `*.tfstate`, `.env` and `.generated/` are
  ignored. Look at `git status` before every commit.
