# 0023 - The firewall's rules from Forgejo

**Status:** Accepted, 2026-12-26.

## Context

`terraform/stacks/16-firewall-rules` was the last running stack applied from
the controller, with its API key in a file there. That directory reached git
once and every key in it, the VPN's too, had to be replaced.

## Decision

- The stack is applied by terraform-apply, like the others. The key is a
  secret in Forgejo and belongs to a user of its own, limited to the pages the
  stack writes.
- The phone may reach the firewall's web UI and API, on TCP 443 only.
- The VPN's private key becomes a secret in Forgejo, its public half stands in
  `homelab.yml`. Without a pair the stack makes no tunnel.

## Consequences

- Who controls Forgejo can change the firewall's rules. Forgejo is reachable
  from the LAN only.
- No key of the firewall is on the controller.
