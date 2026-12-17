# registry-mirror

Copied into the images whose VMs pull from the runner VM's registry mirror
instead of ghcr.io ([docs/decisions/0016](../../../docs/decisions/0016-runner-vm-in-the-lan.md)):
`centos-podman` and `mail`, both in the DMZ. Not in `files/`, which every
image takes: the desktop is in the LAN and reaches ghcr.io itself.

| File | What it does |
|---|---|
| `etc/containers/registries.conf.d/50-runner-mirror.conf` | `ghcr.io/deverenozcan/*` is pulled from `runner.deverenozcan.com:5000` first, from ghcr.io if the mirror does not answer |
| `etc/containers/certs.d/runner.deverenozcan.com:5000/ca.crt` | the runner VM's CA, trusted **for that registry only**, not system-wide; not here yet, see below |

## The CA certificate

Caddy on the runner VM makes its own CA the first time it starts. Until its
root certificate is here, the mirror's TLS is not trusted and every pull falls
back to ghcr.io (so in the DMZ, fails as it does today). Once the runner VM is
up, from the desktop:

```bash
ssh admin@10.10.10.20 sudo cat /var/mnt/runnerdata/caddy/data/caddy/pki/authorities/local/root.crt \
  > "images/common/registry-mirror/etc/containers/certs.d/runner.deverenozcan.com:5000/ca.crt"
```

Commit it; the next image build carries it to both VMs. It is a public
certificate, safe in git. The CA lives on the runner VM's backed-up `runnerdata`
disk: a rebuilt runner VM keeps it. Only a lost disk means a new CA, and this
step again.
