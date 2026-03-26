#!/usr/bin/env bash
set -e

FLAKE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$FLAKE_DIR"

echo "Building AutomataOS VM image (x86_64)..."
nix --extra-experimental-features 'nix-command flakes' build .#automata-image

echo ""
echo "Build complete!"
echo "VM image: $FLAKE_DIR/result"
echo ""
echo "To run the VM:"
echo "  ./result/bin/run-nixos-vm"
echo ""
echo "Or use: nix run .#run-vm"
