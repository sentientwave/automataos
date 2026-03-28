#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
VM_DIR="${VM_DIR:-$PROJECT_DIR/vm-disk}"

export NIX_DISK_IMAGE="${NIX_DISK_IMAGE:-$VM_DIR/nixos.qcow2}"

QEMU_IMG="${QEMU_IMG:-/nix/store/178ylw61qgcjya8jx4y4vrihc372jp8d-qemu-host-cpu-only-10.2.1/bin/qemu-img}"

mkdir -p "$(dirname "$NIX_DISK_IMAGE")"

if [ ! -f "$NIX_DISK_IMAGE" ]; then
    echo "Creating disk image at $NIX_DISK_IMAGE..."
    "$QEMU_IMG" create -f qcow2 "$NIX_DISK_IMAGE" 10G
fi

echo "Starting SentientWave AutomataOS VM..."
echo "  CPU: host"
echo "  Memory: 2048M"
echo "  Disk: $NIX_DISK_IMAGE"
echo "  Accel: kvm"
echo ""

exec "${PROJECT_DIR}/result/bin/run-nixos-vm" \
    -cpu host \
    -m 2048 \
    -nographic \
    "$@"
