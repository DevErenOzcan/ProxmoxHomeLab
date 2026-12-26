# 0022 - Public DNS by hand, in Cloudflare

**Status:** Accepted, 2026-12-26. Replaces "DNS as code" in
[0014](0014-mail-on-the-home-line.md).

## Context

`terraform/stacks/90-dns` managed seven public records, all for mail. When
Terraform moved to Forgejo ([0020](0020-forgejo-on-the-runner.md)), it needed a
Cloudflare key there, or had to stay the one stack applied from the controller.

## Decision

The stack is removed. The records stay in Cloudflare as they were and are
changed in its dashboard; [dns.md](../dns.md) lists them. Names for the lab
alone stay in Terraform, on the firewall (`16-firewall-rules`).

## Consequences

- Forgejo holds no key that can change the domain.
- Nothing notices when a record is changed or deleted; the list is only as
  right as the last person to edit it.
- If the records grow or change often, the stack is in git's history and the
  records can be imported.
