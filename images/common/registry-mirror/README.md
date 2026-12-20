# registry-mirror

Copied into the images whose VMs pull from the runner's registry mirror
before ghcr.io ([docs/decisions/0016](../../../docs/decisions/0016-runner-vm-in-the-lan.md),
the runner is an old phone since [0017](../../../docs/decisions/0017-runner-on-the-phone-apps-in-the-lan.md)):
`centos-podman` (LAN) and `mail` (DMZ). Not in `files/`, which every image
takes: the desktop pulls from ghcr.io itself.

| File | What it does |
|---|---|
| `etc/containers/registries.conf.d/50-runner-mirror.conf` | `ghcr.io/deverenozcan/*` is pulled from `runner.deverenozcan.com:5000` first, from ghcr.io if the mirror does not answer |
| `etc/containers/certs.d/runner.deverenozcan.com:5000/ca.crt` | the runner's CA, trusted **for that registry only**, not system-wide |

## The CA certificate

Caddy on the runner makes its own CA the first time it starts. Until its
root certificate is here, the mirror's TLS is not trusted and every pull falls
back to ghcr.io. The runner's playbook (`stacks/50-runner`) copies the root
here on every run; commit it when it is new, and the next image build carries
it to both VMs. It is a public certificate, safe in git. The CA lives on the
phone only: a lost phone means a new CA, and this commit again.
