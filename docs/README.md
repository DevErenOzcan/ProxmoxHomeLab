# Documentation

Everything written about this repository is here, next to nothing else: the
code directories hold code only. Each page says at its top which directory it
describes.

```mermaid
flowchart TB
  start(["Start here"]) --> arch["architecture.md<br/>how the lab fits together"]
  arch --> rebuild["rebuild.md<br/>from nothing, in order"]
  arch --> ops["controller.md · pipelines.md<br/>day to day"]
  rebuild --> parts
  ops --> parts
  subgraph parts ["One page per part"]
    direction LR
    a["ansible/"] ~~~ b["bootc/"] ~~~ t["terraform/"]
  end
  parts -.->|why| dec["decisions/"]
```

## Overview

| Page | Read it for |
|---|---|
| [architecture.md](architecture.md) | the machines, the network, which tool owns what, the data classes |
| [rebuild.md](rebuild.md) | building the host and every VM from nothing, step by step |
| [controller.md](controller.md) | the desktop VM everything runs from, and the working habits |
| [pipelines.md](pipelines.md) | Forgejo on the phone: Terraform plan/apply, OS image build/deploy, the GitHub copy |
| [dns.md](dns.md) | which names the firewall answers and which Cloudflare does; the public records |
| [network/](network/network-map-2026-12.html) | the network map: segments, addresses, every firewall rule (open the HTML) |

## The parts

The folders below mirror the code: `docs/terraform/40-mail.md` describes
`terraform/stacks/40-mail/`.

| Area | Pages | Code |
|---|---|---|
| [ansible/](ansible/README.md) | [proxmox-host](ansible/proxmox-host.md) · [telephone](ansible/telephone.md) · [firewall](ansible/firewall.md) | [`ansible/`](../ansible) |
| [bootc/](bootc/README.md) | [desktop](bootc/desktop.md) · [centos-podman](bootc/centos-podman.md) · [mail](bootc/mail.md) | [`bootc/`](../bootc) |
| [terraform/](terraform/README.md) | [10-network](terraform/10-network.md) · [15-firewall](terraform/15-firewall.md) · [16-firewall-rules](terraform/16-firewall-rules.md) · [20-desktop](terraform/20-desktop.md) · [30-centos-podman](terraform/30-centos-podman.md) · [40-mail](terraform/40-mail.md) | [`terraform/`](../terraform) |

## Decisions

[decisions/](decisions/README.md) holds *why* things are the way they are, one
record per decision (context, decision, consequences). A record is never
rewritten when the decision changes: a new one supersedes it. The pages above
describe what is true now; when the two disagree, the page is the newer word
and a decision record is missing.

## Writing here

- A new part of the code gets its page in the matching folder here, with the
  `> **Code:**` line under its title, and a line in its folder's `README.md`.
- Link code with a relative path (`../../terraform/stacks/40-mail`), pages with
  their file name; both work in Forgejo and on GitHub.
- Diagrams are Mermaid blocks: Forgejo and GitHub draw them, and they stay
  text in git.
- No secret ever: not a key, a password, a token or a hash, not even an
  example that looks real. Write where it lives instead.
