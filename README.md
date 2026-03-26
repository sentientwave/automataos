# AutomataOS

[![Version](https://img.shields.io/badge/version-v0.1.0-0A7B83?style=flat-square)](VERSION)
[![NixOS](https://img.shields.io/badge/NixOS-24.11-blue?style=flat-square&logo=nixos&logoColor=white)](https://nixos.org)
[![k3s](https://img.shields.io/badge/k3s-v1.31-green?style=flat-square&logo=k3s&logoColor=white)](https://k3s.io)
[![License](https://img.shields.io/badge/license-SentientWave%20Community%20Source%20License-yellow?style=flat-square)](LICENSE)
[![CI](https://img.shields.io/badge/CI-Nix%20Flakes-blue?style=flat-square&logo=github-actions)](https://github.com/sentientwave/automataos/actions)

A NixOS-based operating system image with pre-configured Automata k8s deployment for on-premises and edge computing.

## Overview

AutomataOS is a purpose-built NixOS distribution that combines:
- **k3s single-node cluster** - Lightweight Kubernetes for container orchestration
- **Automata deployment** - Elixir/Phoenix application with Matrix-based communication
- **PostgreSQL** - Database via Helm chart (bitnami)
- **Temporal** - Workflow orchestration engine
- **cert-manager** - Automatic TLS certificates via Let's Encrypt
- **Traefik** - Ingress controller (built into k3s)

## Features

- **One-command deployment** - Full stack deployed automatically on boot
- **NixOS declarative configuration** - Reproducible, immutable infrastructure
- **nip.io DNS** - Automatic DNS resolution via nip.io
- **Self-contained** - All dependencies bundled in the NixOS image
- **QEMU/OVMF support** - Run as VM or deploy to bare metal

## Project Structure

```
automataos/
├── flake.nix              # Nix flake (main entry point)
├── flake.lock             # Locked dependencies
├── modules/
│   ├── automata.nix       # Automata + k3s + Helm deployment config
│   └── qemu-guest.nix    # QEMU VM guest support + disk image import
├── scripts/
│   ├── build.sh           # Build script
│   └── run-vm.sh         # Run VM with host CPU
├── Makefile               # Build and run commands
└── README.md
```

## Quick Start

### Prerequisites

- Nix with flakes enabled
- QEMU/KVM for VM testing
- 4GB+ RAM recommended
- 20GB+ disk space

### Build the VM Image

```bash
# Clone and enter the project
cd automataos

# Build the VM image
nix build

# Or build with explicit target
nix build .#automata-image
```

### Run the VM

```bash
# Using nix run
nix run .#run-vm

# Using script with host CPU (recommended)
./scripts/run-vm.sh

# Using pre-built result
./result/bin/run-nixos-vm
```

## Makefile Commands

```bash
make help           # Show all available commands
make build          # Build VM image (x86_64)
make run            # Run VM with default settings
make run-host       # Run VM with host CPU (recommended)
make run-test       # Run VM with temporary disk (for testing)
make stop           # Stop running VM
make clean          # Remove built artifacts
make clean-disk     # Remove disk images
make format         # Format Nix files
make show           # Show flake outputs
make update         # Update flake inputs
make shell          # Enter development shell
```

## Deployment Flow

1. **System boot** → k3s starts as systemd service
2. **automata-deploy service** runs:
   - Waits for k3s to be ready
   - Creates namespaces (automata, cert-manager)
   - Installs cert-manager with ClusterIssuer
   - Deploys PostgreSQL via Helm (bitnami chart)
   - Deploys Temporal workflow engine
   - Deploys Automata via Helm chart
3. **automata-import service** loads pre-built Docker image (if available)

## Accessing Automata

After the VM boots and deployment completes (~5-10 minutes):

```
https://automata.<vm-ip>.nip.io/
```

### Finding the VM IP

```bash
# From inside the VM
hostname -I

# Or check the serial console output for "Starting networking"
```

### Admin Password

The admin password is generated on first deployment and stored in:
```bash
cat /var/log/automata-deploy.log
```

## Configuration

### Customizing the Deployment

Edit `modules/automata.nix` to modify:

```nix
# Change k3s configuration
services.k3s = {
  enable = true;
  role = "server";
  extraFlags = [
    "--disable traefik"
    "--disable servicelb"
  ];
};

# Add system packages
environment.systemPackages = with pkgs; [
  vim
  htop
  kubectl
  helm
];
```

### Loading Custom Automata Image

Copy your Automata Docker image to the VM:
```bash
# On host
scp automata-local.tar root@<vm-ip>:/var/lib/automata/

# Inside VM
k3s ctr images import /var/lib/automata/automata-local.tar
```

## VM Options

### Environment Variables

```bash
# Custom disk location
export NIX_DISK_IMAGE=/path/to/disk.qcow2

# Custom VM directory
export VM_DIR=/path/to/vm-dir

# Custom memory
./scripts/run-vm.sh -m 4096
```

### QEMU Arguments

```bash
# Host CPU (native performance)
./scripts/run-vm.sh -cpu host

# More CPUs
./scripts/run-vm.sh -cpu host -smp 4

# With display
./scripts/run-vm.sh -vga virtio

# Headless (nographic)
./scripts/run-vm.sh -nographic
```

## Nix Flake Commands

```bash
# Show available outputs
nix flake show

# Update dependencies
nix flake update

# Build specific package
nix build .#automata-image

# Run specific app
nix run .#run-vm-host

# Development shell
nix develop

# Format code
nix fmt
```

## Architecture Support

Currently supported:
- **x86_64-linux** - Full support with VM and flake

Planned:
- **aarch64-linux** - ARM64 support for edge devices

## Troubleshooting

### VM Won't Boot

```bash
# Check disk image exists
ls -la vm-disk/nixos.qcow2

# Recreate disk image
rm -rf vm-disk
./scripts/run-vm.sh
```

### k3s Won't Start

```bash
# Check k3s status in VM
systemctl status k3s

# View logs
journalctl -u k3s -f
```

### Deployment Fails

```bash
# Check deployment logs
journalctl -u automata-deploy -f

# Manual deployment
kubectl apply -f /etc/automata/source/deploy/k8s
```

## Development

### Prerequisites

- Nix 2.18+ with flakes
- QEMU with KVM support
- Internet connection (for fetching dependencies)

### Building from Source

```bash
# Enter development shell
nix develop

# Format code
nix fmt

# Build
nix build

# Test
nix run .#test-vm
```

## License

This project is part of the Automata ecosystem. See the main project for license details.

## Links

- [Automata Project](https://github.com/sentientwave/automata)
- [NixOS](https://nixos.org/)
- [k3s](https://k3s.io/)
- [nip.io](https://nip.io/)
