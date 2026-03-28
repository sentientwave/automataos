# AutomataOS

[![Version](https://img.shields.io/badge/version-v0.1.0-0A7B83?style=flat-square)](VERSION)
[![NixOS](https://img.shields.io/badge/NixOS-24.11-blue?style=flat-square&logo=nixos&logoColor=white)](https://nixos.org)
[![k3s](https://img.shields.io/badge/k3s-v1.31-green?style=flat-square&logo=k3s&logoColor=white)](https://k3s.io)
[![License](https://img.shields.io/badge/license-SentientWave%20Community%20Source%20License-yellow?style=flat-square)](LICENSE)
[![CI](https://img.shields.io/badge/CI-Nix%20Flakes-blue?style=flat-square&logo=github-actions)](https://github.com/sentientwave/automataos/actions)

A NixOS-based operating system image with a pre-configured Automata deployment for on-premises and edge computing.

## Overview

AutomataOS combines:
- **k3s single-node cluster** for container orchestration
- **Automata deployment** from the pinned `v0.2.12-ce` Automata source tree
- **PostgreSQL** via Helm chart
- **Temporal** workflow orchestration
- **cert-manager** for certificate provisioning
- **Traefik** via the bundled k3s integration

## Build Support

Supported build targets:
- `x86_64-linux`
- `aarch64-linux`

Supported host architectures:
- `x86_64` / `amd64`
- `aarch64` / `arm64`

Supported build paths:
- Native Nix builds for host-native workflows
- Docker builds for portable, containerized builds
- Podman builds for portable, containerized builds

Supported output packages:
- `automata-image` for the existing VM runner bundle
- `automata-iso` for a bootable ISO you can write to USB media or mount in QEMU
- `automata-qcow-efi` for a QEMU-ready qcow2 disk image
- `automata-raw-efi` for a raw EFI disk image you can flash to USB storage

`make build` and `./scripts/build.sh` choose a default Linux target from the host CPU architecture:
- `x86_64` / `amd64` hosts default to `x86_64-linux`
- `aarch64` / `arm64` hosts default to `aarch64-linux`

If your host does not have a local Nix setup that can build the selected Linux target, use the Docker or Podman flow instead.

## Project Structure

```text
automataos/
├── flake.nix             # Nix flake entry point
├── flake.lock            # Locked dependencies, including Automata tag pin
├── Containerfile.build   # Containerized builder for Docker and Podman
├── Makefile              # Build, run, and maintenance commands
├── modules/
│   ├── automata.nix      # Automata + k3s + Helm deployment config
│   └── qemu-guest.nix    # QEMU guest support and image import
├── scripts/
│   ├── build.sh          # Native build helper with target selection
│   └── run-vm.sh         # Run a built VM with host CPU settings
└── README.md
```

## Quick Start

### Prerequisites

- Nix with flakes enabled for native builds
- Docker or Podman for containerized builds
- QEMU for VM testing
- 4 GB+ RAM recommended
- 20 GB+ disk space recommended

### Native Builds

Build the host-native target:

```bash
nix build
```

Build an explicit target:

```bash
nix build .#packages.x86_64-linux.automata-image
nix build .#packages.aarch64-linux.automata-image
nix build .#packages.x86_64-linux.automata-iso
nix build .#packages.x86_64-linux.automata-qcow-efi
nix build .#packages.aarch64-linux.automata-raw-efi
```

Use the helper script:

```bash
./scripts/build.sh
TARGET_SYSTEM=x86_64-linux ./scripts/build.sh
TARGET_SYSTEM=aarch64-linux ./scripts/build.sh
TARGET_PACKAGE=automata-iso ./scripts/build.sh
TARGET_PACKAGE=automata-qcow-efi ./scripts/build.sh
TARGET_PACKAGE=automata-raw-efi ./scripts/build.sh
```

### Containerized Builds

Docker and Podman run the same flake build inside `nixos/nix:latest` and map each target to the matching container platform:
- `x86_64-linux` -> `linux/amd64`
- `aarch64-linux` -> `linux/arm64`

`make build-docker` and `make build-podman` validate the selected flake output inside the builder image. They do not create a host-side `./result` symlink by themselves.

Build with Docker:

```bash
make build-docker TARGET_SYSTEM=x86_64-linux
make build-docker TARGET_SYSTEM=aarch64-linux
```

Build with Podman:

```bash
make build-podman TARGET_SYSTEM=x86_64-linux
make build-podman TARGET_SYSTEM=aarch64-linux
make build-podman TARGET_SYSTEM=x86_64-linux TARGET_PACKAGE=automata-iso
make build-podman TARGET_SYSTEM=x86_64-linux TARGET_PACKAGE=automata-qcow-efi
make build-podman TARGET_SYSTEM=aarch64-linux TARGET_PACKAGE=automata-raw-efi
```

Export a real disk image from the Podman build into `dist/`:

```bash
make export-podman-iso TARGET_SYSTEM=x86_64-linux
make export-podman-iso TARGET_SYSTEM=aarch64-linux
make export-podman-qcow-efi TARGET_SYSTEM=x86_64-linux
make export-podman-qcow-efi TARGET_SYSTEM=aarch64-linux
make export-podman-raw-efi TARGET_SYSTEM=x86_64-linux
make export-podman-raw-efi TARGET_SYSTEM=aarch64-linux
```

Run the raw container commands directly:

```bash
docker build --platform linux/amd64 --build-arg TARGET_SYSTEM=x86_64-linux --build-arg TARGET_PACKAGE=automata-qcow-efi -f Containerfile.build .
docker build --platform linux/arm64 --build-arg TARGET_SYSTEM=aarch64-linux --build-arg TARGET_PACKAGE=automata-raw-efi -f Containerfile.build .

podman build --platform linux/amd64 --build-arg TARGET_SYSTEM=x86_64-linux --build-arg TARGET_PACKAGE=automata-qcow-efi -f Containerfile.build .
podman build --platform linux/arm64 --build-arg TARGET_SYSTEM=aarch64-linux --build-arg TARGET_PACKAGE=automata-raw-efi -f Containerfile.build .
```

## Makefile Commands

```bash
make help                          # Show all available commands
make build                         # Build host-native Linux target
make build-x86_64                  # Build x86_64-linux image
make build-aarch64                 # Build aarch64-linux image
make build-iso                     # Build a bootable ISO image
make build-qcow-efi                # Build a QEMU-ready qcow2 disk image
make build-raw-efi                 # Build a raw EFI disk image for USB flashing
make build-docker                  # Build in Docker
make build-podman                  # Build in Podman
make export-podman                 # Copy the selected Podman-built artifact to dist/
make export-podman-iso             # Build/export an ISO image to dist/
make export-podman-qcow-efi        # Build/export a qcow2 image to dist/
make export-podman-raw-efi         # Build/export a raw EFI image to dist/
make dry-run                       # Dry-run the selected build target
make run                           # Run VM with default settings
make run-host                      # Run VM with host CPU (recommended)
make run-test                      # Run VM with temporary disk
make stop                          # Stop running VM
make clean                         # Remove built artifacts
make clean-disk                    # Remove disk images
make format                        # Format Nix files
make show                          # Show flake outputs
make update                        # Update flake inputs
make shell                         # Enter development shell
```

Useful variables:

```bash
TARGET_SYSTEM=x86_64-linux
TARGET_PACKAGE=automata-iso
CONTAINER_RUNTIME=docker
CONTAINER_PLATFORM=linux/amd64
BUILD_CONTAINER_FILE=Containerfile.build
BUILD_IMAGE_TAG=automataos-build:x86_64-linux-automata-iso-v0.1.0
```

## Running the VM

After a native `nix build`, or after producing a compatible local `result` symlink, run the VM with:

```bash
nix run .#run-vm
nix run .#run-vm-host
./result/bin/run-nixos-vm
```

The helper script still works for a host-local result:

```bash
./scripts/run-vm.sh
./scripts/run-vm.sh -cpu host -smp 4
./scripts/run-vm.sh -nographic
```

Use the exported disk images directly:

```bash
make run-qemu TARGET_SYSTEM=aarch64-linux
make run-qemu TARGET_SYSTEM=x86_64-linux
make run-qemu-iso TARGET_SYSTEM=x86_64-linux
make run-qemu-disk TARGET_SYSTEM=aarch64-linux
make run-qemu-disk TARGET_SYSTEM=x86_64-linux QEMU_IMAGE=/absolute/path/to/custom-image.qcow2
make test-qemu TARGET_SYSTEM=aarch64-linux
make test-qemu TARGET_SYSTEM=x86_64-linux
make test-qemu TARGET_SYSTEM=x86_64-linux QEMU_IMAGE=/absolute/path/to/custom-image.qcow2
```

The host-QEMU targets auto-select a proven bootable artifact per architecture:

- `aarch64-linux` defaults to the exported `automata-raw-efi` image and uses the host `qemu-system-aarch64` binary with EFI firmware.
- `x86_64-linux` defaults to the exported `automata-iso` image and uses the host `qemu-system-x86_64` binary.
- Disk boots default to `-snapshot` so downloaded artifacts stay unchanged while you test them.
- Set `QEMU_IMAGE=/absolute/path/to/image.qcow2` to boot a specific local qcow2 file instead of auto-discovering an exported artifact.
- Exported `.img` and `.qcow2` files are made owner-writable so UTM and other hypervisors can attach them as writable disks. ISO files remain read-only.

You can still invoke QEMU manually if you prefer:

```bash
qemu-system-x86_64 -cdrom dist/x86_64-linux/automata-iso-v0.1.0/*.iso
qemu-system-x86_64 -drive if=pflash,format=raw,readonly=on,file=/opt/homebrew/share/qemu/edk2-x86_64-code.fd -snapshot -drive file=dist/x86_64-linux/automata-qcow-efi-v0.1.0/*.qcow2,if=virtio,format=qcow2
qemu-system-aarch64 -bios /opt/homebrew/share/qemu/edk2-aarch64-code.fd -snapshot -drive file=dist/aarch64-linux/automata-raw-efi-v0.1.0/*.img,if=virtio,format=raw
sudo dd if=dist/x86_64-linux/automata-iso-v0.1.0/*.iso of=/dev/<usb-device> bs=16M status=progress conv=fsync
sudo dd if=dist/aarch64-linux/automata-raw-efi-v0.1.0/*.img of=/dev/<usb-device> bs=16M status=progress conv=fsync
```

## Deployment Flow

1. System boots and starts k3s.
2. `automata-deploy` waits for the cluster to be ready.
3. The deployment creates namespaces and installs supporting services.
4. The Automata Helm chart is deployed from `/etc/automata/source/deploy/k8s`.
5. `automata-import` imports `/var/lib/automata/automata-local.tar` when present.

## Accessing Automata

After the VM boots and the deployment completes:

```text
https://automata.<vm-ip>.nip.io/
```

Find the VM IP from inside the VM:

```bash
hostname -I
```

Read the generated admin password:

```bash
cat /var/log/automata-deploy.log
```

## Configuration

Edit `modules/automata.nix` to customize the k3s and Automata deployment.

Load a custom Automata image into the VM:

```bash
scp automata-local.tar root@<vm-ip>:/var/lib/automata/
k3s ctr images import /var/lib/automata/automata-local.tar
```

## Nix Flake Commands

```bash
nix flake show
nix flake update
nix develop
nix fmt
nix build .#packages.x86_64-linux.automata-image
nix build .#packages.aarch64-linux.automata-image
nix build .#packages.x86_64-linux.automata-iso
nix build .#packages.x86_64-linux.automata-qcow-efi
nix build .#packages.aarch64-linux.automata-raw-efi
```

## Troubleshooting

### Native Build Fails on a Non-Linux Host

Use the containerized builder:

```bash
make build-docker TARGET_SYSTEM=aarch64-linux
make build-podman TARGET_SYSTEM=x86_64-linux
```

### VM Won't Boot

```bash
ls -la vm-disk/nixos.qcow2
rm -rf vm-disk
./scripts/run-vm.sh
```

### k3s Won't Start

```bash
systemctl status k3s
journalctl -u k3s -f
```

### Deployment Fails

```bash
journalctl -u automata-deploy -f
kubectl apply -f /etc/automata/source/deploy/k8s
```

## Links

- [Automata Project](https://github.com/sentientwave/automata)
- [NixOS](https://nixos.org/)
- [k3s](https://k3s.io/)
- [nip.io](https://nip.io/)
