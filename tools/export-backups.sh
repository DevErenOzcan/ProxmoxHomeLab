#!/usr/bin/env bash
# export-backups - copy the newest backup of every VM onto the 32 GB export
# volume, on demand. Runs on the Proxmox host as root (installed by the
# pve_backup role as /usr/local/sbin/export-backups).
#
#   export-backups            copy the newest backup of each VM
#   export-backups --dry-run  show what would be copied, change nothing
#
# The export volume is mounted only while this runs. It holds exactly one
# backup per VM - the newest - so older copies on it are replaced. If they do
# not all fit, nothing is replaced and the command fails before copying.
set -euo pipefail

BACKUP_DIR=${BACKUP_DIR:-/var/lib/pve-backup/dump}
EXPORT_DEV=${EXPORT_DEV:-/dev/disk/by-label/pve-export}
MOUNT=$(mktemp -d /run/export-backups.XXXXXX)
DRY_RUN=false
[[ ${1:-} == --dry-run ]] && DRY_RUN=true

cleanup() {
    mountpoint -q "$MOUNT" && umount "$MOUNT"
    rmdir "$MOUNT"
}
trap cleanup EXIT

[[ -b $EXPORT_DEV ]] || { echo "export volume $EXPORT_DEV not found" >&2; exit 1; }
[[ -d $BACKUP_DIR ]] || { echo "no backups in $BACKUP_DIR" >&2; exit 1; }

# The newest archive of each VM: vzdump-qemu-<id>-<YYYY_MM_DD-HH_MM_SS>.vma.zst
mapfile -t newest < <(
    find "$BACKUP_DIR" -maxdepth 1 -name 'vzdump-qemu-*.vma.zst' -printf '%f\n' |
        sort -t- -k4,4r -k5,5r | awk -F- '!seen[$3]++'
)
(( ${#newest[@]} )) || { echo "no backups in $BACKUP_DIR" >&2; exit 1; }

need=0
for f in "${newest[@]}"; do
    need=$(( need + $(stat -c %s "$BACKUP_DIR/$f") ))
done

mount "$EXPORT_DEV" "$MOUNT"
# Everything on the volume is ours to replace, so its whole size counts.
have=$(( $(df --output=size -B1 "$MOUNT" | tail -1) * 95 / 100 ))
printf 'newest backups: %s, %d MiB; export volume: %d MiB usable\n' \
    "${#newest[@]}" $(( need / 1048576 )) $(( have / 1048576 ))
if (( need > have )); then
    echo "they do not fit; nothing was changed" >&2
    exit 1
fi

for f in "${newest[@]}"; do
    echo "  $f"
done
$DRY_RUN && { echo "dry run: nothing copied"; exit 0; }

# What is on the volume but no longer a newest backup goes. Normally after
# the copy, so a failed copy never leaves a VM without a backup there; first
# only when the new files would not fit beside the old ones.
keep=$(printf '%s\n' "${newest[@]%.vma.zst}")
remove_stale() {
    rm -f "$MOUNT"/.vzdump-qemu-*.part
    find "$MOUNT" -maxdepth 1 -name 'vzdump-qemu-*' -printf '%f\n' | while read -r old; do
        base=${old%%.vma.zst*}; base=${base%.log}
        grep -qxF "$base" <<<"$keep" || rm -f "$MOUNT/$old"
    done
}
missing=0
for f in "${newest[@]}"; do
    [[ -e $MOUNT/$f ]] || missing=$(( missing + $(stat -c %s "$BACKUP_DIR/$f") ))
done
free=$(df --output=avail -B1 "$MOUNT" | tail -1)
if (( missing > free )); then
    echo "removing the old copies first to make room"
    remove_stale
fi

for f in "${newest[@]}"; do
    base=${f%.vma.zst}
    if [[ ! -e $MOUNT/$f ]]; then
        cp --no-preserve=ownership "$BACKUP_DIR/$f" "$MOUNT/.$f.part"
        mv "$MOUNT/.$f.part" "$MOUNT/$f"
    fi
    for extra in "$base.log" "$f.notes"; do
        if [[ -e $BACKUP_DIR/$extra ]]; then cp "$BACKUP_DIR/$extra" "$MOUNT/$extra"; fi
    done
done
remove_stale
sync
df -h "$MOUNT" | tail -1
echo "done; the export volume is unmounted again"
