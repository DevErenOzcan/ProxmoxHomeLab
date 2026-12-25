#!/usr/bin/env bash
# Builds one of the VMs' OS images (images/<name>) for amd64, on whatever
# this runs on: on the runner phone (ARM64) the build's amd64 programs run
# under qemu. .forgejo/workflows/build-images.yml calls it.
#
#   tools/build-image.sh <name> <tag> [--fresh]
#
# --fresh ignores the layer cache, so that dnf looks for updates again.
# Stops, with exit code 3, when the machine reaches MAX_TEMP (80 degrees C):
# the phone has no fan and sits on a full battery.
set -euo pipefail

name=${1:?image, a directory under images/}
tag=${2:?tag}
fresh=()
[ "${3:-}" = --fresh ] && fresh=(--no-cache)
max_temp=${MAX_TEMP:-80}

case $name in
    desktop) package=bluefin-bootc-desktop ;;
    centos-podman | mail) package=centos-bootc-${name#centos-} ;;
    *) echo "unknown image: $name" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."

hottest() { # whole degrees, 0 without sensors
    cat /sys/class/thermal/thermal_zone*/temp 2>/dev/null | sort -n | tail -1 |
        awk '{ t = int($1 / 1000) } END { print t + 0 }'
}

start=$(date +%s)
podman build --platform linux/amd64 --network host --pull=newer --layers \
    "${fresh[@]}" -f "images/$name/Containerfile" \
    -t "ghcr.io/deverenozcan/$package:$tag" images &
build=$!

peak=0
while kill -0 "$build" 2>/dev/null; do
    now=$(hottest)
    if [ "$now" -gt "$peak" ]; then peak=$now; fi
    if [ "$now" -ge "$max_temp" ]; then
        echo "stopped: $now degrees C, the limit is $max_temp" >&2
        kill "$build"
        wait "$build" || true
        exit 3
    fi
    sleep 5
done
wait "$build"
echo "built $package:$tag in $(($(date +%s) - start)) s, hottest $peak degrees C"
